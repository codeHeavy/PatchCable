# PatchCable

A lightweight wired audio patchbay built in Odin. Plug cables between hardware inputs, running applications, hardware outputs, and virtual audio buses.

![PatchCable](assets/screenshot.png)

## Features

- Route any audio input device to any output device.
- Route individual applications to different output devices.

## Supported Platforms

- Windows 10 and Windows 11.

## Controls

| Action | Control |
| :--- | :--- |
| Plug a cable | Left-drag from a Source jack to a Destination jack (or vice versa) |
| Unplug a cable | Right-click a cable |
| Unplug all cables on a device/app | Right-click the device/app card |
| Mute / unmute cable | Left-click a cable |
| Adjust cable gain (0% - 200%) | Hover a cable and scroll the mouse wheel |
| Scroll device lists | Scroll over the Left or Right rack |
| Refresh devices & apps | `F5`, `R`, or **REFRESH** |
| Save / Load preset | `Ctrl+S` / `Ctrl+L` or **SAVE** / **LOAD** |
| Controls help overlay | `F1`, `H`, or **HELP** (`Esc` to close) |
| Minimize to system tray | **TRAY** (click tray icon to restore, right-click for menu) |

## Building

Requires [Odin](https://odin-lang.org/) and Visual Studio Build Tools (Windows SDK + MSVC).

```bat
build.bat              # Debug build   -> build\debug\PatchCable.exe
build.bat release      # Release build -> build\release\PatchCable.exe
build.bat run          # Build and run debug
build.bat run-release  # Build and run release
build.bat test         # Run all tests (tests\platform, tests\core, tests\win32)
```
