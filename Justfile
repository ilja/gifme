export PATH := env("PATH") + ":" + env("HOME") + "/.blood/bin"

# List the recipes
default:
    @just --list

# Open Gifme
run: app
    open -n target/Gifme.app

# Run the tests, or only those in TARGETS
test *TARGETS:
    blood test {{TARGETS}}

# Check types and ownership
check:
    blood check

# Look for style problems
lint:
    blood lint src/

# Build the optimised program at target/gifme
build:
    mkdir -p target
    blood build gifme.main -o target/gifme

# Build target/Gifme.app, with the version from package.blood, and the icon when there is one
app: build
    #!/bin/sh
    set -e
    app=target/Gifme.app
    # A new one each time: macOS ends a program whose file changes while it runs.
    rm -rf "$app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    cp target/gifme "$app/Contents/MacOS/Gifme"
    version=$(sed -n 's/^ *version: "\(.*\)".*/\1/p' package.blood)
    sed "s/VERSION/$version/" mac/Info.plist > "$app/Contents/Info.plist"
    if [ -e mac/Gifme.png ]; then
        set=target/Gifme.iconset
        rm -rf "$set"
        mkdir "$set"
        for size in 16 32 128 256 512; do
            sips -z $size $size mac/Gifme.png --out "$set/icon_${size}x${size}.png" > /dev/null
            sips -z $((size * 2)) $((size * 2)) mac/Gifme.png --out "$set/icon_${size}x${size}@2x.png" > /dev/null
        done
        iconutil -c icns "$set" -o "$app/Contents/Resources/Gifme.icns"
    fi
    # With a certificate, macOS knows a new build as the same app, and the permission to record the screen stays.
    identity=$(security find-identity -v -p codesigning | awk '/Apple Development|Developer ID Application/ { print $2; exit }')
    codesign --force --sign "${identity:--}" "$app"
    touch "$app"

# Put Gifme in /Applications
install: app
    rm -rf /Applications/Gifme.app
    cp -R target/Gifme.app /Applications/

# Take pictures of the windows without opening one, in target/snap
snap *PICTURES="choosing recording editing trimming small cropped cropping": build
    mkdir -p target/snap
    for picture in {{PICTURES}}; do target/gifme --snap $picture target/snap/$picture.png; done

# Everything that must pass before a commit
qa: check lint test build

# Release a new version on GitHub and in the Homebrew tap. STEP is patch, minor, major or a version such as 1.2.3
release STEP="patch":
    scripts/release.sh {{STEP}}
