# Agent instructions: build Tiny Dictate

This repository is a small native macOS menu-bar dictation app written in Swift. It links
[tinyasr](https://github.com/dkaraush/tinyasr) (a Rust static library, GPL-3.0-or-later) for on-device speech
recognition. Follow these steps to build, run, and verify it from a clean checkout.

## Local development workflow

After every app change, build and test Tiny Dictate, install the verified build in
`/Applications/TinyDictate.app`, and relaunch that copy so the user can test it immediately.
Verify that the installed executable matches the build and that the app is running from
`/Applications`. Preserve user preferences. If installation fails, report the blocker.

## Prerequisites

- macOS 15 or later on Apple silicon (arm64).
- Xcode Command Line Tools (provides `xcrun swiftc`, `codesign`, `hdiutil`, `say`, `PlistBuddy`):

  ```sh
  xcode-select --install   # skip if already installed
  ```

- Rust toolchain (`cargo`) — install with `brew install rust` or rustup.
- `ffmpeg` (only needed for the optional audio self-test).
- The tinyasr source checkout and its built static library. Clone it as a sibling directory, or set `TINYASR`
  to any path:

  ```sh
  git clone https://github.com/dkaraush/tinyasr ../tinyasr
  cd ../tinyasr && cargo build --release --features c-api && cd -
  ```

  This produces `../tinyasr/target/release/libtinyasr.a` and headers in `../tinyasr/include/`.
  Only `src/`, `include/`, `Cargo.toml` and the needed `models/*.tzf.gz` files are required.

## Build

```sh
./build.sh                 # builds build/TinyDictate.app using model en-ru-uk
MODEL=en-es-it-pt ./build.sh   # optional: pick another model pack from tinyasr/models/
```

`build.sh`:

1. Compiles `Sources/*.swift` with `xcrun swiftc` and the bridging header `Sources/bridging.h`
   (`-import-objc-header`), linking `libtinyasr.a` and the AppKit/AVFoundation/ApplicationServices/CoreGraphics
   frameworks.
2. Copies `Resources/Info.plist`, `AppIcon.icns`, `Mark.svg`, and the cue WAVs into the bundle.
3. Decompresses the model pack (`models/<MODEL>.tzf.gz` → `Resources/models/model.tzf`), `silero_vad.onnx.gz`, and
   `tinypar.tpar.gz` into the bundle.
4. Signs the app: first Apple Development identity from `security find-identity -v -p codesigning`, overridable
   with `SIGN_IDENTITY`; falls back to ad-hoc signing with a warning.

Use `xcrun swiftc` (the Xcode toolchain), not a separately installed Swift toolchain that may not match the SDK.

## Run and verify

```sh
open build/TinyDictate.app
# or install:
cp -R build/TinyDictate.app /Applications/ && open /Applications/TinyDictate.app
```

The app has no Dock icon; look for the waveform mark in the menu bar. Hold Option (⌥), speak, release — the
transcript is pasted at the cursor.

Headless verification (no permissions, no UI):

```sh
say -o /tmp/t.aiff "Hello, this is a test of tiny A S R dictation."
ffmpeg -y -i /tmp/t.aiff -ar 16000 -ac 1 -f f32le /tmp/t.f32le
build/TinyDictate.app/Contents/MacOS/TinyDictate --selftest /tmp/t.f32le --lang en --beam 8
# expected stdout: Hello, this is a test of tiny ASR dictation.

build/TinyDictate.app/Contents/MacOS/TinyDictate --jointest
# expected first line: " how are you"   (leading space added; revision 1 yields "<nil>")
```

Accuracy benchmark (headless, no permissions; ~25 s for 80 decodes, prints WER/CER/ser%/latency per category):

```sh
build/TinyDictate.app/Contents/MacOS/TinyDictate --bench            # synthetic say corpus
build/TinyDictate.app/Contents/MacOS/TinyDictate --bench manifest.json --verbose  # own recordings
```

Use it to A/B beam (`--beam`), context bias score (`--score`) and inference changes. Baseline at beam 16 (80 cases,
Samantha + Aman voices): clean 15.4% WER, quiet 14.7%, noise 21.2%, truncated 16.7%, overall 17.0% — dominated by
hard proper nouns (TinyDictate, SwiftUI, Xcode, Caliper Dynamics). Source: `Sources/Bench.swift`.

Package a distributable DMG (runs `build.sh`, stages the app with an Applications symlink):

```sh
./package.sh              # -> dist/TinyDictate-<CFBundleShortVersionString>.dmg
```

## Architecture (where to change things)

- `Sources/main.swift` — `AppDelegate`: menu bar item/menu, state machine (idle/recording/transcribing), permission
  flow entry, paste pipeline, language selection, `--selftest` and `--jointest` CLI modes.
- `Sources/Hotkey.swift` — `CGEventTap` on `flagsChanged`/`keyDown`/mouse-down: detects Option held alone
  (start) and released (finish), cancels when another key is pressed while Option is held, bumps the input
  revision for paste continuation (ignores synthetic ⌘V events tagged with `HotkeyMonitor.syntheticMarker`).
- `Sources/Recorder.swift` — `AVAudioEngine` input tap + `AVAudioConverter` to 16 kHz mono Float32 (mastering
  quality); selects the microphone from `Microphones`; exposes a smoothed microphone `level` for the HUD.
- `Sources/Microphones.swift` — CoreAudio input-device enumeration, Microphone submenu selection, automatic
  fallback to the built-in mic when the system default input is Bluetooth.
- `Sources/Transcriber.swift` — tinyasr C API wrapper: `tinyasr_load_file`, `tinyasr_set_para_file`,
  `tinyasr_set_threads`, `tinyasr_file_new/push/finish/next/free`, `tinyasr_file_set_context` for context biasing
  (focused window title + up to 500 characters before the caret), beam width 16 (`TINYDICTATE_BEAM` overrides),
  plus 0.3 s leading and 0.6 s trailing silence padding.
  Recognises one language at a time.
- `Sources/Continuation.swift` — sentence join across back-to-back dictations (space + capitalisation rules) and
  `SmartSpacing` (space after the caret's previous character).
- `Sources/CaretSpacing.swift` — Accessibility helpers (`charBeforeCaret`, `focusedWindowTitle`,
  `textBeforeCaret`), used only if the process is AX-trusted.
- `Sources/Hud.swift` — floating click-through capsule under the menu bar: audio-reactive bars while recording,
  pulsing dots while transcribing.
- `Sources/Sounds.swift` — plays `Resources/sounds/{start,stop,cancel,error}.wav`.
- `Sources/Paster.swift` — clipboard + synthetic ⌘V, clipboard restore, checks posting permission first.
- `Sources/Permissions.swift` — permission handling:
  - macOS 27.3+: System & App Protection Override; `CGPreflightPostEventAccess()` / `CGRequestPostEventAccess()`;
    the preflight re-reads only at launch, so the UI offers a restart.
  - macOS 27.0–27.2: list is "Device Control and Data Access"; earlier: "Accessibility" (`AXIsProcessTrusted`).
  - `Permissions.restart()` relaunches the bundle via `/bin/sh` wait-then-`open`.
- `Sources/Log.swift` — appends timestamped diagnostics to `~/Library/Logs/TinyDictate.log`.
- `Sources/Bench.swift` — `--bench` accuracy benchmark: generates a synthetic corpus with `say` (clean/quiet/noise/
  truncated), can load a JSON manifest of own recordings, computes WER/CER/sentence error rate and latency.
- `Resources/Info.plist` — bundle id `com.kaustab.tinydictate`, executable `TinyDictate`, display name "Tiny Dictate",
  `LSUIElement` (menu bar only), microphone usage description.

## Gotchas

- **Signing and permissions:** ad-hoc signing yields a cdhash-only designated requirement, so macOS resets the
  permission on every rebuild. Sign with a stable identity to keep grants; the app is already signed this way in
  `build.sh` when an identity exists.
- **Models:** to support another language, pick a different `MODEL=` pack from `tinyasr/models/` (or copy an
  uncompressed `.tzf`/`.onnx`/`.tpar` into `build/TinyDictate.app/Contents/Resources/models/` manually) and list
  the model's language codes in the menu via `tinyasr_lang_*`.
- **Model files must be uncompressed** when loaded (`tinyasr_load_file` streams the raw `.tzf`).
- **Licence:** Tiny Dictate and tinyasr are GPL-3.0-or-later (tinyasr also has an app-store exception). Keep the
  `LICENSE`, `LICENSES/` and `THIRD_PARTY_NOTICES.md` files with the source and any binary you distribute, and
  point recipients at the corresponding source (this repo and https://github.com/dkaraush/tinyasr).
- Do not commit `build/` or `dist/` (gitignored). `package.sh` is the release artifact builder; release assets are
  published with `gh release create`.
- Read `README.md` for the user-facing install and permission instructions before changing UI strings.
