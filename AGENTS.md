# Working on Sesle

A native macOS menu-bar dictation app in Swift, linking [tinyasr](https://github.com/dkaraush/tinyasr).
A modified Tiny Dictate, so it is GPL-3.0-or-later: keep `LICENSE`, `LICENSES/` and `THIRD_PARTY_NOTICES.md`.

- Build with `./build.sh`, then run `Tests/run.sh` and a `--selftest` (see `README.md`).
- `Sources/ModelPacks.swift` finds the bundled models. File names are the language codes; one pack is loaded at a time.
- `Sources/VoiceCommands.swift` holds the Turkish commands. Words with an everyday meaning need a pause on both sides.
- `Sources/Vocabulary.swift` learns corrections per language (`Vocabulary.learns`).
- `Sources/Continuation.swift` joins back-to-back dictations. Use the Turkish locale for casing (i/İ, ı/I).
- `Sources/main.swift` is the menu, state machine and paste pipeline. `Sources/Permissions.swift` covers the
  permission names of each macOS version.
- Ad-hoc signing makes macOS ask for permissions again after every rebuild.
- Do not commit `build/` or `dist/`.
