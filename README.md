# Gifme

Record a part of your screen on a Mac and save it as a GIF. Written in [Blood](https://github.com/anomalyco/blood).

![The editor, with a preview, a filmstrip and the size of the file](docs/editor.png)

1. Put the window around what you want to record, and press **Record**. You can use what is under it meanwhile.
2. Press **Stop**. A recording stops by itself after 60 seconds.
3. Trim it, and choose the speed, loop, pixel size and frame rate. You always see how large the file is.
4. Press **Save GIF…**

## Install

You need an Apple silicon Mac with macOS 15 or later, the Xcode Command Line Tools, [just](https://github.com/casey/just) and Blood 0.0.26.

```sh
git clone https://github.com/ilja/gifme.git
cd gifme
just install
```

This builds Gifme and puts it in `/Applications`. The first time that you record, macOS asks you to allow screen recording. Run `just` to see what else there is.

## Record from the command line

```sh
/Applications/Gifme.app/Contents/MacOS/Gifme --record 200,200,640,400 3 demo.gif
```

This records 3 seconds of an area at x 200 and y 200, 640 points wide and 400 high. Unlike most tools, y counts from the bottom of the screen.

## License

[MIT](LICENSE)
