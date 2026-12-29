<img src="Resources/AppIcon.svg" width="112" alt="Tiny Dictate">

# Tiny Dictate

A tiny macOS menu-bar dictation app powered by [tinyasr](https://github.com/dkaraush/tinyasr). Hold **Option (⌥)**,
speak, release — the audio is transcribed on-device and the text is pasted where your cursor is. No account, no
cloud, no audio leaves your Mac.

## Install (download)

Works on **Apple silicon Macs (M1 or later) running macOS 15 or later**.

1. Go to the [Releases](../../releases/latest) page and download the latest **`TinyDictate-<version>.dmg`**.
2. Open the downloaded DMG (double-click it).
3. Drag **TinyDictate** onto the **Applications** folder in the window.
4. Open **Applications** and launch **TinyDictate**. It lives in the menu bar (a small waveform mark); it has no
   Dock icon.

### First launch: allow the app

The build is signed with an Apple Development certificate and is not notarized yet, so macOS shows
**"TinyDictate" Not Opened — Apple could not verify "TinyDictate" is free of malware** the first time. Here is how
to allow it:

1. In that dialog click **Done** (do not click *Move to Bin*).
2. Open **System Settings › Privacy & Security**, scroll down to the Security section, find the TinyDictate message
   and click **Open Anyway**, then confirm **Open** with your password/Touch ID.
   (On macOS 27.3+, this may appear in **System Settings › Privacy & Security** as a notification/message from
   macOS about TinyDictate.)
3. Or, from Terminal, remove the download quarantine flag and open the app:

   ```sh
   xattr -dr com.apple.quarantine /Applications/TinyDictate.app
   open /Applications/TinyDictate.app
   ```

You only need to do this once per installation.

### Permissions

Tiny Dictate needs two permissions, granted once:

1. **Shortcut + paste permission** (lets it notice the Option key and paste with ⌘V). Where this lives depends on
   your macOS version:
   - **macOS 27.3 and later:** `System & App Protection Override`. Tiny Dictate opens the right settings pane and
     explains the steps when you first launch it. Click **Allow System & App Protection Override** on the macOS
     consent screen (or add Tiny Dictate in `System Settings › Privacy & Security › System & App Protection
     Override` with the `+` button), then choose **Restart Tiny Dictate** from the app's alert or menu. macOS shows
     a broad warning screen on 27.3. Tiny Dictate uses this grant for the shortcut and paste.
     Automatic correction learning separately requires Accessibility read access.
   - **macOS 27.0–27.2:** `System Settings › Privacy & Security › Device Control and Data Access` — switch Tiny
     Dictate on.
   - **macOS 15–26:** `System Settings › Privacy & Security › Accessibility` — switch Tiny Dictate on. The app
     detects the change automatically.
2. **Microphone:** the system asks on your first dictation; click **Allow**.

The menu-bar menu shows **Permission: Granted** when everything is in place, or a clickable
**Allow Tiny Dictate in …** item that opens the correct settings pane.

### Use it

- **Hold Option (⌥)** on its own, speak, release. The text is pasted at the cursor.
  - Pressing another key or modifier while holding Option cancels the dictation.
  - A short sound marks the start and end of recording. A small dotted waveform appears beside the camera notch
    or, on displays without a notch, in a capsule below the menu bar. It turns into three dots while transcribing.
- To dictate again right away, just hold Option and speak: the next text joins the previous one with a space, with
  sentence-aware capitalisation.
- Menu-bar menu:
  - **Start Dictation / Stop Dictation** — the same thing with mouse clicks.
  - **Language** — pick any language the installed model supports.
  - **Copy Last Transcript** — copies your last dictation again.
  - **Permission status** and **Restart Tiny Dictate**.
  - **Quit Tiny Dictate**.

### Personal vocabulary

TinyASR handles all dictation. **Learn from Corrections** is on by default. Edit a mistaken
word where you dictated it. Tiny Dictate learns from repeated edits without any dictionary setup.
You can switch learning off in the menu bar. Your choice persists across updates.

- **Learn from Corrections** needs Accessibility read access. In supported text fields, it verifies an English
  insertion and checks that range after you pause editing, for up to 20 seconds. Keep the caret in that
  passage. Change spacing or capitalization (e.g. “tiny dictate” to “TinyDictate”), or fix a
  similar word or short phrase with at least four letters and two other words unchanged in the passage.
  Changing apps, starting another dictation, or using a Command shortcut cancels observation. Secure fields and unsupported ranges are skipped.
  Three qualifying edits across separate dictations activate a term. Edits can reflect changes of mind.
- **Personal Vocabulary** lists up to 32 pending and active terms. Click any entry to forget it.
  Only the replacement and count are stored in local app preferences. Disabling learning stops both observation
  and use of these hints without deleting them. Terms bias future decoding and do not replace text automatically
  or retrain model weights. TinyASR may filter out common words.

If you type, click, or switch apps while recognition is pending, use **Copy Last Transcript** to retrieve
the result. The app skips the automatic paste in this case.

### Troubleshooting

- **Options react but nothing is pasted:** check the menu item **Permission: Granted**. If it says not granted,
  open the settings pane from the menu, enable Tiny Dictate, and choose **Restart Tiny Dictate** (macOS 27.3+ only
  reads the grant at launch). When no permission is available, the transcript is still copied to your clipboard so
  you can press ⌘V manually.
- **Check the log:** `~/Library/Logs/TinyDictate.log` records diagnostics and the recognition route.
  New entries omit transcripts, pasted text and window titles. Older log entries may still contain them.
- **Rebuilds / updates:** install the new version by dragging it over the old app in Applications. If macOS asks
  for the permission again after an update, enable it once more.

### Uninstall

Quit Tiny Dictate from its menu, then drag **TinyDictate** from Applications to the Trash. Optionally remove its
entry in System Settings › Privacy & Security.

## Features

- Menu-bar app (no Dock icon) with a waveform logo; `●` while recording, `…` while transcribing.
- Recording feedback: start / stop / cancel / error sounds and a voice-reactive waveform that turns into three
  pulsing dots while transcribing and fades out when done.
- Local recognition with tinyasr (`tinyasr_file_*` full-context pass, beam 16, `TINYDICTATE_BEAM` overrides) on the
  performance cores, with the focused window's title and up to 500 characters before the caret passed as context
  biasing (macOS Accessibility read) so names in the current document are spelled right. Audio is resampled to
  16 kHz with the mastering-quality sample-rate converter; the Microphone menu picks an input and defaults to the
  built-in microphone when the system default is a Bluetooth headset.
- Continuation join across back-to-back dictations: a space is added when needed, the next sentence is capitalised
  after `.?!`, and common clause words stay lowercase when the sentence continues; typing, clicking or switching
  apps ends the continuation.
- 16 kHz mono capture with `AVAudioEngine` + `AVAudioConverter`; pastes through the clipboard + ⌘V and restores the
  previous clipboard afterwards.
- Default model: `en-ru-uk` (English, Russian, Ukrainian, ~32 MiB). Other tinyasr packs can be built in.

## Build from source (developers)

Agents building or modifying this repo: start with [AGENTS.md](AGENTS.md) for prerequisites, build/verify
commands, architecture notes and gotchas.

Requirements:

- macOS 15+ on Apple silicon with Xcode Command Line Tools and the macOS 26 or newer SDK (`xcrun swiftc`).
- Rust (stable) to build tinyasr.
- A checkout of [tinyasr](https://github.com/dkaraush/tinyasr) as a sibling directory (`../tinyasr`) and its native
  library built:

  ```sh
  git clone https://github.com/dkaraush/tinyasr ../tinyasr
  cd ../tinyasr && cargo build --release --features c-api
  ```

Build and run:

```sh
./build.sh                              # -> build/TinyDictate.app
# optional: MODEL=en-es-it-pt ./build.sh
cp -R build/TinyDictate.app /Applications/
open /Applications/TinyDictate.app
```

`build.sh` compiles `Sources/*.swift`, links `libtinyasr.a`, copies the icon and sound cues, decompresses the chosen
model plus Silero VAD and `tinypar` into `build/TinyDictate.app/Contents/Resources/models/`, and signs the bundle.
Set `TINYASR=/path/to/tinyasr` if the checkout is elsewhere. It signs with the first available Apple Development
identity (`SIGN_IDENTITY` overrides it); using the same identity keeps macOS permission grants across rebuilds.
Without any identity it falls back to ad-hoc signing, and you may need to re-grant permissions after each build.

Create a distributable DMG:

```sh
./package.sh    # -> dist/TinyDictate-<version>.dmg
```

Build a release: bump `CFBundleShortVersionString` in `Resources/Info.plist`, run `./package.sh`, then
`gh release create vX.Y.Z dist/TinyDictate-X.Y.Z.dmg`.

### Accuracy benchmark

A headless benchmark measures word error rate (WER), character error rate (CER), sentence error rate and latency
against a fixed synthetic corpus (10 sentences with two installed `say` voices — US English and Indian English — each
decoded clean, at 8 % volume, with 12 dB white noise, and with the last 100 ms of speech cut off; 80 decodes total):

```sh
build/TinyDictate.app/Contents/MacOS/TinyDictate --bench
# options: --beam N (default 16)  --score S (context bias score)  --voices N  --verbose
```

It prints per-category and overall WER/CER/latency and up to 12 mismatches. The corpus is generated on the fly with
macOS `say` (needs no permissions or network) and deleted afterwards.

To benchmark your own recordings, pass a JSON manifest whose paths are relative to the manifest:

```json
[
  { "audio": "clip.wav", "reference": "The exact words that were spoken.", "category": "real",
    "contextTitle": "optional window title", "contextText": "optional document text" }
]
```

```sh
build/TinyDictate.app/Contents/MacOS/TinyDictate --bench path/to/manifest.json --verbose
```

`ffmpeg -i input.m4a -ar 16000 -ac 1 clip.wav` converts recordings to 16 kHz mono WAV.

### Measure vocabulary effects

```sh
app=build/TinyDictate.app/Contents/MacOS/TinyDictate
"$app" --bench path/to/manifest.json --compare --term TinyDictate --term SwiftUI --term Xcode --term "Caliper Dynamics"
Tests/run.sh
```

Repeat `--term` to simulate learned vocabulary. Add `--compare` to run the same clips first without
hints and then with them. The benchmark never reads or updates personal vocabulary. For a fair test,
choose terms on separate data.

Timing covers recognition from ready PCM through final text. It excludes corpus generation, model loading,
microphone capture, Accessibility and pasting. Throughput is audio seconds per processing second.
The harness prints mismatches and verbose mode prints transcripts. Treat the output as sensitive.

### Self-test (no UI, no permissions)

```sh
say -o /tmp/t.aiff "Hello, this is a test of tiny A S R dictation."
ffmpeg -y -i /tmp/t.aiff -ar 16000 -ac 1 -f f32le /tmp/t.f32le
build/TinyDictate.app/Contents/MacOS/TinyDictate --selftest /tmp/t.f32le --lang en --beam 8
```

Prints the recognised text on stdout and languages/sample count/timing on stderr.

## Layout

```
Sources/main.swift        menu bar app, menu toggle item, state machine, --selftest
Sources/Hotkey.swift      CGEventTap flagsChanged monitor (Option hold/release, input activity)
Sources/Recorder.swift    AVAudioEngine capture, 16 kHz mono conversion, mic level
Sources/Transcriber.swift tinyasr C API wrapper (load, context biasing, transcribe, languages)
Sources/TextComparison.swift word normalization and edit distance
Sources/Vocabulary.swift  correction observation and local vocabulary
Sources/Continuation.swift back-to-back dictation join (spacing + sentence caps)
Sources/CaretSpacing.swift AX read of the character before the caret and focused window title
Sources/Hud.swift         notch and capsule recording indicators (dotted waveform)
Sources/Sounds.swift      start/stop/cancel/error cues (AVAudioPlayer)
Sources/Paster.swift      clipboard + synthetic ⌘V, clipboard restore
Sources/Permissions.swift macOS 27.3 post-event / Accessibility permission flow
Sources/Log.swift         ~/Library/Logs/TinyDictate.log diagnostics
Sources/bridging.h        include tinyasr.h
Resources/Info.plist      LSUIElement, microphone usage string, icon
Resources/sounds/         generated start/stop/cancel/error WAV cues
build.sh                  swiftc build + model extraction + signing
package.sh                builds the drag-to-Applications DMG
```

## Licence

Tiny Dictate is free software under the **GNU General Public License, version 3 or later** (see `LICENSE`). It links
[tinyasr](https://github.com/dkaraush/tinyasr) statically, which is also GPL-3.0-or-later with an additional
permission for app-store distribution (`LICENSES/tinyasr-LICENSE-EXCEPTION.md`); the bundled models and the Silero
VAD notice are listed in `THIRD_PARTY_NOTICES.md`.

The corresponding source for this app is this repository, and the tinyasr source is at
https://github.com/dkaraush/tinyasr. You may use, modify, share and redistribute Tiny Dictate (including
commercially and on app stores), provided you keep the licence and notices, make the source available under the
same licence, and add no further restrictions.
