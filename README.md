<img src="art/icon.png" width="96" alt="">

# BloodBind

Remap mouse buttons on Windows, with profiles you can switch from anywhere. Written in [Blood](https://blood-lang.org).

Run `BloodBind-Setup.exe` and click **Install**. After that, open BloodBind from the Start menu. Run a newer setup file to update; your settings are kept. Remove it from Windows Settings, under Installed apps.

To use it without installing, run it with `--portable`.

- **Change a button:** click its card, press the keys you want, then Save. Or choose **Open an app** and pick one from the list of installed apps; type to search it. **Browse** finds any other file, and you can paste a folder or web address into the search field.
- **More than two side buttons:** click **My mouse has more buttons**, press the button on your mouse, then click the key that lights up. If nothing lights up, set that button to an unused key such as F13 in the mouse maker's software first.
- **Switch profile:** press Ctrl+Alt+Z. Keep Ctrl+Alt held and press Z again, hold Z, or turn the wheel to move through the list. Click the shortcut in the window to change it.
- **Pause or quit:** right-click the mouse icon in the tray. Closing the window leaves your buttons working.
- **Start with Windows:** on unless you turn the switch off, when installing or later in the window.
- **Updates:** BloodBind asks GitHub for the newest release a minute after it starts, every hour after that, and when you open its window. If there is one, you get one notification and an **Update** button. Nothing is installed until you click it. **Later** stops the notifications for that version.

## Good to know

- Windows can't tell a key sent by the mouse from the same key on the keyboard, so remapping it changes both. F13 to F24 avoid this.
- Buttons act normally while BloodBind's own window is in front, so you can press them to find them.
- Apps running as administrator ignore remaps unless BloodBind also runs as administrator.

## Settings

Everything is in `%LOCALAPPDATA%\Programs\BloodBind\bloodbind.json`:

```json
{ "button": "Mouse Back", "send": "Ctrl+Shift+T" }
{ "button": "F13", "open": "C:\\Windows\\notepad.exe" }
```

Quit from the tray and start again after editing it by hand.

## Build

`pwsh -File build.ps1` checks, tests and builds. It needs Blood 0.0.22, LLVM and the Visual Studio C++ tools. The tests use their own names, so an installed BloodBind can stay open.

`tools/live-test.ps1`, `tools/ui-test.ps1` and `tools/install-test.ps1` test a built program on the real desktop. `tools/make-art.ps1` remakes the icon and logo from the pictures in `art/`.

| File | What it does |
|---|---|
| `app/decide.blood` | decides what each press does |
| `app/engine.blood` | hooks, sending keys, opening apps, tray |
| `app/switcher.blood` | the list shown while switching profiles |
| `app/window.blood`, `app/keyboard.blood` | the settings window |
| `app/install.blood`, `app/shortcut.c` | installing, updating and removing |
| `app/update.blood`, `app/download.c` | finding and installing new releases |
| `app/apps.blood`, `app/apps.c` | the list of installed apps |
| `app/startup.blood` | starting with Windows |
| `app/config.blood`, `app/keys.blood` | the settings file and key names |
| `pkg/` | Blood's own UI library, v0.0.22 (MIT), included because `blood pkg add` fails with Git 2.56 on Windows. One line in `pkg/ui/win/shell_win.c` is changed, to show the icon |

## Release

1. Raise the version in `app/update.blood`, `app/package.blood` and `art/app.rc`, then build.
2. Publish a GitHub release tagged like `v0.3.0`, with `BloodBind-Setup.exe` attached under exactly that name. Drafts and pre-releases are not offered to anyone.

## License

Source-available under the [MIT + No Capture License (MITNC-1.1)](LICENSE). The Blood parts keep their own [MIT license](THIRD-PARTY-NOTICES.md).
