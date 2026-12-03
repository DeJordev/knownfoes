#!/bin/sh
# Writes $OUT/selftest-report.md from the self-test's saved results under
# $WOW_DIR/WTF, and $OUT/contact-sheet.html with the run's screenshots, copied
# from $WOW_DIR/Screenshots into $OUT/screenshots. MOCKUP, if set, is an HTML
# file copied next to the sheet to compare against. The client saves results at
# /reload or logout. Reads only the self-test's own SavedVariables files and the
# screenshots its runs name.
#
# Usage: WOW_DIR=<client folder holding WTF> OUT=<folder> [MOCKUP=<html>] sh scripts/selftest-report.sh
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
LUA="$ROOT/.tools/bin/lua"

die() {
	echo "selftest-report: $*" >&2
	exit 1
}

[ -n "${WOW_DIR:-}" ] || die "set WOW_DIR to the client folder that holds WTF"
[ -d "$WOW_DIR/WTF" ] || die "no WTF folder in WOW_DIR: $WOW_DIR"
[ -n "${OUT:-}" ] || die "set OUT to the folder for the report"

[ -z "${MOCKUP:-}" ] || [ -f "$MOCKUP" ] || die "MOCKUP is not a file: $MOCKUP"

# Relative paths are the caller's, so resolve them before changing folder.
wtf=$(cd "$WOW_DIR/WTF" && pwd)
mkdir -p "$OUT"
out=$(cd "$OUT" && pwd)
screens=$(cd "$WOW_DIR" && pwd)/Screenshots
mockup=-
if [ -n "${MOCKUP:-}" ]; then
	mockup=mockup.html
	[ "$MOCKUP" -ef "$out/$mockup" ] || cp "$MOCKUP" "$out/$mockup"
fi
cd "$ROOT"

set -- "$wtf"/Account/*/SavedVariables/KnownFoesSelfTest.lua
[ -f "$1" ] || die "no saved results: run /kfselftest, then /reload or log out"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$LUA" scripts/selftest-report.lua "$@" >"$work/report.md" || die "no report written"
cp "$work/report.md" "$out/selftest-report.md"
echo "selftest-report: $out/selftest-report.md"

if [ -d "$screens" ]; then
	ls "$screens" >"$work/screens"
else
	: >"$work/screens"
fi
"$LUA" scripts/selftest-report.lua sheet "$work/sheet.html" "$work/screens" "$mockup" "$@" >"$work/used" ||
	die "no contact sheet written"
if [ -f "$work/sheet.html" ]; then
	mkdir -p "$out/screenshots"
	while IFS= read -r name; do
		cp "$screens/$name" "$out/screenshots/$name"
	done <"$work/used"
	cp "$work/sheet.html" "$out/contact-sheet.html"
	echo "selftest-report: $out/contact-sheet.html"
else
	echo "selftest-report: no run took screenshots, so no contact sheet"
fi
