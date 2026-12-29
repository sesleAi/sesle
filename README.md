<img src="Resources/AppIcon.svg" width="112" alt="Sesle">

# Sesle

**Dictation Solutions.** Turkish-first dictation for the Mac. Press **⌃⌥D**, speak, press it again, and paste with
**⌘V**. Speech is recognized on your Mac. No account, no cloud.

The microphone is the only permission. Sesle runs in the macOS sandbox without network or file access
([entitlements](Resources/Sesle.entitlements)), and it cannot see what you type.

Needs an Apple silicon Mac with macOS 15 or later.

## Use it

- **⌃⌥D** starts and ends a dictation. Or hold it while you speak and let go. The text is copied: paste with ⌘V.
- **Language:** Turkish by default. Azerbaijani, English, Spanish, Italian and Portuguese are in *Settings → Language*.
- **Personal Vocabulary:** add names and terms.

### Turkish voice commands

Punctuation is automatic. These are for when you want control. Switch them off in *Settings*.

| Say | Get |
|---|---|
| virgül, noktalı virgül, iki nokta üst üste | `,` `;` `:` |
| yeni satır, yeni paragraf | a line break, a blank line |
| nokta, üç nokta, soru işareti, ünlem işareti | `.` `…` `?` `!`, only with a short pause before and after |

The pause keeps ordinary sentences whole: "Bu önemli bir nokta" and "Kafamda bir soru işareti var" stay as said.

## Build

```sh
brew install rust
./build.sh        # -> build/Sesle.app
Tests/run.sh      # vocabulary, commands and joining
```

The first build downloads a pinned copy of tinyasr and its two model packs into `build/`.

```sh
say -v Yelda -o /tmp/t.aiff "Merhaba, bugün toplantı saat üçte."
ffmpeg -y -i /tmp/t.aiff -ar 16000 -ac 1 -f f32le /tmp/t.f32le
build/Sesle.app/Contents/MacOS/Sesle --selftest - --lang tr < /tmp/t.f32le
```

### Full edition

`FULL=1 ./build.sh` builds an app that listens for a held Option key, pastes by itself, learns words from your
corrections and understands "geri al". macOS then asks for a permission that lets an app see every key you press,
and the app is not sandboxed. Choose it only if you want that trade.

## License

GPL-3.0-or-later. Sesle is a modified version of [Tiny Dictate](https://github.com/caliperdynamics/TinyDictate)
by Caliper Dynamics and uses [tinyasr](https://github.com/dkaraush/tinyasr). It is not affiliated with either.
See `THIRD_PARTY_NOTICES.md`.

## Website

`site/` is a static page where people can try Turkish dictation in the browser (tinyasr in WebAssembly).
`sh site/fetch-engine.sh` downloads the engine and the model. On Vercel, set the root directory to `site`.
The page's commands are in `site/commands.js`; keep them in step with `Sources/VoiceCommands.swift`.
