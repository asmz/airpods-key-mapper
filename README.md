# AirPods Key Mapper

English | [日本語](README.ja.md)

A macOS menu bar app that sends a keyboard shortcut of your choice (for example `→` or `⌘D`) when you press your AirPods. Use it to toggle mute in online meetings or to advance slides.

The key can depend on the frontmost app, so you can, for example, send `⌘D` while Google Meet is in front and a different mute shortcut everywhere else.

The user interface is available in English and Japanese and follows the macOS language setting.

## Requirements

- macOS 14.2 or later, on Apple silicon or Intel (tested on macOS 26)
- An admin user account
  - Presses during calls are detected by reading the system log, which macOS only allows for admin users.

## Installation

Install with [Homebrew](https://brew.sh/):

```sh
brew install --cask asmz/tap/airpods-key-mapper
```

Or download `AirPodsKeyMapper-<version>.zip` from [Releases](https://github.com/asmz/airpods-key-mapper/releases), unzip it, and move `AirPodsKeyMapper.app` to /Applications. The app is notarized by Apple.

## Build and run

Building requires Xcode 26 or later (Swift 6, and `actool` for compiling the app icon) and [mise](https://mise.jdx.dev/) (task runner).

```sh
mise run test          # Run unit tests
mise run start         # Build build/AirPodsKeyMapper.app and launch it
mise run install-app   # Copy to /Applications and launch
mise run log           # Follow the app log (OSLog) in the terminal
mise run version       # Print the version (see also version:set / version:bump)
mise tasks             # List all tasks
```

- The binary is built with Swift Package Manager and assembled into an `.app` by `scripts/build-app.sh`.
- The app is ad-hoc signed, so no Apple Developer account is needed.
- To use "Launch at login", run the copy installed in /Applications by `mise run install-app`.

### Debugging in VS Code

With the [Swift extension](https://marketplace.visualstudio.com/items?itemName=swiftlang.swift-vscode), run "Debug AirPodsKeyMapper.app" from the Run and Debug view. It builds the app with the debug configuration, launches it as a normal app, and attaches the debugger, so the app bundle (localizations, saved settings) and its own Accessibility permission are used.

### SwiftUI previews

Open `Package.swift` in Xcode (`xed .`), select the `KeyMapperUI` scheme and "My Mac" as the run destination, and open a view in `Sources/KeyMapperUI/`. Previews do not work with the `AirPodsKeyMapper` scheme, because it is an executable target. The previews use stand-in services, so they do not need permissions or AirPods. They show the English text.

## Permissions

| Permission | Used for | Required |
|---|---|---|
| Accessibility | Sending the assigned key (`CGEvent.post`) | Yes |
| Microphone | Suppressing the "AirPods can't control the microphone" notification that appears when you press AirPods during a call | No |

- Only Accessibility is requested at launch.
- Microphone access can be granted from the Permissions window ("Settings…" → "Check Permissions…"). Without it, keys are still sent; macOS just shows the notification. Microphone input is opened only during calls, and no audio is recorded or sent anywhere.

> The ad-hoc signature of a development build changes on every build, so permissions stop working after a rebuild. Remove AirPods Key Mapper from the list in System Settings (−) and grant access again.

## Usage

While the app is running, every AirPods press is converted to a key. Quit the app to control music with your AirPods again.

Open "Settings…" from the menu bar icon.

1. Click "Record" next to "Default" and press the key to send for a single press. Modifiers are supported; press Esc to cancel. The initial key is `→`.
2. To use double and triple presses, record keys in the rows below "Default". They cannot be used during calls.
3. Under "Per-app keys", click "+" and choose an app to send a different key while that app is frontmost. Click › next to an app to set its keys for double and triple presses. For a press without a recorded key, the app uses the default key.
4. "Open Log…" shows the latest 100 presses and the keys that were sent.

### Example: Google Meet and WorkAdventure

| Assignment | Key | Effect |
|---|---|---|
| Default | `⌥⇧⌘M` | Toggles mute in the WorkAdventure desktop app. It is a global shortcut, so it works whichever app is frontmost |
| Google Meet (PWA) | `⌘D` | Toggles mute in Google Meet |

- Install Google Meet as a PWA with Chrome's "Install page as app". The PWA is registered as an app separate from Chrome.
- Assigning `⌘D` to Chrome itself would bookmark the page in tabs other than Meet.
- Meet's `⌘D` only works while the Meet window is frontmost.

## How it works

### Normal use

- AirPods presses do not go through CGEventTap (NX_SYSDEFINED events). MediaRemote delivers them directly to the Now Playing app.
- The app therefore becomes the Now Playing app and receives the commands through `MPRemoteCommandCenter`, then sends the assigned key. AirPods send a single press as play/pause, a double press as next track, and a triple press as previous track.
- To become Now Playing, the app plays silence for 0.5 seconds at launch. After that it outputs no audio, but keeps reporting the "playing" state. While macOS reports "paused", AirPods send every press as play, so double and triple presses only arrive in the "playing" state.
- The play/pause, next and previous keys on the keyboard, and the Now Playing buttons in Control Center are converted in the same way.

### During calls

While another app is using the microphone, an AirPods press is treated as a microphone mute gesture and does not reach the Now Playing app. macOS forwards the gesture to the recording app, and the result depends on that app.

| Recording app | What macOS does | What this app does |
|---|---|---|
| Apps that adopt the input-mute API, such as Zoom | The app toggles its own mute | Sends nothing |
| Apps that do not, such as Google Meet (Chrome) and WorkAdventure | The toggle fails and a reject chime plays | Sends the assigned key |

- Presses are detected with `log stream`: bluetoothd's "Received Software Mute" message marks a press, and audioaccessoryd's "toggleInputMute returned with error:" message shows the outcome.
- If no outcome is logged within 0.3 seconds, the key is sent anyway.
- With microphone access, the app opens microphone input during calls and registers an input mute handler, which suppresses the notification.

## Limitations

- Starting playback in another player (such as Music or Spotify) takes over Now Playing, and AirPods presses go to that player until you choose "Take Back AirPods Control" from the menu. macOS offers no public way to tell which app is Now Playing, so the app cannot detect this. Presses during calls are not affected.
- Double and triple presses cannot be used during calls. While another app is recording, macOS does not send them to the Now Playing app.
  - During calls, AirPods send a double press as "end call" (HFP `AT+CHUP`).
- Press and hold is not available. macOS uses it for noise control and Siri.
- The reject chime that plays when you press AirPods during a Google Meet or WorkAdventure call cannot be suppressed.
- In-call detection depends on the wording of system log messages. A macOS update that changes them may stop in-call presses from being converted.
- The app cannot be sandboxed, so it cannot be distributed through the Mac App Store.

## Project structure

The code is split into layers, and dependencies point inward (the diagram shows the main ones). `KeyMapperCore` and `KeyMapperApp` do not use AppKit, SwiftUI or the macOS services directly, so they are covered by unit tests.

```mermaid
flowchart TD
    Root["<b>AirPodsKeyMapper</b><br/>Composition root"]
    UI["<b>KeyMapperUI</b><br/>SwiftUI views and previews"]
    System["<b>KeyMapperSystem</b><br/>macOS services"]
    App["<b>KeyMapperApp</b><br/>AppModel and service protocols"]
    Core["<b>KeyMapperCore</b><br/>Domain logic"]

    Root --> UI
    Root --> System
    UI --> App
    System --> App
    App --> Core
```

| Module | Contents |
|---|---|
| `KeyMapperCore` | Platform-independent logic: `Settings` (default and per-app keys), `PressDecider` (duplicate filtering and key selection), `MuteLogLine` / `InCallPressMatcher` (reading in-call log lines and matching presses with their outcome), `KeyComboFormatter` (key names) |
| `KeyMapperApp` | `AppModel` (app state and the flow from a press to a sent key), `EventLogger`, and the protocols for the macOS services it uses (`Services.swift`) |
| `KeyMapperSystem` | The real services: `NowPlayingController` (Now Playing and remote commands), `MuteGestureMonitor` / `BluetoothMuteLogWatcher` (in-call presses via microphone use and `log stream`), `KeySender` (`CGEvent.post`), permissions, settings storage, launch at login |
| `KeyMapperUI` | Menu, Settings, Log and Permissions windows, menu bar icon. `PreviewSupport.swift` provides stand-in services for SwiftUI previews |
| `AirPodsKeyMapper` | The app entry point. Builds `AppModel` from the real services (`AppDependencies.live()`) |

| Path | Contents |
|---|---|
| `Tests/KeyMapperCoreTests/` | Tests for the domain logic, including parsing real log lines |
| `Tests/KeyMapperAppTests/` | Tests for `AppModel` with fake services (press flow, permissions, settings, errors) |
| `Resources/AppIcon.icon/` | App icon in Icon Composer format. The glyph layer is generated by `scripts/make-icon.swift` (`mise run icon`) |
| `Resources/*.lproj/` | Localized strings (English is the source language; Japanese in `ja.lproj`) |

## Acknowledgements

- [vinimlo/meetpods](https://github.com/vinimlo/meetpods), for the approach of detecting in-call presses from the system log.

## License

MIT — see [LICENSE](LICENSE).
