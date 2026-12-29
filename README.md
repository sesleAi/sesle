<img src="Resources/AppIcon.svg" width="112" alt="Sesle">

# Sesle

**Dictation Solutions.** Turkish-first dictation for the Mac. Hold **Option (⌥)**, speak, let go: the text
appears where your cursor is. Speech is recognized on your Mac. No account, no cloud.

Needs an Apple silicon Mac with macOS 15 or later.

## Use it

- **Hold Option**, speak, release. Pressing any other key cancels.
- **Language:** Turkish by default. Azerbaijani, English, Spanish, Italian and Portuguese are in *Settings → Language*.
- **Personal Vocabulary:** add names and terms. Sesle also learns a word after you correct it in three
  separate dictations, in Turkish and in English.

### Turkish voice commands

Punctuation is automatic. These are for when you want control. Switch them off in *Settings*.

| Say | Get |
|---|---|
| virgül, noktalı virgül, iki nokta üst üste | `,` `;` `:` |
| yeni satır, yeni paragraf | a line break, a blank line |
| nokta, üç nokta, soru işareti, ünlem işareti | `.` `…` `?` `!`, only with a short pause before and after |
| geri al, bunu sil | takes back the last dictation (not in terminals) |

The pause keeps ordinary sentences whole: "Bu önemli bir nokta" and "Kafamda bir soru işareti var" stay as said.

## Build

```sh
brew install rust
./build.sh        # -> build/Sesle.app
Tests/run.sh      # vocabulary, commands and joining
```

The first build downloads pinned copies of tinyasr, its two model packs and Sparkle into `build/`.

```sh
say -v Yelda -o /tmp/t.aiff "Merhaba, bugün toplantı saat üçte."
ffmpeg -y -i /tmp/t.aiff -ar 16000 -ac 1 -f f32le /tmp/t.f32le
build/Sesle.app/Contents/MacOS/Sesle --selftest /tmp/t.f32le --lang tr
```

Updates are off until the app has its own release feed (`SUFeedURL` and `SUPublicEDKey` in `Info.plist`).

## License

GPL-3.0-or-later. Sesle is a modified version of [Tiny Dictate](https://github.com/caliperdynamics/TinyDictate)
by Caliper Dynamics and uses [tinyasr](https://github.com/dkaraush/tinyasr). It is not affiliated with either.
See `THIRD_PARTY_NOTICES.md`.

## Website

`site/` is a static page where people can try Turkish dictation in the browser (tinyasr in WebAssembly).
`sh site/fetch-engine.sh` downloads the engine and the model. On Vercel, set the root directory to `site`.
The page's commands are in `site/commands.js`; keep them in step with `Sources/VoiceCommands.swift`.
