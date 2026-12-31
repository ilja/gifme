# Gifme

[![BloodPkg](https://bloodpkg.org/badge/ilja/gifme.svg)](https://bloodpkg.org/pkg/ilja/gifme/)

Record a part of your screen on a Mac and save it as a GIF. Written in Blood ([blood-lang.org](https://blood-lang.org)).

![Gifme records a part of the screen. In the editor both ends are trimmed, and the pixel size and the loop change](docs/gifme.gif)

Gifme recorded this GIF of itself.

1. Put the window around what you want to record, and press **Record**. You can use what is under it meanwhile.
2. Press **Stop**. A recording stops by itself after 60 seconds.
3. Trim it, and choose the speed, loop, pixel size and frame rate. You always see how large the file is.
4. Press **Save GIF…**

## Install

You need an Apple silicon Mac with macOS 15 or later.

```sh
brew install --cask ilja/tap/gifme
```

The first time that you record, macOS asks you to allow screen recording.

Apple has not checked (notarized) Gifme. macOS would refuse to open it for that, so the cask takes away the mark that makes macOS look. If you do not want that, build it yourself.

## Build it yourself

You need the Xcode Command Line Tools, [just](https://github.com/casey/just) and [Blood](https://github.com/anomalyco/blood) 0.0.27.

```sh
git clone https://github.com/ilja/gifme.git
cd gifme
just install
```

This builds Gifme and puts it in `/Applications`. Run `just` to see what else there is.

## License

[MIT](LICENSE)
