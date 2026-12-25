# Flip

A tiny macOS menu bar app that switches between two display arrangements: laptop beside the monitor, or laptop below it.

| Shortcut | Action |
|---|---|
| `⌃⌥⌘D` | Flip to the other layout |
| `⌃⌥⌘1` | Side by Side |
| `⌃⌥⌘2` | Stacked |

A small overlay on each screen confirms the switch.

## Install

Needs an Apple silicon Mac on macOS 14 or later, with Xcode or its Command Line Tools.

```sh
./build.sh
open ~/Applications/Flip.app
```

Flip turns on Open at Login the first time it runs. You can turn it off in its menu.

## Set your layouts

Flip starts with default positions for a laptop and one monitor. To use your own, arrange the displays in System Settings, then choose **Save Current as Side by Side** or **Save Current as Stacked** from the Flip menu. The main display is saved too.

## Command line

```sh
~/Applications/Flip.app/Contents/MacOS/Flip --flip
~/Applications/Flip.app/Contents/MacOS/Flip --status
~/Applications/Flip.app/Contents/MacOS/Flip --save side   # or stacked
```
