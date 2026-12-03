# Moonlander Overlay

A macOS menu-bar app that draws a wide, transparent Moonlander layout above other windows.
A native Swift/AppKit panel renders the keycaps; a bundled Rust helper reads the board's
active layer and physical key presses directly over HID.

**Keymapp and its API are not runtime dependencies.** The overlay imports the flashed layout
straight from Oryx, on demand and automatically after a firmware update. Keymapp is only
needed to flash the board or to run the optional command-line importers below. The overlay
never flashes firmware.

![Moonlander Overlay showing the qwerty layer with F and J held](docs/overlay.png)

*Layer 0 (qwerty) with live held-key highlights on F and J. Rendered offscreen by the
same `KeyboardView` drawing code the app uses, on a dark backdrop for legibility —
the real overlay is transparent and floats above other windows.*

## Quick start

```sh
cd ~/dev/apps/zsa-overlay
./scripts/setup.sh          # first run: checks tools, builds, launches
```

Already set up and just rebuilding? `./scripts/build-app.sh` is enough.

Disconnect the board in Keymapp or quit Keymapp before enabling **Follow Keyboard**.
With the tested HID backend, only one process can own the board's raw-HID interface.
The app has a keyboard icon in the menu bar, not a Dock icon.

- Toggle visibility: **Control–Option–K**.
- Quit: menu → **Quit**.
- Hiding the overlay or selecting a manual layer releases the HID interface.
- To use Keymapp without quitting the overlay: **Release Keyboard (Manual Reference)**,
  then connect the board in Keymapp. After syncing, disconnect/quit Keymapp and select
  **Follow Keyboard** again.

## Requirements

- macOS 14 or later.
- Swift 6.2+ / Xcode command-line tools.
- Rust and Cargo.
- A connected Moonlander with compatible Oryx firmware: the helper currently supports
  **Oryx HID protocol version 5**, verified on `GMrOw/nlzgA0`.
- Python 3 only for the optional command-line importers; Keymapp only for the cache-based
  fallback importer. Neither is needed for the in-app Oryx import.
- Docker with its engine running, only for the optional custom firmware build below.

The direct raw-HID interface did not require Input Monitoring or Accessibility permission
on the tested Mac. Global-hotkey registration also does not require Accessibility permission.
There is no gRPC client, Unix socket, or `protoc` build requirement anymore.

## Supported hardware

- **Moonlander Mark I** only: 72 keys, USB IDs `3297:1969`, Oryx raw-HID interface
  (usage page `0xff60`, usage `0x61`), **protocol version 5**.
- One board at a time; multiple connected Moonlanders are refused rather than guessed.
- Not supported (yet): Voyager, Ergodox EZ, Planck EZ, or any non-ZSA board. The
  board-specific pieces (`MoonlanderMatrix`, the 72-key validation, the HID interface
  IDs) are deliberately isolated so a second board can be added side by side.

The repo is named `zsa-overlay` for where this is going; the app stays
**Moonlander Overlay** because that is what it supports today. It earns the broader
name when a second board lands.

## Controls

| Action | Control |
|---|---|
| Show/hide | Control–Option–K or the menu item |
| Hide while the panel receives key events | Escape |
| Follow live layer and highlight held keys | **Follow Keyboard** |
| Release HID ownership without quitting | **Release Keyboard (Manual Reference)** |
| Display one reference layer without reading the board | **Layer** submenu; selection is remembered |
| Show the active layer name above the keys (e.g. `[1] qwerty`) | **Show Layer Name**; remembered |
| Pass clicks to applications underneath | **Pinned (click-through)** |
| Tint borders with Oryx LED colours (fill on press) vs system accent | **Use LED Colors**; remembered |
| Adjust how opaque the overlay is (10–100%) | **Opacity** slider; remembered |
| Resize | Drag an edge/corner; bottom-right notch shows the affordance, or use **Larger/Smaller** |
| Move the overlay | Drag the layer-name pill, or any point away from the edges |
| Reconnect the HID helper | **Retry Keyboard Connection** |
| Import the board's current layout from Oryx (no rebuild) | **Import Layout from Oryx**; also runs automatically after a firmware update |
| Use a specific keymap JSON file | **Choose Layout File…**; remembered |
| Return to the layout bundled with the app | **Use Bundled Layout** |
| Re-read legends and board identity | **Reload Layout** |
| Locate the loaded legend file | **Reveal Layout File** |

The layer-name pill uses clear Liquid Glass on macOS 26 or later and frosted HUD glass on
earlier releases; both are click-through and disappear with **Show Layer Name**. The pill
is also a drag handle: dragging it moves the panel, and it takes precedence over the top
resize edge it sits on. Resizing still works either side of the pill.

The grip disappears in click-through mode. Minimum panel size is 420×150. Keycaps fit the
window without changing their aspect ratio; secondary legends disappear at small sizes.
With **Use LED Colors**, each mapped key's border takes its Oryx LED colour for the
active layer and a press fills the key with it; untinted keys and the system-accent
mode keep the historical treatment. Disabled bindings are faint outlines.
Transparent/inherited bindings show `↧` because the
board reports the highest active layer, not the full active-layer stack.

## Layout IDs are not layout data

The board's USB serial has the form **`<layout ID>/<revision ID>`**, such as `GMrOw/nlzgA0`.
It identifies the flashed layout but contains **no key assignments, tap/hold labels, macros,
or layer definitions**.

```sh
"build/Moonlander Overlay.app/Contents/MacOS/MoonlanderOverlay" --print-identity
```

The overlay compares both the layout ID and the revision with the loaded `keymap.json`. On a
mismatch it asks Oryx for exactly that layout and revision, so a firmware update does not
require a rebuild. If the import cannot run (offline, or the layout is private), the pill and
menu show the full identity on both sides, e.g.
`board GMrOw/nlzgA0 · overlay GMrOw/rba3al`. Use **Import Layout from Oryx** to retry.

The overlay reads USB identity on launch, show, Reload Layout, and a newly established live
connection. A missing/unreadable identity is not reported as a match. It imports only the
revision the board reports; it does not poll Oryx for newer revisions.

## Updating layouts

1. Edit in Oryx and flash the intended firmware with Keymapp or `zapp`.
2. The overlay notices the new `<layout>/<revision>` identity and imports that revision
   from Oryx automatically. The pill briefly shows `importing layout from Oryx…`; the
   imported layout is saved for future launches. Nothing is rebuilt.
3. Quit Keymapp and select **Follow Keyboard** if you released the HID connection to flash.

The imported file lives at:

```text
~/Library/Application Support/MoonlanderOverlay/keymap.json
```

If the bundled layout already matches the board, no network request is made. If the automatic
import could not run, use **Import Layout from Oryx**. The layout must be public in Oryx
(layout settings > privacy).

### Choosing a layout file at runtime

**Choose Layout File…** points the overlay at any keymap JSON and remembers the choice.
**Use Bundled Layout** removes the choice and the app-managed import, returning to the
layout in the signed bundle. Resolution order is:

1. `MOONLANDER_KEYMAP` environment variable (development/scripts)
2. **Choose Layout File…** selection
3. the Oryx-imported file in Application Support
4. the layout bundled with the app

An explicit environment or menu choice is never overwritten by automatic import. Do not edit
files inside a signed `.app`; import at runtime or rebuild from source.

### Bundling a layout with the app (maintainers)

The command-line importers still regenerate `Sources/MoonlanderOverlayKit/Resources/keymap.json`
for a new default. `scripts/import-keymapp.py` is the fidelity reference; the in-app importer
uses the same GraphQL revision data and normalization.

```sh
"build/Moonlander Overlay.app/Contents/MacOS/MoonlanderOverlay" --print-identity
# Example output: GMrOw/nlzgA0

python3 scripts/import-keymapp.py --revision nlzgA0 \
  --output Sources/MoonlanderOverlayKit/Resources/keymap.json
./scripts/build-app.sh
```

The Keymapp importer opens the cache read-only and requires `--revision`; it never guesses
"latest". It looks in the direct-download build's cache first, then the sandboxed one:

```text
~/Library/Application Support/.keymapp/keymapp.sqlite3
~/Library/Containers/io.zsa.keymapp/Data/Library/Application Support/.keymapp/keymapp.sqlite3
```

If both exist and the default is stale, use `--cache "/full/path/to/keymapp.sqlite3"`.

Without Keymapp, `scripts/import-oryx.py --layout-id GMrOw --revision nlzgA0` fetches the
exported `keymap.c` directly (`--revision latest` follows the newest export). It is lower
fidelity: custom Oryx labels, shifted hints (`1 !`), tap-dance step names and per-key colours
on uncoloured layers do not survive, and colours may differ by a least-significant bit.

### Flashing with zapp

```sh
zapp --help
zapp flash --help
```

`zapp flash` accepts a firmware file or an Oryx URL and flashes the board. `zapp update`
uses the board's USB IDs to find a newer Oryx firmware revision and can flash it automatically.
Neither command populates Keymapp's local cache; only the optional `import-keymapp.py` reads
that cache. The app imports the new revision from Oryx after flashing. Release the overlay's
HID connection before flashing. The overlay sends no flash, bootloader, RGB, or
layer-selection commands.

## Custom QMK firmware

`Firmware/keymap/` contains the unchanged Oryx source for
[`GMrOw/6aGW6l`](https://configure.zsa.io/moonlander/layouts/GMrOw/6aGW6l/0):
all eight layers, tap dances, dual-function keys, audio and LED maps.
`Firmware/Dockerfile` pins ZSA's firmware25 QMK fork at
`93b2b9ec3368f86c5eb5a2e3f934049f8daef885`, including its pinned ZSA modules.
The container uses GCC 12.2.1, matching Oryx's build.

```sh
./scripts/build-firmware.sh        # rev A, USB ID 3297:1969 (this owner's board)
# Output: build/firmware/zsa_moonlander_reva_custom.bin
```

The baseline rev A build was compared byte-for-byte with Oryx's firmware for
that exact revision and matched. The script only builds; it never accesses
the keyboard or flashes it. The QMK checkout and compiler stay in Docker.

Revision B owners must explicitly use `./scripts/build-firmware.sh revb`
(USB ID `3297:1972`). Never flash an image for the other hardware revision.
The overlay's live reader currently supports rev A only.

To flash the rev A build deliberately, release the keyboard in the overlay,
quit Keymapp, then run this on macOS:

```sh
zapp flash build/firmware/zsa_moonlander_reva_custom.bin
```

To return to the original Oryx firmware:

```sh
zapp flash https://configure.zsa.io/moonlander/layouts/GMrOw/6aGW6l
```

Edit `Firmware/keymap/keymap.c`, `config.h` or `rules.mk` to add custom QMK
behaviour, then rebuild and flash. Keep the `zsa/oryx` module enabled for the
existing overlay protocol. This baseline retains the original USB serial,
so the overlay still imports the original Oryx legends. If custom code changes
key assignments or legends, supply a matching JSON with **Choose Layout File…**;
the Oryx importer cannot see local C changes.

### Live editing is separate from custom C

[VIA](https://www.caniusevia.com/docs/configuring_qmk/) can store supported
keymaps and macros on the board without reflashing after compatible firmware
has been installed. [Vial](https://get.vial.today/manual/tap-dance.html), a QMK
fork, also exposes configurable tap dances and other runtime features.
Neither can replace arbitrary compiled C logic without a firmware update.

Live remapping is **not enabled** in this baseline. VIA and ZSA's Oryx module
both define `raw_hid_receive` and use overlapping command IDs, so simply adding
`VIA_ENABLE = yes` is not compatible. Supporting both requires firmware/host
integration, and the overlay must read the actual dynamic keymap rather than
trust the original Oryx revision.

## Architecture

```text
Sources/MoonlanderOverlay/App.swift        menu bar, hotkey wiring, single-instance hand-off
Sources/MoonlanderOverlayKit/
  Keymap.swift                            imported layout model and validation
  OryxImporter.swift                      in-app Oryx GraphQL import and normalization
  LayoutLocation.swift                    runtime keymap resolution and Application Support storage
  KeyboardIdentity.swift                  read-only USB layout/revision identity
  KeyboardStateClient.swift               helper lifecycle and ordered JSON snapshot stream
  MoonlanderMatrix.swift                  physical matrix position → Oryx key ID
  KeyboardView.swift                      keycaps, held-key highlights, resize grip
  OverlayResize.swift                     pure anchored resize maths
  OverlayPanel.swift                      nonactivating transparent floating panel
  OverlayController.swift                 live/manual state, geometry, identity check, Oryx import
  GlobalHotKey.swift                      Carbon global shortcut
Sidecar/                                  direct hidapi reader, protocol decoder, snapshots
scripts/import-oryx.py                    legacy direct Oryx fetch (GraphQL + source zip)
scripts/import-keymapp.py                 explicit-revision, read-only Keymapp-cache legend import
scripts/build-app.sh                       release build, bundle assembly, local ad-hoc signing
scripts/setup.sh                           first-run build, identity check, launch
Firmware/keymap/                           owner's unchanged Oryx firmware source
Firmware/Dockerfile                        pinned ZSA QMK checkout and ARM toolchain
scripts/build-firmware.sh                  container-only custom QMK firmware build
```

Physical keys are identified by matrix row/column, independent of their output keycodes.
A held key remains highlighted across layer changes until its release. Disabled and inherited
positions can also highlight. Highlights clear when the connection is lost, becomes stale,
or the overlay releases the device. Manual reference mode deliberately does not own HID
and does not show live presses.

The helper selects the Moonlander's raw interface only: VID `0x3297`, PID `0x1969`, usage page
`0xff60`, usage `0x61`. It checks protocol version 5, establishes the Oryx session, and receives
the initial layer immediately. Changes are emitted immediately; periodic full snapshots
provide a heartbeat. A held key at initial attachment cannot be reconstructed until the
board emits its event—the protocol supplies no current-held-key snapshot.

### Helper diagnostics

Release the overlay's keyboard connection first, or the diagnostics will see it as busy:

```sh
./Sidecar/target/release/moonlander-keyboard-state --help
./Sidecar/target/release/moonlander-keyboard-state --once
./Sidecar/target/release/moonlander-keyboard-state --watch --interval-ms 200
```

Each stdout line is a full state snapshot:

```json
{"state":"connected","layer":0,"pressed":[{"row":2,"column":1}],"message":"","keyboard":"Moonlander Mark I"}
```

States are `connected`, `busy`, `disconnected`, and `unavailable`. Non-connected states carry
no live layer and an empty pressed list. `--once` exits 0 for connected, 1 for non-connected;
bad usage exits 2. Diagnostics are on stderr. No key-history file is written by the app/helper.
A terminal `--watch` session exposes live physical-key positions; avoid saving it unnecessarily.

The app uses the helper bundled in `Contents/Helpers/moonlander-keyboard-state`.
`MOONLANDER_SIDECAR=/absolute/path/to/helper` is available for development. Hiding the overlay,
entering manual mode, or quitting stops the helper and releases the interface.

### Protocol evidence

Verified firmware prefixes:

| Report prefix | Meaning |
|---|---|
| `fe 05 fe` | Oryx protocol version 5 |
| `04 fe` | Session established |
| `05 <layer> fe` | Highest active layer |
| `06 <column> <row> fe` | Physical key down |
| `07 <column> <row> fe` | Physical key up |

Definitions are published in ZSA's
[protocol header](https://github.com/zsa/qmk_modules/blob/13890cd7856175de20798689d15ba6a46bf0c5c7/oryx/oryx.h)
and [firmware implementation](https://github.com/zsa/qmk_modules/blob/13890cd7856175de20798689d15ba6a46bf0c5c7/oryx/oryx.c).
Trailing bytes after the `0xfe` terminator are undefined and ignored, not decoded as timestamps.
Future firmware/protocol changes may require updating the reader.

## Troubleshooting

| Symptom | What to do |
|---|---|
| Keyboard busy/in use | Disconnect/quit Keymapp, close another HID probe/helper, then retry. Do not start two helpers together |
| No Moonlander connected | Check the USB cable and that the board is not in its bootloader |
| Unsupported protocol | Update the reader for that protocol; it deliberately refuses to guess |
| No keyboard state / not live | Retry the keyboard connection; inspect helper `--once` output after releasing the app's connection |
| Keymapp cannot connect | Hide the overlay or use **Release Keyboard (Manual Reference)** first |
| Presses do not highlight | Enable **Follow Keyboard** and establish HID; manual reference mode releases the connection |
| Board/overlay revision mismatch | Use **Import Layout from Oryx**; automatic import may have failed because the Mac is offline or the layout is private |
| Oryx import fails | Check the network, then confirm the layout is public in Oryx and the board reports `<layout>/<revision>` via `--print-identity` |
| Importer says revision absent | Check its available-ID list and `--cache`; the other build's cache may be stale |
| Hotkey fails | Another app may have registered it; use the menu. Failure is reported on stderr |

## Verification

```sh
swift test
cargo test --manifest-path Sidecar/Cargo.toml
./scripts/build-app.sh
codesign --verify --deep --strict "build/Moonlander Overlay.app"
```

Tests cover layout validation and inheritance, Oryx GraphQL decoding and key normalization,
physical matrix boundaries, HID protocol decoding and held-state transitions, JSON stream
boundaries, USB identity parsing, and resize anchoring.
Runtime smoke separately exercised the real board handshake, Keymapp/reader exclusivity,
stale-state recovery after pausing the helper, manual-mode release, rapid hide/show,
stopped-child cleanup, broken-pipe exit, and shutdown without orphaned readers.
Native held/released keycap surfaces were also rendered and inspected.

## Pre-cutover checkpoint

Git commit **`c96521a`** records the working Keymapp-API version before this cutover, including
its dependencies, layout data and build script. Build artifacts are excluded from Git and
recreated by the script. The current version reads keyboard state over direct HID only; it
uses Oryx solely to fetch layout data.

## License

MIT — see [LICENSE](LICENSE). You may use, fork, and sell builds of this software;
the license notice must ship with substantial copies.

`Firmware/` is separate: firmware built from it contains QMK and ZSA code under
GPL-2.0-or-later, which the MIT license above does not cover. See
[Firmware/COPYING](Firmware/COPYING).
