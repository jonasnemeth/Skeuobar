# Skeuobar

**Gel, metal and glass for your Mac's menu bar.**

![Eight of the built-in themes](docs/themes.png)

<sub>Drawn from the values of the built-in themes. These are not screenshots.</sub>

Remember when the menu bar had pinstripes? Skeuobar brings them back, along with brushed metal,
glossy gel and frosted glass. If you prefer things modern, it does real Liquid Glass too.

It is quiet on purpose: no animations, no account, no tracking.

## What it does

- **23 themes.** Retro desktops from 2001 to 2014, glass from the Vista days, Liquid Glass, and a
  few modern ones.
- **Your own themes.** Change color, material, shape, border and gloss, then share the result as a
  file.
- **Readable menus.** Pick the color of the menu bar text, without changing your wallpaper.
- **Light and dark.** Use a different theme for each.
- **Notch aware.** Split the bar into two islands around the notch, or let it float.

## Install

You need macOS 14 or later. Liquid Glass and the text color need macOS 26 or later.

### Build it yourself

This takes the Command Line Tools (`xcode-select --install`), not the full Xcode.

    git clone https://github.com/jonasnemeth/Skeuobar.git
    cd Skeuobar
    bash build.sh

Then move `Skeuobar.app` to your Applications folder.

### Download

Finished builds for Apple silicon are on the
[releases page](https://github.com/jonasnemeth/Skeuobar/releases), once there are any. They are not
notarized by Apple yet, so macOS blocks the first launch. To allow it, open System Settings >
Privacy & Security and click Open Anyway.

## Questions

**Does it drain the battery?**
It is built not to. There are no timers. Skeuobar redraws only when a display, the wallpaper
brightness or a setting changes, and it saves settings once, a second after the last change.

**Does it go online?**
Only to ask GitHub for a newer version. That happens when you click Check Now, or once a day if you
turn on automatic checks. They are off by default.

**Does it change my system?**
No. It puts a click-through window behind the menu bar and needs no special permissions. Quit it,
and everything looks like before.

**Why did a colorful menu bar icon change its color?**
The text color applies to everything in the menu bar. Set it to Automatic to get the original
colors back.

**Why do themes look faint on my Mac?**
On macOS 14 and 15, or with "Show menu bar background" turned on, the theme has to go on top of the
menu bar. It stays see-through there so you can read your menus.

## How the text color works

macOS picks white or black text based on the wallpaper, and there is no setting for it. Skeuobar
puts a color filter above the menu bar and the exact inverse below it. The two cancel out for
everything except the text in between. The math is in [`Ink.swift`](Sources/Skeuobar/Ink.swift).

This uses private API (`CABackdropLayer` and `CAFilter`), and so does Liquid Glass in a window
without focus. A macOS update can break either of them.

## Contributing

[Bug reports](https://github.com/jonasnemeth/Skeuobar/issues) and new themes are welcome. For a
bug, please include your macOS version and a screenshot of the menu bar. To add a language, copy a
folder in `Localization` and translate it.

## License

Made by [Jonas Nemeth](https://github.com/jonasnemeth). Skeuobar is free software under the
[GNU General Public License](LICENSE), version 3 or later.

Skeuobar is not affiliated with Apple or Microsoft.
