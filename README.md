# Buds Hub

A native macOS menu bar client for Samsung Galaxy Buds. No phone app, no Electron,
no account. It talks to the earbuds over their Samsung RFCOMM control service and
puts the useful controls one click away.

Built with SwiftUI + IOBluetooth, with a protocol layer reverse-engineered from
live Galaxy Buds3 Pro traffic and cross-checked against the GalaxyBudsClient
project.

![Buds Hub popover](docs/popover.png)

## Install

Download `BudsHub-<version>.dmg` from the
[GitHub Releases page](https://github.com/wpfyorg/GalaxyHub/releases). Open the
disk image and drag **Buds Hub** to **Applications**.

The app is ad-hoc signed, not notarized, so macOS blocks the first launch. Clear
it either way:

- Try to open the app once. macOS refuses, then open **System Settings ›
  Privacy & Security**, click **Open Anyway** for Buds Hub and confirm.
- Or run `xattr -dr com.apple.quarantine "/Applications/Buds Hub.app"`.

The build is a universal binary (Apple silicon and Intel) and needs macOS 14 or
later. Each release also publishes a `.sha256` file. To verify the download, run
this in the folder that holds both files (replace `0.2.0` with the version you
downloaded):

```sh
shasum -a 256 -c BudsHub-0.2.0.dmg.sha256
```

## Features

- **Noise control** — Off, ANC and Ambient, with Low/High ANC level on models that
  report it. Adaptive is gated to models that actually accept it.
- **Battery** — left, right and case, charging state, low-battery colouring, and a
  battery ring in the menu bar icon.
- **Equalizer** — Off + the five Samsung presets (Bass boost, Soft, Dynamic, Clear,
  Treble boost) and a 9-band custom EQ on Buds3-generation and newer.
- **Custom ambient sound** per ear plus tone, plus sidetone, extra-high ambient,
  detect conversations with timeout, ANC with one earbud, adaptive volume, siren
  detect, auto pause, speak seamlessly, spatial audio, head tracking and call
  path control where reported.
- **Gestures** — touchpad lock, single/double/triple/hold toggles, call gestures,
  volume swipe, double-tap-side volume, per-side touch-and-hold actions and a
  touch-and-hold noise control cycle editor.
- **Find my earbuds** and **fit test** with left/right results.
- **Device info** — model, firmware and SKU (both ears where they differ), build,
  revision, earbud serials, case serial and version where supported, and
  multipoint state.
- **Global shortcuts** with a HUD, no Accessibility permission required.
- **Audio focus** — "Use this Mac" takes multipoint audio from the phone, and an
  optional auto-claim watches Mac Now Playing. macOS uses AAC/SBC; Samsung SSC
  24-bit is phone-only. See [docs/AUDIO.md](docs/AUDIO.md).
- **Auto reconnect** when the buds come back to the Mac, and optional
  remember-settings that restores noise control, equalizer, sound options and
  gestures on connect.
- **Multi-device** — detects the model from the vendor SPP UUID product ID, then
  from the firmware SKU, then the name; manual override is available in Settings.
- **Read-only fields** — lighting (Blade lights), voice wake-up and rename are
  parsed and shown but never written; they are hardware-unverified.
- **Developer tools** — live packet log with direction, message names, hex and
  decoded summaries, plus a raw command sender.

## Supported devices

The app ships profiles for every Galaxy Buds generation:

| Model | Build | Noise control | Custom EQ | Case battery |
|---|---|---|---|---|
| Galaxy Buds | R170 | Ambient | — | — |
| Galaxy Buds+ | R175 | Ambient | — | ✓ |
| Galaxy Buds Live | R180 | ANC | — | ✓ |
| Galaxy Buds Pro | R190 | ANC + level | — | ✓ |
| Galaxy Buds2 | R177 | ANC + level | — | ✓ |
| Galaxy Buds2 Pro | R510 | ANC + level | — | ✓ |
| Galaxy Buds FE | R400N | ANC + level | — | ✓ |
| Galaxy Buds Core | R410 | ANC + level | — | ✓ |
| Galaxy Buds3 | R530 | ANC + level | ✓ | ✓ |
| Galaxy Buds3 Pro | R630 | ANC + level | ✓ | ✓ |
| Galaxy Buds3 FE | R420 | ANC + level | ✓ | ✓ |
| Galaxy Buds4 | R540 | ANC + level + adaptive | ✓ | ✓ |
| Galaxy Buds4 Pro | R640 | ANC + level + adaptive | ✓ | ✓ |

Controls are gated per model; unsupported features never appear. The Buds3 Pro is
the hardware-verified target (firmware `R630XXU0AZG2`): connection, handshake,
battery, noise mode, equalizer, ambient volume, gesture flags, find-my-earbuds and
the packet log were exercised on a live unit. Other profiles are ported from the
GalaxyBudsClient specification and packet fixtures; please open an issue with a
packet log if a control is missing or wrong on your model.

## Requirements

- macOS 14 Sonoma or later (Apple silicon or Intel)
- Galaxy Buds paired with the Mac in **System Settings › Bluetooth**
- Bluetooth permission for Buds Hub

## Build

```sh
./build.sh
open build/BudsHub.app
```

The script builds with SwiftPM, generates the icon, writes `Info.plist` and
ad-hoc signs the bundle. macOS asks for Bluetooth permission once per re-signed
build; approve it in the system dialog.

`build.sh` reads three environment variables:

- `VERSION` — bundle short version. Defaults to the latest git tag with the
  leading `v` stripped, else `0.1.0`.
- `BUILD_NUMBER` — bundle build number. Defaults to `1`.
- `UNIVERSAL=1` — build arm64 and x86_64 and join them with `lipo`.

Package the built app into a drag-to-install disk image:

```sh
./scripts/make-dmg.sh
```

This writes `build/BudsHub-<version>.dmg` and a matching
`build/BudsHub-<version>.dmg.sha256`.

Development requires a **Swift 6 toolchain** (the test target uses Swift Testing);
the package itself stays in Swift 5 language mode.

With full Xcode, use the default SDK:

```sh
swift build                 # build library + app
swift test                  # protocol and model tests
swift run BudsHub --demo    # run with a simulated Buds3 Pro
swift run BudsProbe AA:BB:CC:DD:EE:FF  # hardware smoke test, prints live state
```

**Command Line Tools only:** the current CLT 27 SDK exposes SwiftUI property
wrappers as macros but does not ship the `SwiftUIMacros` host plugin, so a plain
`swift build` fails. Install the macOS 26.5 SDK (or use Xcode), then point
`SDKROOT` at it for development:

```sh
export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk
swift build && swift test
```

`build.sh` performs the same check automatically and only pins the path when
that SDK exists; otherwise it uses the default SDK. This is a CLT-only
workaround — skip `SDKROOT` with full Xcode.

Liquid Glass appearance is keyed off the SDK version recorded in the executable
(`LC_BUILD_VERSION`). A plain `swift build`/`swift run` links without that
version, so macOS treats the result as a macOS 14 app and keeps the legacy
appearance. `build.sh` records the selected SDK and is the right path for
visual checks; the bundled `.app` is the rendered result.

## Tests

137 tests run with:

```sh
swift test
```

The suite covers the protocol and model layer: `StatusParserTests` (all 13
models), `CommandsTests`, `ControllerTests`, `HexTests`, `ProtocolTests` and
`CoreTests`.

## Releasing

Push a tag `vX.Y.Z`. The release workflow
([`.github/workflows/release.yml`](.github/workflows/release.yml)) runs the
tests, builds the universal app, packages the DMG and publishes a GitHub release
with the DMG and its checksum.

CI ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)) runs `swift build`,
`swift test` and `./build.sh` on macOS 26 runners for pushes to `main` and pull
requests.

## How it works

1. Open the Samsung SPP service `2e73a4ad-332d-41fc-90e2-16bef06523f2`
   (`GEARMANAGER`) on the paired buds.
2. Read the extended status the buds push on connect.
3. Reply with Manager Info and the current time so the firmware accepts the client.
4. Ask for the SKU (`SM-R630…`) to identify the exact model.
5. Send commands using the 16-bit SPP frame (or the legacy 8-bit frame on the
   original Buds) with CRC-16/XMODEM in little-endian order.

More detail, including the verified Buds3 Pro status offsets and command
experiments, is in [docs/REVERSE_ENGINEERING.md](docs/REVERSE_ENGINEERING.md).

## Safety

Buds Hub does not expose firmware flashing, factory reset, pairing-mode writes,
reboot or raw memory/debug commands in the UI. The developer tab can send
arbitrary SPP messages and is intended for protocol work; unknown commands can
change earbud behaviour.

The app is unofficial and not affiliated with Samsung.

## Credits and licence

- Protocol knowledge, message IDs and model specifications:
  [GalaxyBudsClient](https://github.com/timschneeb/GalaxyBudsClient) (GPLv3).
- UI interaction patterns (battery ring, liquid segmented control, glass
  fallbacks, HUD):
  [BudsControl](https://github.com/amarsakore/BudsControl) (MIT).

Buds Hub is distributed under the GNU General Public License v3. See [LICENSE](LICENSE)
and [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
