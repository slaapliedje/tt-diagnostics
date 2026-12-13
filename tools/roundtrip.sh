#!/bin/sh
# roundtrip.sh ROM SRC.s OUT.bin [ASFLAGS...] - assemble and compare against ROM
set -e
ROM="$1"; SRC="$2"; OUT="$3"; shift 3
D=$(cd "$(dirname "$0")" && pwd)
cd "$(dirname "$SRC")"
"$D/bin/vasmm68k_madmac" -quiet -m68030 -m68882 -no-opt -Fbin "$@" -o "$OUT" "$(basename "$SRC")"
if cmp -s "$ROM" "$OUT"; then echo "IDENTICAL: $(basename "$OUT") == $(basename "$ROM")"; else
  echo "DIFFER:"; cmp -l "$ROM" "$OUT" | head -5; cmp "$ROM" "$OUT" || true; ls -l "$ROM" "$OUT"; exit 1; fi
