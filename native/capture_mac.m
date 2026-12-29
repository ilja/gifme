// Records a part of the screen. Each new frame goes, packed with LZ4, to a file that no one else sees; it is read back in any order.
#import <AppKit/AppKit.h>
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <compression.h>
#import <pthread.h>
#import <unistd.h>

enum { STATUS_IDLE, STATUS_STARTING, STATUS_RUNNING, STATUS_FAILED };

typedef struct { off_t at; size_t length; double time; } Frame;

@interface GifmeRecording : NSObject <SCStreamOutput, SCStreamDelegate>
@end

@implementation GifmeRecording {
@public
    // Guards all but the buffers, which only the queue of the stream uses.
    NSLock *_lock;
    uint32_t _status;
    NSString *_fault;
    int _file;
    off_t _end;
    NSMutableData *_frames;
    double _began, _ended;
    SCStream *_stream;
    BOOL _stopped;
    size_t _width, _height;
    NSMutableData *_plain, *_packed;
}

- (instancetype)init {
    self = [super init];
    _lock = [NSLock new];
    _frames = [NSMutableData new];
    _status = STATUS_STARTING;
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"gifme.XXXXXX"];
    char name[PATH_MAX];
    strlcpy(name, path.fileSystemRepresentation, sizeof name);
    _file = mkstemp(name);
    if (_file >= 0) unlink(name);
    else [self fail:@"There is no room for the recording."];
    return self;
}

- (void)dealloc {
    if (_file >= 0) close(_file);
}

- (void)fail:(NSString *)reason {
    [_lock lock];
    // What was recorded before that is still good.
    if (_status == STATUS_STARTING || _status == STATUS_RUNNING) {
        _status = STATUS_FAILED;
        _fault = reason;
        if (_began > 0 && _ended == 0) _ended = CACurrentMediaTime();
    }
    [_lock unlock];
}

- (void)stream:(SCStream *)stream didStopWithError:(NSError *)error {
    [self fail:error.localizedDescription ?: @"The recording stopped."];
}

- (void)stream:(SCStream *)stream didOutputSampleBuffer:(CMSampleBufferRef)sample ofType:(SCStreamOutputType)type {
    if (type != SCStreamOutputTypeScreen || !CMSampleBufferIsValid(sample)) return;
    NSArray *notes = (__bridge NSArray *)CMSampleBufferGetSampleAttachmentsArray(sample, false);
    if ([notes.firstObject[SCStreamFrameInfoStatus] integerValue] != SCFrameStatusComplete) return;
    CVPixelBufferRef pixels = CMSampleBufferGetImageBuffer(sample);
    if (!pixels || CVPixelBufferGetWidth(pixels) != _width || CVPixelBufferGetHeight(pixels) != _height) return;
    CVPixelBufferLockBaseAddress(pixels, kCVPixelBufferLock_ReadOnly);
    const uint8_t *from = CVPixelBufferGetBaseAddress(pixels);
    size_t stride = CVPixelBufferGetBytesPerRow(pixels), row = _width * 4;
    uint8_t *to = _plain.mutableBytes;
    for (size_t y = 0; y < _height; y++) memcpy(to + y * row, from + y * stride, row);
    CVPixelBufferUnlockBaseAddress(pixels, kCVPixelBufferLock_ReadOnly);

    size_t length = compression_encode_buffer(_packed.mutableBytes, _packed.length, to, _plain.length, NULL, COMPRESSION_LZ4);
    double time = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sample));
    [_lock lock];
    BOOL wanted = !_stopped && length > 0;
    off_t at = _end;
    [_lock unlock];
    if (!wanted) return;
    if (pwrite(_file, _packed.bytes, length, at) != (ssize_t)length) return [self fail:@"There is no room for the recording."];
    [_lock lock];
    if (_began == 0) {
        _began = time;
        if (_status == STATUS_STARTING) _status = STATUS_RUNNING;
    }
    Frame frame = {at, length, time - _began};
    [_frames appendBytes:&frame length:sizeof frame];
    _end = at + (off_t)length;
    [_lock unlock];
}

// `area` is in points from the top left of the first screen.
- (void)openIn:(SCShareableContent *)content area:(CGRect)area {
    SCDisplay *display = nil;
    CGFloat most = 0;
    for (SCDisplay *each in content.displays) {
        CGRect shared = CGRectIntersection(each.frame, area);
        if (!CGRectIsEmpty(shared) && shared.size.width * shared.size.height > most) {
            most = shared.size.width * shared.size.height;
            display = each;
        }
    }
    if (!display) return [self fail:@"The area is not on a screen."];
    // Not the window of this program, nor its shadow.
    NSMutableArray<SCWindow *> *own = [NSMutableArray new];
    for (SCWindow *window in content.windows)
        if (window.owningApplication.processID == getpid()) [own addObject:window];
    CGRect shared = CGRectIntersection(display.frame, area);
    SCStreamConfiguration *setup = [SCStreamConfiguration new];
    setup.sourceRect = CGRectOffset(shared, -display.frame.origin.x, -display.frame.origin.y);
    _width = setup.width = (size_t)shared.size.width;
    _height = setup.height = (size_t)shared.size.height;
    setup.pixelFormat = kCVPixelFormatType_32BGRA;
    setup.colorSpaceName = kCGColorSpaceSRGB;
    setup.showsCursor = YES;
    setup.minimumFrameInterval = CMTimeMake(1, 60);
    setup.queueDepth = 6;
    _plain = [NSMutableData dataWithLength:_width * _height * 4];
    _packed = [NSMutableData dataWithLength:_plain.length + _plain.length / 128 + 65536];
    SCContentFilter *filter = [[SCContentFilter alloc] initWithDisplay:display excludingWindows:own];
    SCStream *stream = [[SCStream alloc] initWithFilter:filter configuration:setup delegate:self];
    NSError *error = nil;
    dispatch_queue_t queue = dispatch_queue_create("gifme.frames", DISPATCH_QUEUE_SERIAL);
    if (![stream addStreamOutput:self type:SCStreamOutputTypeScreen sampleHandlerQueue:queue error:&error]) return [self fail:error.localizedDescription];
    [_lock lock];
    BOOL late = _stopped;
    if (!late) _stream = stream;
    [_lock unlock];
    if (late) return;
    [stream startCaptureWithCompletionHandler:^(NSError *issue) {
        if (issue) return [self fail:issue.localizedDescription];
        // Stop may have come while it started, and then had nothing to stop yet.
        [self->_lock lock];
        BOOL stopped = self->_stopped;
        [self->_lock unlock];
        if (stopped) [stream stopCaptureWithCompletionHandler:^(NSError *late) { (void)late; }];
    }];
}

- (void)stop {
    [_lock lock];
    SCStream *stream = _stream;
    _stream = nil;
    _stopped = YES;
    if (_ended == 0) _ended = CACurrentMediaTime();
    if (_status != STATUS_FAILED) _status = STATUS_IDLE;
    [_lock unlock];
    [stream stopCaptureWithCompletionHandler:^(NSError *issue) { (void)issue; }];
}

@end

static GifmeRecording *recording;
static pthread_mutex_t recording_lock = PTHREAD_MUTEX_INITIALIZER;

// The encoder reads on its own thread, while the user may start anew.
static GifmeRecording *current(void) {
    pthread_mutex_lock(&recording_lock);
    GifmeRecording *found = recording;
    pthread_mutex_unlock(&recording_lock);
    return found;
}

static size_t put_text(NSString *text, uint8_t *out, size_t room) {
    NSUInteger used = 0;
    [text getBytes:out maxLength:room usedLength:&used encoding:NSUTF8StringEncoding options:0 range:NSMakeRange(0, text.length) remainingRange:NULL];
    return used;
}

// The area in points from the bottom left, as macOS places windows.
void gifme_capture_start(float x, float y, float w, float h) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        GifmeRecording *fresh = [GifmeRecording new];
        pthread_mutex_lock(&recording_lock);
        GifmeRecording *old = recording;
        recording = fresh;
        pthread_mutex_unlock(&recording_lock);
        [old stop];
        if (!CGPreflightScreenCaptureAccess() && !CGRequestScreenCaptureAccess())
            return [fresh fail:@"Allow screen recording in System Settings, then start again."];
        CGRect area = CGRectMake(x, NSMaxY(NSScreen.screens.firstObject.frame) - y - h, w, h);
        [SCShareableContent getShareableContentExcludingDesktopWindows:NO onScreenWindowsOnly:YES completionHandler:^(SCShareableContent *content, NSError *error) {
            if (content) [fresh openIn:content area:area];
            else [fresh fail:error.localizedDescription ?: @"The screen cannot be recorded."];
        }];
    }
}

void gifme_capture_stop(void) { @autoreleasepool { [current() stop]; } }

uint32_t gifme_capture_status(void) {
    GifmeRecording *r = current();
    if (!r) return STATUS_IDLE;
    [r->_lock lock];
    uint32_t status = r->_status;
    [r->_lock unlock];
    return status;
}

// Why it failed.
size_t gifme_capture_fault(uint8_t *out, size_t room) {
    @autoreleasepool {
        GifmeRecording *r = current();
        if (!r) return 0;
        [r->_lock lock];
        NSString *fault = r->_fault;
        [r->_lock unlock];
        return fault ? put_text(fault, out, room) : 0;
    }
}

// Seconds since the first frame, or the length when it has stopped.
float gifme_capture_seconds(void) {
    GifmeRecording *r = current();
    if (!r) return 0;
    [r->_lock lock];
    double seconds = r->_began > 0 ? (r->_ended > 0 ? r->_ended : CACurrentMediaTime()) - r->_began : 0;
    [r->_lock unlock];
    return (float)MAX(seconds, 0);
}

uint64_t gifme_capture_size(void) {
    GifmeRecording *r = current();
    return r ? (uint64_t)r->_width << 32 | r->_height : 0;
}

uint64_t gifme_capture_count(void) {
    GifmeRecording *r = current();
    if (!r) return 0;
    [r->_lock lock];
    uint64_t count = r->_frames.length / sizeof(Frame);
    [r->_lock unlock];
    return count;
}

static bool frame_at(GifmeRecording *r, uint64_t index, Frame *frame) {
    if (!r) return false;
    [r->_lock lock];
    bool there = index < r->_frames.length / sizeof(Frame);
    if (there) *frame = ((const Frame *)r->_frames.bytes)[index];
    [r->_lock unlock];
    return there;
}

float gifme_capture_time(uint64_t index) {
    Frame frame;
    return frame_at(current(), index, &frame) ? (float)frame.time : 0;
}

// Writes the frame as BGRA. Zero when it is not there, or is not of the size of `out`.
uint32_t gifme_capture_read(uint64_t index, uint8_t *out, size_t room) {
    GifmeRecording *r = current();
    Frame frame;
    if (!frame_at(r, index, &frame) || room != r->_width * r->_height * 4) return 0;
    uint8_t *packed = malloc(frame.length);
    if (!packed) return 0;
    bool good = pread(r->_file, packed, frame.length, frame.at) == (ssize_t)frame.length
        && compression_decode_buffer(out, room, packed, frame.length, NULL, COMPRESSION_LZ4) == room;
    free(packed);
    return good;
}

// The time of day, for the name of a file.
size_t gifme_capture_stamp(uint8_t *out, size_t room) {
    @autoreleasepool {
        NSDateFormatter *format = [NSDateFormatter new];
        format.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        format.dateFormat = @"yyyy-MM-dd HH.mm.ss";
        return put_text([format stringFromDate:NSDate.date], out, room);
    }
}
