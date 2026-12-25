# Mira

A tiny macOS menu bar app that switches between two display arrangements: laptop beside the monitor, or laptop below it.

| Shortcut | Action |
|---|---|
| `⌃⌥⌘D` | Switch to the other layout |
| `⌃⌥⌘1` | Side by Side |
| `⌃⌥⌘2` | Stacked |

A small overlay on each screen confirms the switch.

## Install

Needs an Apple silicon Mac on macOS 14 or later, with Xcode or its Command Line Tools.

```sh
./build.sh
open ~/Applications/Mira.app
```

Mira turns on Open at Login the first time it runs. You can turn it off in its menu.

## Set your layouts

Mira starts with default positions for a laptop and one monitor. To use your own, arrange the displays in System Settings, then choose **Save Current as Side by Side** or **Save Current as Stacked** from the Mira menu. The main display is saved too.

## Command line

```sh
~/Applications/Mira.app/Contents/MacOS/Mira --flip
~/Applications/Mira.app/Contents/MacOS/Mira --status
~/Applications/Mira.app/Contents/MacOS/Mira --save side   # or stacked
```
