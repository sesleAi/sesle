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

This build is signed with an Apple Development certificate and has not been notarized.
If macOS says **“TinyDictate” Not Opened**, proceed only if you trust the download.

1. Click **Done** in the warning.
2. Double-click **Privacy & Security** in the disk image. If the shortcut is missing or
   doesn't open, go to **System Settings → Privacy & Security**.
3. Scroll to **Security**, find **TinyDictate**, and choose **Open Anyway**.
   Confirm with your password or Touch ID if prompted. If the option has expired,
   try opening TinyDictate from Applications again.

### Set up Tiny Dictate

The first launch opens a four-step guide, including on an upgrade from 0.1.0.
Existing preferences and vocabulary carry over. Allow microphone and shortcut access,
choose learning and login options, then try dictation in the practice field. Practice transcripts go directly to that field,
bypassing the clipboard and vocabulary learning. Closing setup clears the practice text. Agent hooks
are optional. Select **Choose agent hooks…** to review the installed agents before saving.
Skip or close the guide at any time. To revisit the guide, double-click TinyDictate in Applications while it’s running.

### Updates

Install the latest DMG manually once. Versions 0.2.0 and later include Sparkle. Turn on **Automatically check for updates on GitHub** during
setup to let Sparkle periodically check for new versions. Checks are off by default.
You can also choose **Settings → Check for Updates…**. Choose **Install and Relaunch**
when an update is available. Sparkle verifies the download using Tiny Dictate's embedded
public key. GitHub receives update requests, never dictation audio or vocabulary.

### Permissions

Tiny Dictate needs two permissions, granted once:

1. **Shortcut + paste permission** (lets it notice the Option key and paste with ⌘V). Where this lives depends on
   your macOS version:
   - **macOS 27.3 and later:** `System & App Protection Override`. Tiny Dictate opens the right settings pane and
     explains the steps when you first launch it. Click **Allow System & App Protection Override** on the macOS
     consent screen (or add Tiny Dictate in `System Settings › Privacy & Security › System & App Protection
     Override` with the `+` button), then allow microphone access. Once both grants are confirmed,
     Tiny Dictate restarts and continues to **Make it yours** after verifying the Option shortcut.
     If confirmation times out, click **Open Settings** again to retry. macOS shows
     a broad warning screen on 27.3. Tiny Dictate uses this grant for the shortcut and paste.
     Standard text-field learning separately requires Accessibility read access.
   - **macOS 27.0–27.2:** `System Settings › Privacy & Security › Device Control and Data Access` — switch Tiny
     Dictate on.
   - **macOS 15–26:** `System Settings › Privacy & Security › Accessibility` — switch Tiny Dictate on. The app
     detects the change automatically.
2. **Microphone:** the system asks on your first dictation; click **Allow**.

The menu shows **Allow Tiny Dictate…** only when shortcut access is missing.

### Use it

- **Hold Option (⌥)** on its own, speak, release. The text is pasted at the cursor.
  - Pressing another key or modifier while holding Option cancels the dictation.
  - A short sound marks the start and end of recording. A small dotted waveform appears beside the camera notch
    or, on displays without a notch, in a capsule below the menu bar. It turns into three dots while transcribing.
- To dictate again right away, just hold Option and speak: the next text joins the previous one with a space, with
  sentence-aware capitalisation.
- Menu-bar menu:
  - **Start Dictation / Stop Dictation** — the same thing with mouse clicks.
  - **Models** — choose TinyASR (default) or Apple Speech for the current language.
    Apple Speech requires macOS 26 or later and an Apple-supported language. Tiny Dictate
    asks before downloading a missing Apple speech asset. Both models process speech locally.
    If Apple Speech fails or returns no words, TinyASR retries the same recording on this Mac.
  - **Copy Last Transcript** — copies your last dictation again.
  - **Personal Vocabulary** — add a term, review corrections or forget a term.
  - **Settings** — choose the language, microphone, learning controls and agent integrations.
  - **Quit Tiny Dictate**.

### Personal vocabulary

TinyASR handles all dictation. **Learn from Corrections** is on by default. Edit a mistaken
word where you dictated it. Tiny Dictate learns from repeated edits without any dictionary setup.
You can switch learning off in the menu bar. Your choice persists across updates.

- **Learn from Corrections** uses Accessibility read access for supported text fields. Replace
  words or short phrases (up to three words per replacement) within an English dictation.
  Unchanged words separate independent corrections. Changing “repeat at least input” to
  “repeatedly input this” stores “repeatedly” and ignores the added “this”.
  Adjacent changes without a shared word are still treated as one phrase.
  Deletions, appended text, broad rewrites, changes to numbers or negations, and some sensitive
  patterns are skipped. The filters cannot reliably detect every secret or change of mind.
- The first qualifying edit creates a pending entry. After three corrections in separate
  dictations, a term becomes eligible for recognition hints. Each distinct term gets at most one vote per paste, even across editing pauses.
  Turning off learning pauses both observation and learned hints.
- **Personal Vocabulary → Add Term…** accepts up to 40 characters. Manual terms are eligible
  immediately in all languages and take priority even with learning off. Use the submenu on
  any term to edit or delete it. Saving an edit makes that term manual. Deletion requires confirmation.
- Tiny Dictate stores up to 2,000 entries locally. At capacity it drops the lowest-ranked learned
  entry and protects manual terms. Lists over 50 entries are grouped into alphabetical pages.
- Up to 32 hints go to TinyASR per dictation. Ranking favors frequent, recent corrections,
  consistent replacements, distinctive spellings and words in the current window title or nearby text.
  Recency weight halves every 90 days. Tiny Dictate stores the replacement, counts, last edit time
  and manual status. It compares the previous source spelling using a temporary in-memory fingerprint.
  It does not save the original passage or application as vocabulary data.
- Hints influence recognition. They do not automatically replace words or retrain the model.
  TinyASR can filter out common words.

If you type, click, or switch apps while recognition is pending, use **Copy Last Transcript** to retrieve
the result. The app skips the automatic paste in this case.

Correction tracking starts with 20 seconds for up to 10 words and adds one second for each
additional pair of words, up to two minutes. A 50-word dictation gets 40 seconds. Starting
a new dictation or switching apps ends tracking early. The same timing applies in terminals and agents.

### Terminal and coding agent corrections

**Settings → Learn Terminal Edits** is enabled by default while **Learn from Corrections**
is on. It works at the terminal level, regardless of which agent is running. Rex, Terminal, iTerm2,
Ghostty, kitty, Alacritty, WezTerm, Warp and Hyper are recognized by bundle ID. For other terminals,
focus the app and choose **Use Terminal Mode in …**. This setting applies to the whole app.
For standalone agents, leave terminal mode off to use standard Accessibility text fields.

1. Dictate an English sentence. Use the left/right arrows, Backspace, forward Delete or Control-W
   to replace mistaken words. A qualifying keyboard edit is counted after a 1.5-second pause or
   on Return. For mouse edits, submit the prompt with Return in an agent with a working hook.
2. Hover over **Personal Vocabulary** for the latest status or open it to see saved terms. Three accepted edits in separate dictations make a term eligible for hints.
3. If the terminal or editor handles a key differently, reconstruction can be wrong. Mouse moves of
   the caret, unrecognized keys, multiline pastes and cursor movement outside the insertion disable
   reconstruction. A Command shortcut, another dictation or changing apps cancels observation.

Tiny Dictate models only the latest paste in memory. Replacement characters are interpreted only after
a deletion inside that span, with a limit of 40 characters. It does not capture terminal screens or
scrollback. Disable terminal learning if you do not want this behavior. Avoid dictating secrets.

### Optional agent integrations

The menu and setup picker show only installed agents. Leftover settings do not count as an installation. Choose the integrations
you want and click **Save**. To make changes, open **Settings → Set Up Agent Hooks** and select an
agent, or choose **Detect Installed Agents…** to rescan. A checkmark means the configuration is present.
The agent may still require trust or a restart. Install Tiny Dictate in Applications before setup.

| Agent | Local integration | After setup |
|---|---|---|
| Codex CLI | UserPromptSubmit in ~/.codex/hooks.json | Restart and review the hook in /hooks |
| Pi | ~/.pi/agent/extensions/tiny-dictate.ts | Run /reload or restart |
| Claude Code | UserPromptSubmit in ~/.claude/settings.json | Restart and review hooks |
| Gemini CLI | BeforeAgent in ~/.gemini/settings.json | Restart and review hooks |
| Antigravity app | Local plugin installed with agy | Restart and check plugin access. Requires portable Agent Plugins 1.1 support |

CLI hooks check for a private local socket after Return on a tracked dictation. Tiny Dictate waits
up to 0.8 seconds for a reconstructed edit or up to 2 seconds if only the hook can verify it.
Pi only considers interactive input. In the standalone Antigravity app the plugin can verify a button
submission during the editing window. Submitted text up to 2,048 UTF-8 bytes can be compared
locally with the recent dictation. The helper never changes a prompt or saves its text. A qualifying
correction contributes one vote to the same vocabulary across apps. Terminal reconstruction remains
available without integrations. Hooks must run on the same Mac as Tiny Dictate.

To remove an integration, select the agent, uncheck it and save before uninstalling Tiny Dictate.
Setup backs up existing JSON settings beside the original and preserves unrelated hooks. Modified
extensions and plugins must be removed manually. JSON files with comments are unsupported.

### Troubleshooting

- **Option works but nothing is pasted.** If **Allow Tiny Dictate…** appears, choose it and enable Tiny Dictate. On macOS 27.3+,
  the app restarts automatically after approval. When no permission is available, the transcript is still copied to your clipboard so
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

The first build downloads the pinned Sparkle SDK and verifies its SHA-256 checksum.
Packaging uses Python 3 and installs dmgbuild into an isolated environment in `build/`.
With the app built, run `Tests/Setup/run.sh` on a logged-in Mac with ffmpeg installed to verify
the practice field using locally synthesized speech. Run `Tests/Update/run.sh` on a logged-in Mac to exercise download,
signature verification, replacement, relaunch and preference retention with disposable
apps and an ephemeral signing key on localhost.

### Publish an update

1. Bump both `CFBundleShortVersionString` and the integer `CFBundleVersion` in
   `Resources/Info.plist`. Sparkle compares the integer build number.
2. Run `./package.sh`, then `scripts/appcast.sh` on the signing Mac. The latter uses
   the Sparkle private key in the login Keychain under account `com.caliperdynamics.TinyDictate`.
   Keep a secure backup of this key. Never commit it or replace it on a routine release.
3. Verify the final assets together with `xcrun swift scripts/VerifyUpdate.swift dist/appcast.xml`.
   Regenerate the feed if the DMG changes.
4. Publish the corresponding source and both assets in the same stable GitHub release
   using the matching version, e.g. `gh release create vX.Y.Z dist/TinyDictate-X.Y.Z.dmg dist/appcast.xml --latest`.
   The installed app uses the latest release's `appcast.xml` asset. A missing asset breaks checks.

Sparkle signatures authenticate updates independently of Apple notarization.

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
