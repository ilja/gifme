# Gifme

A small macOS app that records a part of the screen and saves it as a GIF. It is written in [Blood](https://blood-lang.org) 0.0.27. Load the `blood` skill before you read or write `.blood` files.

- `src/session.blood`: what the user is doing, as plain data. No clock, file or window.
- `src/view.blood`: how the windows look. `src/screening.blood` puts the frames of the recording in them.
- `src/main.blood`: `App` ties it together: the clock, the recording, saving, and the windows.
- `src/render.blood`, `palette.blood`, `gif.blood`: from frames to the bytes of a GIF. `maker.blood` does that on a thread of its own.
- `native/`: what Blood cannot do yet: capturing the screen, and the window with a hole.

`Capture` and `Viewfinder` are services, so a test has a screen that is not real. See `src/app_tests.blood` for the whole way from Record to a file.

## Checking

Run `just qa` before a commit. It opens no window.

Do not open Gifme on the user's desktop to check something: it takes the focus and covers what the user is doing. That goes for `just run`, for the app itself, and for driving it with other tools. Use these instead:

- `just test`, which clicks and drags without a window.
- `just snap`, which writes pictures of the windows to `target/snap` without showing one. Look at them after a change to the view.

Only the real app shows whether the hole, clicks through it, moving, resizing and the capture of the screen work. When a change touches those, ask the user first, or ask the user to try it.

`gifme --record` records the real screen without a window. What is on it may be private, so do not commit or share it.

## Releasing

`just release` makes a new version public on GitHub and in the Homebrew tap. Run it only when the user asks for it.
