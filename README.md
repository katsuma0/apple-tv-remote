# Siri Remote Mouse

Turn the Apple TV Siri Remote you already own into a mouse for your Mac.

The full menu bar app comes next. Right now this repo holds step one: a
discovery logger that shows exactly what the remote sends to macOS, so the
app gets built on real data and not on guesses.

## Pair the remote with your Mac

1. Hold the remote within a few inches of the Mac.
2. Hold **Back** and **Volume Up** together for about five seconds, until the
   Apple TV status light blinks or the remote shows up as a new device.
3. Open **System Settings > Bluetooth** and click **Connect** next to the remote.

## Run the discovery logger

```bash
cd Discovery && swift run RemoteDiscovery
```

The first run asks for **Input Monitoring**. macOS gives that permission to
your terminal app, so approve it in **System Settings > Privacy & Security >
Input Monitoring**, quit the terminal, reopen it and run again.

Follow the on-screen list of presses, hit Ctrl+C, and you'll have a
`discovery-log.txt` in the `Discovery` folder. If your remote is listed as
`skipped`, run it again with `--all`:

```bash
cd Discovery && swift run RemoteDiscovery --all
```

## Give the remote back to your Apple TV

Remove it in **System Settings > Bluetooth** (click the info button, then
**Forget This Device**). Then hold it close to the Apple TV and hold **Back**
and **Volume Up** for about five seconds. It pairs again on its own.
