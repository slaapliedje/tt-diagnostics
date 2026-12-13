#!/bin/sh
# Build vasm (m68k, madmac syntax) and vlink into tools/bin.
#
#   sh tools/build-tools.sh <vasm-source> <vlink-source>
#
# Each source may be an unpacked directory or a .tar.gz. Download them
# from the "Source" pages of http://sun.hasenbraten.de/vasm/ and
# http://sun.hasenbraten.de/vlink/ (or point at a git checkout).
#
# Do not pass your own CFLAGS to vasm's make: its Makefile enables the
# output formats through CFLAGS, and a vasm built without them fails with
# "fatal error 17: could not initialize output module". (Some distribution
# packages have this problem.)
set -e
top=$(cd "$(dirname "$0")/.." && pwd)
bin=$top/tools/bin
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$bin"

fetch() {	# fetch <name> <arg> -> prints source dir
	if [ -d "$2" ]; then cp -r "$2" "$work/$1"
	else
		[ -f "$2" ] || { echo "usage: $0 <vasm-source> <vlink-source> (dir or .tar.gz)" >&2; exit 1; }
		mkdir "$work/$1" && tar -xzf "$2" -C "$work/$1" --strip-components=1
	fi
	echo "$work/$1"
}

src=$(fetch vasm "$1")
make -C "$src" CPU=m68k SYNTAX=madmac >/dev/null
cp "$src/vasmm68k_madmac" "$bin/"

src=$(fetch vlink "$2")
mkdir -p "$src/objects"
make -C "$src" >/dev/null
cp "$src/vlink" "$bin/"

printf '\tnop\n' > "$work/t.s"
"$bin/vasmm68k_madmac" -quiet -Fvobj -o "$work/t.o" "$work/t.s"
echo "built: $bin/vasmm68k_madmac, $bin/vlink"
