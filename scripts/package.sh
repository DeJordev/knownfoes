#!/bin/sh
# Builds dist/KnownFoes-<version>.zip from the committed HEAD and validates it.
#
# The archive comes from `git archive`, so it holds the committed files, never
# uncommitted edits, and a package built on a tag matches the tagged source.
# On a tag `vX.Y.Z` (or `X.Y.Z`) the version is X.Y.Z and must equal the TOC's
# `## Version`; elsewhere it is `git describe --tags --always` (a dev build).
#
# Requires: git, unzip and the Lua installed by `make setup`.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
LUA=.tools/bin/lua
ADDON=KnownFoes
TOC=KnownFoes_Forever.toc

die() {
	echo "package: $*" >&2
	exit 1
}

toc_text=$(git show "HEAD:$TOC")
if tag=$(git describe --tags --exact-match HEAD 2>/dev/null); then
	version=${tag#v}
	toc_version=$("$LUA" scripts/manifest.lua version "$toc_text")
	[ "$toc_version" = "$version" ] || die "tag $tag does not match the TOC version '$toc_version'"
else
	version=$(git describe --tags --always HEAD)
fi
if [ -n "$(git status --porcelain)" ]; then
	echo "package: uncommitted changes are not packaged" >&2
fi

files=$("$LUA" scripts/manifest.lua files "$TOC" "$toc_text")
out="dist/$ADDON-$version.zip"
mkdir -p dist
rm -f "$out"

# One path per line; TOC paths have no spaces, so split on newlines only.
IFS='
'
set -f
git archive --format=zip --prefix="$ADDON/" -o "$out" HEAD -- $files

if ! "$LUA" scripts/manifest.lua check "$ADDON" "$TOC" "$toc_text" "$(unzip -Z1 "$out")"; then
	rm -f "$out"
	die "invalid package, removed"
fi
echo "package: $out"
