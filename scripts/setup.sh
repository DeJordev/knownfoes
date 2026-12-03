#!/bin/sh
# Installs the pinned development tools into .tools/. Safe to re-run: a tool
# whose pinned version is already installed is skipped.
#
# Requires: a C compiler (cc), make, curl, tar, unzip, git and sha256sum or
# shasum. Supported hosts: Linux and macOS, x86_64 and arm64.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TOOLS="$ROOT/.tools"
CACHE="$TOOLS/downloads"

# Pins. Change a version and its checksum together.
LUA_VERSION=5.1.5
LUA_SHA256=2640fc56a795f29d28ef15e13c34a47e223960b0240e8cb0a82d9b0738695333
LUAROCKS_VERSION=3.13.0
LUAROCKS_SHA256=245bf6ec560c042cb8948e3d661189292587c5949104677f1eecddc54dbe7e37
STYLUA_VERSION=2.6.0
LUALS_VERSION=3.19.2
WOW_API_COMMIT=d0b5b51fac4c52c493371b9b18e66ce604ea4326
WOW_API_SHA256=d41a9ddc37f36934f43bbc69d640fda7936b48c54e560ba75cf756b1ec2a8311
# Every rock, including transitive dependencies, at an exact version.
ROCKS="
argparse 0.7.2-1
luafilesystem 1.9.0-1
luacheck 1.2.0-1
lua_cliargs 3.0.2-1
luasystem 0.7.1-1
dkjson 2.11-1
say 1.4.1-3
luassert 1.9.0-1
lua-term 0.8-1
penlight 1.15.0-1
mediator_lua 1.1.2-0
busted 2.3.0-1
"

die() {
	echo "setup: $*" >&2
	exit 1
}

sha256() {
	if command -v sha256sum >/dev/null 2>&1; then
		sha256sum "$1" | cut -d ' ' -f 1
	else
		shasum -a 256 "$1" | cut -d ' ' -f 1
	fi
}

# fetch URL SHA256 FILE: downloads into the cache and verifies the checksum.
fetch() {
	out="$CACHE/$3"
	if [ ! -f "$out" ] || [ "$(sha256 "$out")" != "$2" ]; then
		echo "setup: downloading $1"
		curl -fsSL -o "$out.part" "$1"
		mv "$out.part" "$out"
	fi
	if [ "$(sha256 "$out")" != "$2" ]; then
		rm -f "$out"
		die "checksum mismatch for $1"
	fi
}

# installed NAME VERSION: true when that version is already installed.
installed() {
	[ -f "$TOOLS/.$1.version" ] && [ "$(cat "$TOOLS/.$1.version")" = "$2" ]
}

mark() {
	echo "$2" >"$TOOLS/.$1.version"
}

for cmd in cc make curl tar unzip git; do
	command -v "$cmd" >/dev/null 2>&1 || die "missing required command: $cmd"
done

case "$(uname -s)" in
Linux) os=linux ;;
Darwin) os=macos ;;
*) die "unsupported OS $(uname -s); on Windows use WSL" ;;
esac
case "$(uname -m)" in
x86_64 | amd64) arch=x86_64 ;;
aarch64 | arm64) arch=arm64 ;;
*) die "unsupported architecture $(uname -m)" ;;
esac

# Release asset names and checksums per platform.
case "$os-$arch" in
linux-x86_64)
	STYLUA_ASSET=stylua-linux-x86_64.zip
	STYLUA_SHA256=a485f72bbfa22e4642e77a84b5edc2611a5cab7477b34e2e709dd8f78e919895
	LUALS_ASSET=lua-language-server-$LUALS_VERSION-linux-x64.tar.gz
	LUALS_SHA256=93ad326b10f6c00911dd8c450fa098332dbd8f9f45d1052f5636a2d54479b947
	;;
linux-arm64)
	STYLUA_ASSET=stylua-linux-aarch64.zip
	STYLUA_SHA256=8e67539e5fdf7a81cd03cf592b0df18d3bb96ee17a5ea5d9bf67b86387b903b0
	LUALS_ASSET=lua-language-server-$LUALS_VERSION-linux-arm64.tar.gz
	LUALS_SHA256=17b8e401a874440adeb649e5024c364f2bb9d15156c74a40e56d1ae9a1b2e4f2
	;;
macos-x86_64)
	STYLUA_ASSET=stylua-macos-x86_64.zip
	STYLUA_SHA256=90779aa873837b2dff8eb3361bd27950303914c24265a59cae0a0d0629d71585
	LUALS_ASSET=lua-language-server-$LUALS_VERSION-darwin-x64.tar.gz
	LUALS_SHA256=6f2174ece5ec63bcd9d5b22b2c902445c1cd9045fafe48c62602448ebf4c09cc
	;;
macos-arm64)
	STYLUA_ASSET=stylua-macos-aarch64.zip
	STYLUA_SHA256=dab9b66d340ca5ffc8225211f1dcf89b84783e09b8cbec8c518497eba81f3c42
	LUALS_ASSET=lua-language-server-$LUALS_VERSION-darwin-arm64.tar.gz
	LUALS_SHA256=79149584320a23bd5fcd5bc31f47a1975acd8a4560a0e89036bb1016fa61687f
	;;
esac

mkdir -p "$CACHE" "$TOOLS/bin"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# Lua 5.1, the language version the WoW client embeds. Built without readline;
# dynamic loading is enabled for the C modules some rocks need.
if ! installed lua "$LUA_VERSION"; then
	fetch "https://www.lua.org/ftp/lua-$LUA_VERSION.tar.gz" "$LUA_SHA256" "lua-$LUA_VERSION.tar.gz"
	tar -xzf "$CACHE/lua-$LUA_VERSION.tar.gz" -C "$WORK"
	if [ "$os" = linux ]; then libs="-Wl,-E -ldl"; else libs=""; fi
	make -C "$WORK/lua-$LUA_VERSION/src" all CC=cc \
		MYCFLAGS="-DLUA_USE_POSIX -DLUA_USE_DLOPEN" MYLIBS="$libs" >/dev/null
	make -C "$WORK/lua-$LUA_VERSION" install INSTALL_TOP="$TOOLS" >/dev/null
	mark lua "$LUA_VERSION"
fi

if ! installed luarocks "$LUAROCKS_VERSION"; then
	fetch "https://luarocks.github.io/luarocks/releases/luarocks-$LUAROCKS_VERSION.tar.gz" \
		"$LUAROCKS_SHA256" "luarocks-$LUAROCKS_VERSION.tar.gz"
	tar -xzf "$CACHE/luarocks-$LUAROCKS_VERSION.tar.gz" -C "$WORK"
	(
		cd "$WORK/luarocks-$LUAROCKS_VERSION"
		./configure --prefix="$TOOLS" --with-lua="$TOOLS" --lua-version=5.1 >/dev/null
		make >/dev/null
		make install >/dev/null
	)
	mark luarocks "$LUAROCKS_VERSION"
fi

# Dependencies are listed above, so luarocks must not resolve its own.
echo "$ROCKS" | while read -r rock version; do
	[ -n "$rock" ] || continue
	installed "rock-$rock" "$version" && continue
	echo "setup: installing $rock $version"
	"$TOOLS/bin/luarocks" --tree "$TOOLS" install --deps-mode=none "$rock" "$version" >/dev/null
	mark "rock-$rock" "$version"
done

if ! installed stylua "$STYLUA_VERSION"; then
	fetch "https://github.com/JohnnyMorganz/StyLua/releases/download/v$STYLUA_VERSION/$STYLUA_ASSET" \
		"$STYLUA_SHA256" "stylua-$STYLUA_VERSION-$STYLUA_ASSET"
	unzip -oq "$CACHE/stylua-$STYLUA_VERSION-$STYLUA_ASSET" -d "$TOOLS/bin"
	chmod +x "$TOOLS/bin/stylua"
	mark stylua "$STYLUA_VERSION"
fi

if ! installed luals "$LUALS_VERSION"; then
	fetch "https://github.com/LuaLS/lua-language-server/releases/download/$LUALS_VERSION/$LUALS_ASSET" \
		"$LUALS_SHA256" "$LUALS_ASSET"
	rm -rf "$TOOLS/lua-language-server"
	mkdir -p "$TOOLS/lua-language-server"
	tar -xzf "$CACHE/$LUALS_ASSET" -C "$TOOLS/lua-language-server"
	mark luals "$LUALS_VERSION"
fi

# WoW API annotations for LuaLS (Ketho/vscode-wow-api). Only Annotations/Core
# is used; the FrameXML annotations are a git submodule not in the archive.
if ! installed wow-api "$WOW_API_COMMIT"; then
	fetch "https://github.com/Ketho/vscode-wow-api/archive/$WOW_API_COMMIT.tar.gz" \
		"$WOW_API_SHA256" "wow-api-$WOW_API_COMMIT.tar.gz"
	rm -rf "$TOOLS/wow-api"
	mkdir -p "$TOOLS/wow-api"
	tar -xzf "$CACHE/wow-api-$WOW_API_COMMIT.tar.gz" -C "$TOOLS/wow-api" --strip-components=1 \
		"vscode-wow-api-$WOW_API_COMMIT/Annotations/Core" "vscode-wow-api-$WOW_API_COMMIT/LICENSE"
	mark wow-api "$WOW_API_COMMIT"
fi

echo "setup: tools ready in .tools/"
