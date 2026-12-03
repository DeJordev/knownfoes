#!/bin/sh
# Generates the self-test addon into $WOW_ADDONS_DIR/KnownFoesSelfTest from the
# working tree.
#
# Only that folder is written. It carries a `.selftest-install` marker; a folder
# of that name without it is left alone unless --force is given. The real addon
# and SavedVariables are never touched.
#
# Usage: WOW_ADDONS_DIR=<client>/Interface/AddOns sh scripts/install-selftest.sh [--force]
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
LUA=.tools/bin/lua
ADDON=KnownFoesSelfTest
TOC=KnownFoes_Forever.toc
MARKER=.selftest-install

die() {
	echo "install-selftest: $*" >&2
	exit 1
}

force=false
case "${1:-}" in
--force) force=true ;;
"") ;;
*) die "usage: install-selftest.sh [--force]" ;;
esac

[ -n "${WOW_ADDONS_DIR:-}" ] || die "set WOW_ADDONS_DIR to the client's Interface/AddOns folder"
[ -d "$WOW_ADDONS_DIR" ] || die "WOW_ADDONS_DIR is not a directory: $WOW_ADDONS_DIR"
# A guard against a mistyped path: the target is removed and replaced below.
[ "$(basename "$WOW_ADDONS_DIR")" = AddOns ] || die "WOW_ADDONS_DIR must be a folder named AddOns: $WOW_ADDONS_DIR"

target="$WOW_ADDONS_DIR/$ADDON"
if { [ -e "$target" ] || [ -L "$target" ]; } && [ ! -f "$target/$MARKER" ] && [ "$force" = false ]; then
	die "$target is not a self-test install; run 'make install-selftest FORCE=1' to replace it"
fi

toc=$(cat "$TOC")
build=$(git describe --always --dirty 2>/dev/null || echo unknown)
paths=$("$LUA" scripts/selftest.lua paths "$toc" "$build")

# Generate everything first, so a failure keeps the old copy.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
IFS='
'
set -f
for path in $paths; do
	mkdir -p "$work/$(dirname "$path")"
	"$LUA" scripts/selftest.lua content "$toc" "$build" "$path" >"$work/$path"
done
: >"$work/$MARKER"

rm -rf "$target"
mkdir "$target"
cp -R "$work/." "$target/"
echo "install-selftest: installed build $build to $target"
