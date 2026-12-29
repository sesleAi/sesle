#!/bin/sh
# Fetch the pinned tinyasr sources and models into build/, without its 1 GB of other models.
set -eu
cd "$(dirname "$0")/.."
commit=c2e03f26442ab2e4b9e14c3919a85eede2f86d84
dir="build/tinyasr"
if [ ! -d "$dir/.git" ]; then
    mkdir -p build
    git clone -q --filter=blob:none --no-checkout https://github.com/dkaraush/tinyasr "$dir"
fi
set -- /src/ /include/ /Cargo.toml /LICENSE /models/silero_vad.onnx.gz /models/tinypar.tpar.gz
for pack in $MODELS; do set -- "$@" "/models/$pack.tzf.gz"; done
git -C "$dir" sparse-checkout set --no-cone "$@"
git -C "$dir" checkout -q "$commit"
echo "$PWD/$dir"
