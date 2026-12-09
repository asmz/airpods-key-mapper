# AirPods Key Mapper

English | [日本語](README.ja.md)

A macOS menu bar app that sends a keyboard shortcut of your choice (for example `→` or `⌘D`) when you press your AirPods. Use it to toggle mute in online meetings or to advance slides.

- Assign keys to single, double and triple presses.
- Use different keys depending on the frontmost app, for example `⌘D` while Google Meet is in front and another mute shortcut everywhere else.
- Single presses also work during calls, where macOS would otherwise treat them as a microphone mute gesture.
- The interface is available in English and Japanese and follows the macOS language setting.

## Requirements

- macOS 14.2 or later, on Apple silicon or Intel
- An admin user account
  - Presses during calls are detected by reading the system log, which macOS only allows for admin users.

## Installation

Install with [Homebrew](https://brew.sh/):

```sh
brew install --cask asmz/tap/airpods-key-mapper
```

Or download the zip from [Releases](https://github.com/asmz/airpods-key-mapper/releases), unzip it, and move `AirPodsKeyMapper.app` to /Applications. The app is notarized by Apple.

## Permissions

| Permission | Used for | Required |
|---|---|---|
| Accessibility | Sending the assigned keys | Yes |
| Microphone | Suppressing the "AirPods can't control the microphone" notification during calls | No |

The app asks for Accessibility at launch. Microphone access can be granted later from "Settings…" → "Check Permissions…". The microphone input is opened only during calls, and no audio is recorded or sent.

## Usage

While the app is running, AirPods presses are converted to keys. Quit the app to control music with your AirPods again.

Open "Settings…" from the menu bar icon.

1. Click "Record" next to "Default" and press the key to send for a single press. The rows below "Default" are for double and triple presses, which work after you turn on "Use double and triple presses".
2. Under "Per-app keys", click "+" and choose an app to send different keys while that app is frontmost. Click › next to an app to set its double and triple presses. Presses without a key use the default.
3. "Open Log…" shows recent presses and the keys that were sent.

### Example: Google Meet and WorkAdventure

| Assignment | Key | Effect |
|---|---|---|
| Default | `⌥⇧⌘M` | Toggles mute in the WorkAdventure desktop app, whichever app is frontmost (a global shortcut) |
| Google Meet (PWA) | `⌘D` | Toggles mute in Google Meet |

Install Google Meet as an app with Chrome's "Install page as app", so that it can have its own key. Assigning `⌘D` to Chrome itself would bookmark pages in other tabs.

## How it works

### Normal use

AirPods presses are not keyboard events, so key remappers do not see them. macOS sends them as media commands (play/pause, next track, previous track) to the app that is currently "Now Playing".

The app therefore makes itself the Now Playing app and converts these commands into the assigned keys. To become Now Playing, it plays a moment of silence when it starts. The Now Playing app also receives commands from the media keys on the keyboard, from Control Center, and from macOS itself, which pauses playback when an AirPod is taken out of an ear. The app ignores these and converts only AirPods presses.

AirPods send double and triple presses as next and previous track only while audio is streaming to them. Otherwise every press arrives as play. With "Use double and triple presses" turned on, the app keeps playing silence to the AirPods while they are the output device and the display is on.

### During calls

While another app is using the microphone, macOS treats a single press as a microphone mute gesture and sends it to that app instead. Apps such as Zoom handle the gesture themselves; others, such as Google Meet in a browser and WorkAdventure, reject it.

The app watches the system log for the gesture and its result, and sends the assigned key only when the recording app did not handle it.

## Limitations

- If another player (such as Music or Spotify) starts playing, it takes over Now Playing and receives the presses until you choose "Take Back AirPods Control" from the menu. macOS does not tell apps when this happens.
- Double and triple presses do not work during calls.
- With double and triple presses turned on, the AirPods use more battery, because silence keeps streaming to them while the display is on.
- Press and hold is not available. AirPods use it for noise control or Siri, so it does not reach the app.
- The chime that plays when the recording app rejects the mute gesture (for example in Google Meet or WorkAdventure) cannot be suppressed.
- In-call detection relies on system log messages, which a macOS update may change.
- The app cannot be sandboxed, so it is not available on the Mac App Store.

## Development

### Build and run

Building requires Xcode 26 or later and [mise](https://mise.jdx.dev/).

```sh
mise run test          # Run unit tests
mise run start         # Build the app and launch it
mise run install-app   # Build, copy to /Applications and launch
mise run log           # Follow the app log
mise tasks             # List all tasks
```

Development builds are ad-hoc signed, so no Apple Developer account is needed. The signature changes on every build, so permissions must be granted again after rebuilding: remove AirPods Key Mapper from the list in System Settings and add it again. To try "Launch at login", use the copy installed by `mise run install-app`.

### Debugging and previews

- VS Code
  - With the [Swift extension](https://marketplace.visualstudio.com/items?itemName=swiftlang.swift-vscode), run "Debug AirPodsKeyMapper.app" from the Run and Debug view. It launches the built app and attaches the debugger.
- SwiftUI previews
  - Open the package in Xcode (`xed .`), select the `KeyMapperUI` scheme and "My Mac", and open a view in `Sources/KeyMapperUI/`. The previews use stand-in services, so they need no permissions or AirPods.

### Project structure

The code is split into layers, and dependencies point inward. The two inner layers do not use the macOS services directly, so they are covered by unit tests.

```mermaid
flowchart TD
    Root["<b>AirPodsKeyMapper</b><br/>Entry point"]
    UI["<b>KeyMapperUI</b><br/>SwiftUI views"]
    System["<b>KeyMapperSystem</b><br/>macOS services"]
    App["<b>KeyMapperApp</b><br/>App state and service interfaces"]
    Core["<b>KeyMapperCore</b><br/>Domain logic"]

    Root --> UI
    Root --> System
    UI --> App
    System --> App
    App --> Core
```

| Module | Role |
|---|---|
| `KeyMapperCore` | Settings, choosing the key for a press, and reading in-call log messages |
| `KeyMapperApp` | App state, the flow from a press to a sent key, and interfaces for the macOS services |
| `KeyMapperSystem` | Implementations of those interfaces (Now Playing, in-call detection, sending keys, permissions, settings storage, launch at login) |
| `KeyMapperUI` | Menu, windows and menu bar icon, with SwiftUI previews |
| `AirPodsKeyMapper` | Entry point that wires the real services into the app |

## Acknowledgements

- [vinimlo/meetpods](https://github.com/vinimlo/meetpods), for the approach of detecting in-call presses from the system log.

## License

MIT — see [LICENSE](LICENSE).
