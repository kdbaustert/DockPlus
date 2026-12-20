<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="DockPlus icon">
</p>

<h1 align="center">DockPlus</h1>

<p align="center">A Dock replacement for macOS.</p>

<p align="center">
  <img src="docs/dock.png" alt="The DockPlus dock: pinned apps, the Trash, and the now playing, weather and clock widgets">
</p>

DockPlus draws its own Liquid Glass dock and keeps the macOS Dock hidden. The system Dock stays
running, because it also draws the app switcher, Mission Control and Spaces; DockPlus just keeps it out of
sight.

## Features

- **Pinned and running apps**, with Finder always first and the Trash at the end. Drag icons to
  reorder them, drag one off the dock to remove it, drop apps on the dock to pin them, drop files
  on an app to open them with it, and drop a disk on the Trash to eject it.
- **Recent apps.** Optionally, the last three apps you quit appear after the running apps, as
  with the macOS Dock's "Show suggested and recent apps" option.
- **Badges.** Unread counts from Mail, Messages, Slack and other apps show on their icons, as
  they do in the macOS Dock.
- **Mouse shortcuts.** Middle-click a running app to open a new window. Optionally, scroll over its
  icon to step through its windows on the current Desktop.
- **Keyboard shortcut.** Optionally, one shortcut shows the dock from any app with its pinned apps
  numbered, and 1 to 9 opens one.
- **Window previews.** Rest the pointer on a running app to see its windows, then click one to go
  to it, even on another Desktop or display. Buttons on each preview close, minimize or snap the
  window to the left half, the right half or the whole screen.
- **Minimized windows** sit beside the Trash as their own snapshot tiles, as in the macOS Dock.
- **Widgets:** now playing (Spotify and Music, with playback controls), weather, a clock, your
  next calendar event today, with a Join button for Zoom, Meet and Teams calls, battery charge on Macs that have a battery, keep awake, which
  stops your Mac and its display from sleeping until you turn it off or for a set time, and CPU
  and memory, which show how much of each the whole Mac is using. You can reorder them by
  dragging.
- **Stacks** for folders such as Downloads, shown as a menu or a grid, each with its own sort order and subfolders you can open, and **spacers** to group icons. In a grid, press Space to preview the file under the pointer. Drop files on a stack to move them into its folder, or hold Option to copy them.
- **Download progress.** A stack's icon shows a bar while a file downloads into its folder. This works with apps that report their progress to macOS; Chrome does.
- **Profiles.** Save sets of pinned apps, stacks and widgets, such as Work and Personal, and switch between them from the menu-bar icon or Settings ▸ General.
- **Shortcuts actions.** Show the dock, set Keep Awake, set auto-hide or choose the dock's display from the Shortcuts app.
- **Magnification**, with adjustable amount and reach, and an option to start growing as the
  pointer approaches.
- **Auto-hide**, with adjustable sensitivity, delay and speed.
- **Multiple displays:** follow the pointer, stay on the primary display, pick one, or show a dock
  on every display.
- **Appearance:** bottom, left or right edge, icon size, corner radius, bar opacity, icon shadows and
  running-app dots. When the dock fills its edge, the icons shrink to fit, as in the macOS Dock.
- **Settings sync** through iCloud Drive, plus import and export.
- **Automatic updates** through Sparkle.
- **VoiceOver.** Every icon, minimized window and widget is labelled and can be pressed, and the
  now playing widget offers next and previous track actions.

## Requirements

macOS 26 or later, on Apple silicon or Intel.

## Install

Download the latest release from
[Releases](https://github.com/kdbaustert/DockPlus/releases), unzip it, and move `DockPlus.app` to
`/Applications`. DockPlus checks for updates daily and installs them when you ask.

Releases are not notarized yet, so the first launch needs right-click → **Open**, or
`xattr -cr /Applications/DockPlus.app` in Terminal. Updates after that arrive through Sparkle, which
checks each one against the release signing key.

### Permissions

DockPlus asks for these when it first needs them. You can review them under **Settings › General ›
Permissions**.

- **Screen Recording** to show window previews.
- **Accessibility** to restore, close and switch to specific windows, and to show app badges.
- **Automation** to control Finder (emptying the Trash) and Spotify or Music (the now playing
  widget).
- **Calendars**, only if you turn on the calendar widget, to show your next event.

## Privacy

No telemetry, analytics, crash reporting, or account. DockPlus makes only these network requests:

- The daily update check, which fetches the release feed from GitHub Pages and sends nothing
  about you or your Mac.
- If you turn on the weather widget, the city you enter goes to
  [Open-Meteo](https://open-meteo.com) to look up its forecast. The widget is off by default.

The calendar widget reads today's events on your Mac to show the next one. Nothing from your
calendars leaves your Mac, and DockPlus asks for access only when you turn the widget on. The recent
apps list is kept on your Mac and is not synced through iCloud with your other settings.

## Contributing

Issues and pull requests are welcome. To build and test:

```sh
./build.sh            # builds build/DockPlus.app
./build.sh --install  # also copies it to /Applications and relaunches it
swift test            # the test suite; CI runs it on every push and pull request
```

Building needs Xcode 26 or later. A plain `./build.sh` leaves out the update feed, so that build
never updates itself. `./build.sh --install` keeps the feed, so the installed copy checks for
updates like a release does.

## License

DockPlus is licensed under the [GNU General Public License v3.0](LICENSE).

Built by [@kdbaustert](https://github.com/kdbaustert).
