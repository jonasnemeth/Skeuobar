# Skeuobar

Gel, metal and glass for your Mac's menu bar, by Jonas Nemeth.

Skeuobar gives the menu bar a new color, material and shape. It comes with real Liquid Glass, a
few modern looks, and a set of retro themes inspired by Mac OS X from 2001 to 2014 and by
Windows Vista and 7. You can change every theme or make your own.

It can also change the color of the menu bar text, without touching your wallpaper.

It is quiet on purpose. No animations, no account, no tracking, and it never goes online.

## Install

There is no download yet, so you build it yourself. You need macOS 14 or later and the Command
Line Tools (`xcode-select --install`). A full Xcode is not required.

    git clone https://github.com/jonasnemeth/Skeuobar.git
    cd Skeuobar
    bash build.sh

Then move `Skeuobar.app` to your Applications folder. Liquid Glass and the text color need
macOS 26 or later.

## Use

Click the icon in the menu bar to turn the theme on or off, or to open the settings. There you
can:

- pick a theme and change its color, material, shape and text color
- use a different theme in Dark Mode
- import and export themes as JSON files
- choose the icon that Skeuobar shows in the menu bar

The app follows your system language: English, German, French, Spanish or Italian.

## How it works

Skeuobar places a click-through window behind the menu bar, one per display. It changes no
system files and needs no special permissions. Quit it, and everything looks like before.

**Text color.** macOS picks white or black text based on the wallpaper. Skeuobar puts a color
filter above the menu bar and the exact inverse below it. The two cancel out for everything
except the text in between. The math is in [`Ink.swift`](Sources/Skeuobar/Ink.swift).

**Energy and disk.** There are no timers and nothing is polled. Skeuobar redraws only when a
display, the wallpaper brightness or a setting changes. Settings are written once, a second after
the last change.

**Private API.** The text color uses `CABackdropLayer` and `CAFilter`, and Liquid Glass needs two
private `NSWindow` methods to look right in a window without focus. A macOS update can break
either of them.

## Known limits

- Colorful menu bar icons can change color when you set a text color.
- On macOS 14 and 15, or with "Show menu bar background" turned on, the theme is drawn on top of
  the menu bar. Its opacity is limited there, and glass and text color are not available.

## Contributing

[Bug reports](https://github.com/jonasnemeth/Skeuobar/issues) and new themes are welcome. For a bug, please include your macOS version and a
screenshot of the menu bar. To add a language, copy a folder in `Localization` and translate it.

## License

Copyright (C) 2026 Jonas Nemeth. Skeuobar is free software under the
[GNU General Public License](LICENSE), version 3 or later.

Skeuobar is not affiliated with Apple or Microsoft.
