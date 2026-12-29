#!/bin/sh
# Download the pinned speech engine and Turkish model next to the page. Vercel runs this as the build step.
set -eu
cd "$(dirname "$0")"
from=https://raw.githubusercontent.com/dkaraush/tinyasr/c2e03f26442ab2e4b9e14c3919a85eede2f86d84
mkdir -p engine
for f in web/tinyasr.wasm web/tinyasr-relaxed.wasm web/tinyasr-mt.wasm web/tinyasr-mt-relaxed.wasm \
         models/tr-az.tzf.gz models/silero_vad.onnx.gz models/tinypar.tpar.gz; do
  [ -s "engine/${f##*/}" ] || curl -fsSL "$from/$f" -o "engine/${f##*/}"
done
