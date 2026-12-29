# Notices

Sesle is licensed under the GNU General Public License, version 3 or later (see `LICENSE`).

## Tiny Dictate

Sesle is a modified version of [Tiny Dictate 0.2.3](https://github.com/caliperdynamics/TinyDictate)
by Caliper Dynamics (commit c811dd7), licensed under the GNU GPL v3.0 or later. Modified from
29 December 2026: Turkish as the main language, several model packs, Turkish voice commands, Turkish
correction learning, a new name, icon and colors, and updates switched off. Sesle is not made,
endorsed or supported by Caliper Dynamics.

## tinyasr

Sesle links [tinyasr](https://github.com/dkaraush/tinyasr) statically and bundles its models
(`tr-az`, `en-es-it-pt`, `tinypar`).

- License: Apache License 2.0 (`LICENSES/tinyasr-LICENSE.txt`), as published at commit c2e03f2.
- The models were trained mainly on [YODAS v3](https://huggingface.co/datasets/espnet/yodas3)
  (ESPnet, CC BY 3.0).

## Silero VAD

[Silero VAD](https://github.com/snakers4/silero-vad) detects speech. License: MIT
(`LICENSES/silero-vad-LICENSE.txt`). Copyright (c) 2020-present Silero Team.

## Sparkle

[Sparkle 2.11.1](https://github.com/sparkle-project/Sparkle/releases/tag/2.11.1) is embedded for
updates. Its license and notices are in `Contents/Resources/Licenses/Sparkle.txt`.

## Apple frameworks

Sesle uses AppKit, AVFoundation, ApplicationServices and CoreGraphics.
