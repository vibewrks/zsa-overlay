#!/usr/bin/env bash
# Compiles Firmware/keymap against ZSA's QMK fork in a container; the .bin lands in build/firmware/.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REVISION="${1:-reva}"
IMAGE="moonlander-qmk"
KEYMAP="custom"
OUT="$ROOT/build/firmware"

case "$REVISION" in
    reva | revb) ;;
    *)
        echo "usage: $(basename "$0") [reva|revb]   (default: reva, USB ID 3297:1969)" >&2
        exit 2
        ;;
esac

echo "==> Building toolchain image ($IMAGE)"
docker build --tag "$IMAGE" - < "$ROOT/Firmware/Dockerfile"

echo "==> Compiling zsa/moonlander/$REVISION"
mkdir -p "$OUT"
docker run --rm \
    --volume "$ROOT/Firmware/keymap:/qmk_firmware/keyboards/zsa/moonlander/keymaps/$KEYMAP:ro" \
    --volume "$OUT:/out" \
    "$IMAGE" \
    sh -c "qmk compile -kb zsa/moonlander/$REVISION -km $KEYMAP && cp zsa_moonlander_${REVISION}_$KEYMAP.bin /out/"

echo "Built: $OUT/zsa_moonlander_${REVISION}_$KEYMAP.bin"
