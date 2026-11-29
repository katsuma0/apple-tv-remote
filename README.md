# Remote Pointer

Turn the Apple TV Siri Remote you already own into a mouse for your Mac.

Swipe the clickpad to move the cursor. Press it to click, hold it to drag.
Circle a finger around the outer ring to scroll. Every button is yours to
remap, and one press of TV flips the remote between mouse mode and media
mode.

It lives in the menu bar, has no Dock icon, and pulls in zero third-party
code.

## What you need

- A Mac on macOS 14 or later (built and tried on Apple Silicon).
- Xcode 15 or later.
- A Siri Remote with the round clickpad (2nd or 3rd generation). The older
  black glass remote hasn't been tried.

## Pair the remote with your Mac

1. Unplug the Apple TV or carry the remote out of its range. Otherwise the
   Apple TV grabs the remote right back.
2. Hold the remote within a few inches of the Mac.
3. Hold **Back** and **Volume Up** together for about five seconds.
4. Open **System Settings > Bluetooth** and click **Connect** next to the new
   device. It shows up under a serial-number name, not "Siri Remote".

## Build and run

Open `RemotePointer.xcodeproj`, pick the **RemotePointer** scheme, and press
Run. Or from Terminal:

```bash
xcodebuild -project RemotePointer.xcodeproj -scheme RemotePointer -configuration Release -derivedDataPath build build
```

```bash
open build/Build/Products/Release/RemotePointer.app
```

Want it around for good? Drag `RemotePointer.app` into `/Applications` and
turn on **Launch at Login** from the menu bar icon.

## Grant the two permissions

The app asks for both on first launch. Without them it can see nothing and
do nothing, and the menu bar icon turns into a warning triangle until you
fix it.

- **Accessibility** lets it move the cursor, click, and press keys.
- **Input Monitoring** lets it read the remote's buttons.

Both are in **System Settings > Privacy & Security**. Flip the switch next to
Remote Pointer in each list. The app notices within a couple of seconds, no
restart needed.

## Default controls

| Remote | Mouse mode | Media mode |
| --- | --- | --- |
| Swipe the clickpad | Move the cursor | Nothing |
| Press the clickpad | Left click, hold to drag | Play / Pause |
| Circle the outer ring | Scroll | Nothing |
| Back | Right click | Escape |
| TV / Home | Switch to media mode | Switch to mouse mode |
| Play / Pause | Play / Pause | Play / Pause |
| Volume and Mute | System volume | System volume |
| Siri | Spotlight | Spotlight |

Don't like a row? Change it. **Settings > Buttons** lists every button for
each mode with a menu of actions, including "Do nothing" and any keyboard
shortcut you care to record. Press a button on the remote and its row lights
up, so you never have to guess which is which.

**Settings > Pointer** has speed, acceleration, smoothing, and scroll
controls. If up and down feel backwards, flip them there.

## Signing notes for local use

The project is set to **Sign to Run Locally** with no team, the sandbox off,
and the hardened runtime off. That's all you need to run it on your own Mac.

One catch: a locally signed app gets a new signature on every build, and
macOS ties Accessibility and Input Monitoring to the signature. After a
rebuild you may have to remove Remote Pointer from both lists and add it
again. To stop that, select the RemotePointer target in Xcode, open
**Signing & Capabilities**, and choose your own team (a free Apple ID works).
Permissions then survive rebuilds.

The app is not sandboxed on purpose. A sandboxed app can't post mouse events
to other apps or read another device's buttons.

## Run the tests

```bash
xcodebuild test -project RemotePointer.xcodeproj -scheme RemotePointer -destination 'platform=macOS'
```

The tests cover the logic that has no business touching hardware: turning
finger positions into cursor movement, smoothing, acceleration, ring-scroll
angle math, click counting, screen edges, and button mapping. The same tests
also run with `swift test`, on a Mac or on Linux.

## How it works

- **Buttons** come from IOHIDManager. The remote's buttons sit on a consumer
  control interface. The app tries to take that interface over so macOS stops
  reacting to volume and play/pause on its own. If macOS refuses, the app
  shares the buttons and leaves those four alone to avoid doing things twice.
- **Touch** comes from MultitouchSupport, the private framework behind the
  built-in trackpad. macOS claims the remote's touch sensor for itself, so
  plain HID never sees a single touch report, and GameController doesn't see
  this remote at all. Private API means Apple can break it in any update, and
  it rules out the App Store. For a tool you build for yourself, that's a
  fair trade.
- **Output** is plain CGEvent: mouse moves, clicks, drags, pixel scrolling,
  key presses, and media keys.

Source layout:

| Folder | What's in it |
| --- | --- |
| `RemotePointer/Core` | Pure logic. No system calls, fully unit tested. |
| `RemotePointer/App` | HID reader, touch reader, event poster, settings, menu bar UI. |
| `RemotePointerTests` | Unit tests for everything in Core. |
| `Discovery` | The logger used to work out what the remote sends. Handy if a future macOS changes things. |

Both readers sit behind one small protocol, `RemoteInputSource`, so a new
source can be dropped in without touching gesture or event code.

## Troubleshooting

- **"Remote not connected."** The remote sleeps after a short while. Press
  any button to wake it. If that does nothing, check that it says Connected
  in Bluetooth settings.
- **Buttons work but the cursor won't move.** Accessibility is missing, or
  you're in media mode. Press TV to switch.
- **Volume jumps two steps per press.** macOS is still handling the buttons
  too. Open **Settings > General** and check what it says under "Take over
  the buttons from macOS".
- **Clicks stopped working after a rebuild.** See the signing notes above.

## Give the remote back to your Apple TV

Open **System Settings > Bluetooth**, click the info button next to the
remote, and choose **Forget This Device**. Hold the remote close to the Apple
TV and hold **Back** and **Volume Up** for about five seconds. It pairs again
on its own.
