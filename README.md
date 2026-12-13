# G11 KeyRevive for macOS

Brings the G-keys on your Logitech G11 back to life on modern macOS.

Logitech Gaming Software no longer works on current versions of macOS, which leaves the G-keys on the G11 stuck sending F1–F12 and 1–6. G11 KeyRevive is a small menu bar app that makes them programmable again. It needs no kernel extension.

![The settings window, with the G-keys on the left and the action for the selected key on the right](docs/settings.png)

## What it does

- Programs **G1–G18 and MR** to press a key combination, open an app or run a shell command.
- Gives you **three profiles**, switched with M1–M3. The lamp on the keyboard shows which one is active.
- Sets the **backlight** to off, low or high.
- Can start at login.

It can't record macros with several steps. A key sends one combination, but a shell command can do more.

## Requirements

- A Logitech G11 (USB ID `046d:c225`). Other G-series keyboards are not supported.
- macOS 13 or later. It has only been tested on macOS 26 with Apple silicon. The download also contains an Intel version, which is untested.

## Install

1. Download the zip file from the [latest release](https://github.com/MatHo72/G11KeyRevive-macOS/releases/latest), open it, and move `G11KeyRevive.app` to your Applications folder. Then open the app. It is signed and notarized by Apple.

2. In **System Settings → Privacy & Security**, turn on G11 KeyRevive under both:
   - **Input Monitoring**, so it can read the G-keys
   - **Accessibility**, so it can send keystrokes

3. If macOS asks to restart the app, let it. Otherwise quit it from the menu bar and open it again.

The settings window says "G11 connected" when the app has found the keyboard.

## Use

Click the keyboard icon in the menu bar to switch profile, change the backlight or open the settings.

In the settings window, click a key or press it on the keyboard, then choose what it should do. Changes take effect right away. While the window is in front, the G-keys only select keys and don't run their actions.

To give a key a different action in each profile, turn off **Same in all profiles**.

If the menu bar is full and the icon is hidden, open the app again to show the settings window.

## Update

Quit the app from the menu bar, then download the latest release and replace the old app with it. Your settings are kept.

## Uninstall

1. Turn off **Start at login** in the settings window, then quit the app from the menu bar. The G-keys go back to sending F1–F12 and 1–6.
2. Delete `G11KeyRevive.app` from your Applications folder.
3. To remove your settings too, delete `~/Library/Application Support/G11KeyRevive`.
4. Remove G11 KeyRevive from Input Monitoring and Accessibility in System Settings.

## Troubleshooting

- **The G-keys do nothing.** Close the settings window and try again. If that doesn't help, check both permissions above and restart the app.
- **Opening apps works, but key combinations don't.** The Accessibility permission is missing. Turn it off and on again.
- **A key combination does something else, such as switching windows.** macOS already uses it. Several combinations of Control and an F-key are taken, for example ⌃F4 and ⌃⇧F4. Choose another combination, or turn off the macOS shortcut in **System Settings → Keyboard → Keyboard Shortcuts**.
- **The G-keys type F1–F12 or numbers.** The app isn't running or hasn't connected. This is how the keyboard works on its own, and it goes back to this when you quit the app.
- **The Windows and Application keys don't work.** Set the PC/Joystick switch on the keyboard to **PC**.

If that doesn't solve it, [open an issue](https://github.com/MatHo72/G11KeyRevive-macOS/issues) with your macOS version and what the settings window says about the connection.

## Privacy

The app only opens the part of the keyboard that handles the G-keys and M-keys. It never reads what you type on the regular keys, and it makes no network connections.

Settings are stored in `~/Library/Application Support/G11KeyRevive/config.json`.

## Command line

`swift build -c release` also builds `.build/release/g11ctl`, which is mainly for troubleshooting. Its output is in Swedish.

| Command | What it does |
|---|---|
| `g11ctl light [0\|1\|2]` | Shows or sets the backlight |
| `g11ctl run [config.json]` | Runs the key actions without the app |
| `g11ctl list` | Lists the keyboard's HID interfaces |
| `g11ctl watch` | Prints raw reports as you press G-keys and M-keys |

Don't use `g11ctl run` while the app is running, or every action happens twice. `list` and `watch` accept `--all` to include other Logitech devices. `watch --all` also prints everything you type on the regular keys, so be careful where you share its output.

See [config.example.json](config.example.json) for the file format. Key names refer to positions on a US keyboard.

## Build it yourself

You need Xcode or its command line tools (`xcode-select --install`).

```
git clone https://github.com/MatHo72/G11KeyRevive-macOS.git
cd G11KeyRevive-macOS
./scripts/build-app.sh
open ~/Applications/G11KeyRevive.app
```

This installs the app in the Applications folder in your home folder. Remove the downloaded version first, so you don't have two copies.

Without an Apple Development certificate, macOS forgets the two permissions each time you rebuild the app. Remove G11 KeyRevive from both lists and add it again.

## How it works

The G11 is a G15 without the display and uses the same protocol. The app reads its HID reports through IOHIDManager and tells the keyboard to stop sending F1–F12 and 1–6. The Linux driver [hid-lg-g15](https://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git/tree/drivers/hid/hid-lg-g15.c) was the reference for the protocol.

## License

[MIT](LICENSE)

## Disclaimer

This is an independent project. It is not affiliated with or endorsed by Logitech or Apple.
