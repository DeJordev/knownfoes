#!/bin/sh
# Copies the working tree's shippable files to $WOW_ADDONS_DIR/KnownFoes so the
# client loads the code under development.
#
# Only that folder is written. The copy carries a `.dev-install` marker; a
# KnownFoes folder without it (a release install, a symlink, anything else) is
# left alone unless --force is given. SavedVariables live outside AddOns and
# are never touched.
#
# Usage: WOW_ADDONS_DIR=<client>/Interface/AddOns sh scripts/install-dev.sh [--force]
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
LUA=.tools/bin/lua
ADDON=KnownFoes
TOC=KnownFoes_Forever.toc
MARKER=.dev-install

die() {
	echo "install-dev: $*" >&2
	exit 1
}

force=false
case "${1:-}" in
--force) force=true ;;
"") ;;
*) die "usage: install-dev.sh [--force]" ;;
esac

[ -n "${WOW_ADDONS_DIR:-}" ] || die "set WOW_ADDONS_DIR to the client's Interface/AddOns folder"
[ -d "$WOW_ADDONS_DIR" ] || die "WOW_ADDONS_DIR is not a directory: $WOW_ADDONS_DIR"
# A guard against a mistyped path: the target is removed and recreated below.
[ "$(basename "$WOW_ADDONS_DIR")" = AddOns ] || die "WOW_ADDONS_DIR must be a folder named AddOns: $WOW_ADDONS_DIR"

target="$WOW_ADDONS_DIR/$ADDON"
if { [ -e "$target" ] || [ -L "$target" ]; } && [ ! -f "$target/$MARKER" ] && [ "$force" = false ]; then
	die "$target is not a dev install; run 'make install-dev FORCE=1' to replace it"
fi

files=$("$LUA" scripts/manifest.lua files "$TOC" "$(cat "$TOC")")
IFS='
'
set -f

# Validate before touching the target, so a failure keeps the old copy.
listing=""
for file in $files; do
	[ -f "$file" ] && listing="$listing$ADDON/$file
"
done
"$LUA" scripts/manifest.lua check "$ADDON" "$TOC" "$(cat "$TOC")" "$listing" || die "nothing installed"

rm -rf "$target"
for file in $files; do
	mkdir -p "$target/$(dirname "$file")"
	cp "$file" "$target/$file"
done
: >"$target/$MARKER"
echo "install-dev: installed to $target"
