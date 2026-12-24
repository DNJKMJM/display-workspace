<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="DisplayWorkspace icon">
</p>

<h1 align="center">DisplayWorkspace</h1>

<p align="center">
  A macOS menu bar app that lets you choose what each connected display shows.<br>
  Workspaces per display, resolution, brightness, Night Shift, and display on/off — in one panel.
</p>

<p align="center">English | <a href="README.ja.md">日本語</a></p>

<p align="center">
  <img src="docs/images/panel.png" width="320" alt="The panel: each display with its workspace buttons, resolution, and brightness, and the list of pinned windows">
  &nbsp;&nbsp;
  <img src="docs/images/settings.png" width="400" alt="Settings: number of workspaces, keyboard shortcuts, display names, language">
</p>

<p align="center">
  <img src="docs/images/window-picker.png" width="512" alt="The window list shown after ⌘Tab: choose which window of the app to use. Pinned windows are marked with a pin">
</p>

<p align="center"><sub>Shown in Japanese. The app is available in 9 languages.</sub></p>

## Features

- **Workspaces per display.** Pick which workspace (1–7) each display shows, and swap the contents of two displays with one click. DisplayWorkspace manages its own workspaces and does not use the Spaces of macOS
- **Keyboard shortcuts.** Control + Option + 1–7 shows that workspace on the display under the pointer. If the workspace is already shown on a display, its front window becomes the active one instead (the modifier keys can be changed in Settings)
- **Move and pin windows.** Control + Option + Shift + 1–7 moves the window in use to that workspace, even one that is not shown on any display. Control + Option + Shift + 0 pins the window in use: a pinned window stays in its workspace when you select its app (the modifier keys can be changed in Settings)
- **Choose what happens when you select an app.** When you pick an app with ⌘Tab or the Dock, DisplayWorkspace can bring its window to the current workspace (the default), switch the display to the workspace of that window, or do nothing (it tells you which workspace the window is in when you cannot see any window of the app). New windows always open on the display with the pointer
- **Resolution.** Change the scaling of each display from a list
- **Brightness.** The built-in display, and external displays that answer DDC/CI (needs a monitor and a connection that pass DDC commands; many docks and adapters do not)
- **Night Shift.** On/off and color temperature
- **Display on/off.** An off display is mirrored onto a lit one, so its windows and the pointer move to the display that stays on, and then darkened
- **Settings.** Number of workspaces, display names, language, launch at login
- A menu bar icon only: no Dock icon, no window

DisplayWorkspace does not tile your windows, does not require disabling SIP, does not depend on other tools, and never connects to the network.

## Requirements

- macOS 14 (Sonoma) or later
- Apple silicon Mac

## Install

1. Download `DisplayWorkspace.zip` from the [latest release](../../releases/latest)
2. Open the zip and move `DisplayWorkspace.app` to your Applications folder
3. Open it. The first time, macOS refuses to open it (see below)

### Opening the app the first time

DisplayWorkspace is not notarized by Apple (notarization needs a paid Apple Developer membership), so macOS blocks it the first time.

1. Double-click `DisplayWorkspace.app`. A dialog says the app cannot be opened. Click **Done**
2. Open **System Settings** → **Privacy & Security**
3. Scroll down to **Security**. Next to "DisplayWorkspace was blocked…", click **Open Anyway**
4. Click **Open Anyway** again in the dialog and enter your password

On macOS 14 you can instead right-click the app, choose **Open**, and click **Open** in the dialog.

You only need to do this once per version.

### Allowing Accessibility

Workspaces move windows through the Accessibility API, so they need that permission. Everything else works without it.

1. Click the DisplayWorkspace icon in the menu bar
2. Click the button in the notice about Accessibility. System Settings opens
3. Turn on the switch for **DisplayWorkspace**
4. The app restarts by itself, and the workspace buttons appear in the panel. If they do not, click **Restart DisplayWorkspace** in the panel

**After updating to a new version, allow it again.** Each version is signed differently (the app is not signed with a paid developer certificate), so macOS treats it as a new app. In System Settings → Privacy & Security → Accessibility, select DisplayWorkspace, click **−** to remove it, and then repeat the steps above.

## How to use

### The panel

Click the menu bar icon to open the panel.

- **Show a workspace on a display.** Click a number under that display
- **Swap two displays.** Click the number that another display is showing. The two displays trade workspaces
- **See and unpin pinned windows.** Pinned windows are listed under **Pinned Windows**. Click **Unpin** next to one
- **Turn a display off.** Click the power button next to its name. Click it again to turn the display back on
- **Change settings.** Click **Settings** at the bottom of the panel. Changes take effect when you click **Apply**

### Shortcuts (always on)

| Keys | What happens |
|---|---|
| Control + Option + number | Shows that workspace on the display with the pointer. If the workspace is already shown on a display, nothing is swapped: the front window of that workspace becomes the active window |
| Control + Option + Shift + number | Moves the window in use to that workspace, even one that is not shown on any display. You stay where you are: the next window in the workspace you were using becomes the active window. A pinned window is not moved; “Pinned to Workspace N” appears instead |
| Control + Option + Shift + 0 | Pins the window in use, or unpins it |

The modifier keys of each shortcut can be changed in Settings. You can also move a window by dragging it to a display that shows the workspace you want.

### When you select an app

Settings has one choice, **When an app is selected with ⌘Command + Tab or the Dock**, with three options. It applies to ⌘Tab, a click on a Dock icon, a window chosen by name from the menu of a Dock icon, and the window list described below.

| The window of the app is… | Bring its window to the current workspace (default) | Switch to the workspace of its window | Do nothing |
|---|---|---|---|
| in a workspace that is not shown, not pinned | The window comes to the workspace on the display with the pointer | The display with the pointer switches to the workspace of the window | The window stays. If the app has another window you can see, that one becomes the active window. If it has none, “In Workspace N” appears |
| in a workspace that is not shown, pinned | The window stays. “Pinned to Workspace N” appears | Same as above: the display switches | Same as above |
| shown on another display, not pinned | The window moves to the display with the pointer | The window stays and becomes the active window where it is | The window stays and becomes the active window where it is |
| shown on another display, pinned | The window stays and becomes the active window where it is | Same as above | Same as above |

- **Apps that are not open yet, and new windows,** always open in the workspace on the display with the pointer, whichever option you chose
- **Apps with two or more windows.** After ⌘Tab, a list of the windows of the app appears on the display with the pointer. Choose one with ↑ ↓ and Return, a number key, or a click; Esc closes the list. The window you choose is then handled by the option above. Pinned windows have a pin mark. The list does not appear with **Do nothing**
- **To pick one window of an app from the Dock,** right-click the icon and choose the window by name

### Pinned windows

Pin a window when you have decided where it lives and do not want it to follow you.

- The pin belongs to one window, not to the app. Other windows of the same app are not affected
- A pinned window is never moved by selecting its app or by the move shortcut. Dragging it to another display still moves it, and it stays pinned in the new workspace
- Minimizing or entering full screen keeps the pin: the window comes back in its own workspace
- The pin is removed when the window is closed, or when the app quits

## What input DisplayWorkspace watches

To open windows on the display with the pointer, and to receive its shortcuts, DisplayWorkspace watches only the things below. None of it is stored or sent.

- Mouse button presses and releases (to decide where a window restored from the Dock appears, and to know that a window was chosen from an app’s Dock menu)
- The ⌘ and Tab keys (to know that an app was chosen with ⌘Tab). No other key is read
- The shortcuts chosen in Settings (Control + Option + number, and so on). They are registered with macOS, which tells DisplayWorkspace only when one of those combinations is pressed
- For 10 seconds after the Mac wakes from sleep (up to 60 seconds while an external display is still coming back), how long ago the mouse was last dragged (so that a window you just moved is not put back on its old display). Where you dragged is not read

- The same thing as after waking from sleep, for 10 seconds after a display is connected or disconnected

While the window list after ⌘Tab is open, it receives the keys you press, like any window you type in.

### What is written to the Mac’s log

So that a problem can be traced, DisplayWorkspace writes one line to the macOS log when the Mac goes to sleep or wakes, when a display is added or removed, and when a window is recorded into a different workspace. A line holds only the name of the event and numbers (how many displays, which workspace number, how many windows). App names, window titles, display names, keys, and pointer positions are never written. The log stays on this Mac; DisplayWorkspace does not read it back or send it anywhere, and macOS removes old entries on its own. You can read it yourself in Terminal:

```bash
log show --last 12h --predicate 'subsystem == "io.github.displayworkspace.app"'
```

## Languages

English, 日本語, 한국어, 简体中文, 繁體中文, Español, Français, Deutsch, Português (Brasil).

**Help wanted:** everything except English and Japanese was machine-translated and has not been reviewed by a native speaker. If a translation reads oddly, please open an issue, or send a pull request that edits `DisplayWorkspace/Localizable.xcstrings` (Xcode opens it as a table of every string in every language).

## Known limitations

- External brightness (DDC/CI) has not been verified on real hardware yet: the development machine has no monitor that answers DDC/CI. Displays that do not answer are shown as unsupported.
- With two or more external displays, external brightness is disabled for all of them (the app cannot yet tell which DDC channel belongs to which display).
- Turning a display off is not a real disconnect. On monitors without DDC/CI the backlight stays on (the image is black). Windows gathered on the remaining display do not move back when you turn the display on again. A monitor put into standby may need its own power button to wake up.
- Workspaces hide windows by moving them just outside the screen. If DisplayWorkspace is force-quit, those windows stay there until you start DisplayWorkspace again (it brings them back on launch).
- Full-screen and minimized windows are left alone. They join the workspace of the display they appear on once you leave full screen or restore them from the Dock. A minimized window does not remember the workspace it was in (only a pinned window does: it comes back in its own workspace). So the table under “When you select an app” does not apply to minimized windows: with **Bring** they come back on the display with the pointer, and with **Switch** and **Do nothing** on the display where they were minimized.
- Tested only on macOS 26. macOS 14 and 15 build but are untested.

## Uninstall

1. Click **Quit DisplayWorkspace** at the bottom of the panel
2. Move `DisplayWorkspace.app` to the Trash
3. To also remove the saved settings, run:

```bash
defaults delete io.github.displayworkspace.app
```

## Build from source

Needs Xcode 26 or later.

```bash
xcodebuild -project DisplayWorkspace.xcodeproj -scheme DisplayWorkspace -configuration Release -derivedDataPath build build
```

The app is created at `build/Build/Products/Release/DisplayWorkspace.app`.

Run the tests:

```bash
xcodebuild -project DisplayWorkspace.xcodeproj -scheme DisplayWorkspace -derivedDataPath build test
```

## License

[MIT](LICENSE)
