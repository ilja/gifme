// Makes a hole in the window that `ui` opened: the screen shows there, and the mouse goes to what is under it.
#import <AppKit/AppKit.h>

typedef struct { float left, top, right, bottom; } Chrome;

static __weak NSWindow *viewfinder;
static Chrome chrome;
static NSTimer *follower;
static NSRect held_frame;
static NSPoint held_mouse;

static NSRect hole_of(NSWindow *window) {
    NSRect frame = window.frame;
    return NSMakeRect(frame.origin.x + chrome.left, frame.origin.y + chrome.bottom,
                      frame.size.width - chrome.left - chrome.right, frame.size.height - chrome.top - chrome.bottom);
}

// A window takes the mouse everywhere or nowhere, so this changes as the mouse goes in and out of the hole.
static void follow_mouse(void) {
    NSWindow *window = viewfinder;
    if (!window.visible) return;
    // A drag that began on the window goes on over the hole.
    if (NSEvent.pressedMouseButtons != 0) return;
    BOOL inside = NSPointInRect(NSEvent.mouseLocation, hole_of(window));
    if (window.ignoresMouseEvents != inside) window.ignoresMouseEvents = inside;
}

static void open_hole(NSWindow *window) {
    window.opaque = NO;
    window.backgroundColor = NSColor.clearColor;
    window.level = NSFloatingWindowLevel;
    window.collectionBehavior = NSWindowCollectionBehaviorFullScreenNone;
    // `ui` lays a plain opaque view under all that it draws.
    for (NSView *view in window.contentView.subviews)
        if ([view isMemberOfClass:NSView.class] && view.layer.opaque) view.hidden = YES;
}

// Finds the window by its title, which macOS does not show. Asked again it only sets whether the window is locked.
void gifme_viewfinder_open(const uint8_t *title, size_t length, const float *edges, size_t count, uint32_t locked) {
    if (count < 4) return;
    chrome = (Chrome){edges[0], edges[1], edges[2], edges[3]};
    NSString *name = [[NSString alloc] initWithBytes:title length:length encoding:NSUTF8StringEncoding];
    NSWindow *found = nil;
    for (NSWindow *window in NSApp.windows)
        if (window.visible && [window.title isEqualToString:name]) found = window;
    if (!found) return;
    if (found != viewfinder) {
        viewfinder = found;
        open_hole(found);
    }
    found.movable = !locked;
    NSWindowStyleMask mask = locked ? found.styleMask & ~NSWindowStyleMaskResizable : found.styleMask | NSWindowStyleMaskResizable;
    if (found.styleMask != mask) found.styleMask = mask;
    if (follower) return;
    follower = [NSTimer timerWithTimeInterval:1.0 / 60.0 repeats:YES block:^(NSTimer *timer) {
        if (viewfinder.visible) return follow_mouse();
        [timer invalidate];
        follower = nil;
        viewfinder = nil;
    }];
    [NSRunLoop.mainRunLoop addTimer:follower forMode:NSRunLoopCommonModes];
}

// The bottom left of the window on the screen.
void gifme_viewfinder_place(float *place, size_t count) {
    NSWindow *window = viewfinder;
    if (!window || count < 2) return;
    place[0] = (float)window.frame.origin.x;
    place[1] = (float)window.frame.origin.y;
}

// How far the mouse went since the drag began. It is asked of the screen, as the window moves along with the mouse.
static NSPoint dragged(NSWindow *window, uint32_t began) {
    NSPoint mouse = NSEvent.mouseLocation;
    if (began) {
        held_frame = window.frame;
        held_mouse = mouse;
    }
    return NSMakePoint(round(mouse.x - held_mouse.x), round(mouse.y - held_mouse.y));
}

// Moves the window along with the mouse.
void gifme_viewfinder_move(uint32_t began) {
    NSWindow *window = viewfinder;
    if (!window) return;
    NSPoint by = dragged(window, began);
    [window setFrameOrigin:NSMakePoint(held_frame.origin.x + by.x, held_frame.origin.y + by.y)];
}

// Sizes the window from its bottom right corner.
void gifme_viewfinder_size(uint32_t began) {
    NSWindow *window = viewfinder;
    if (!window) return;
    NSPoint by = dragged(window, began);
    CGFloat width = MAX(held_frame.size.width + by.x, window.minSize.width);
    CGFloat height = MAX(held_frame.size.height - by.y, window.minSize.height);
    [window setFrame:NSMakeRect(held_frame.origin.x, NSMaxY(held_frame) - height, width, height) display:YES];
}
