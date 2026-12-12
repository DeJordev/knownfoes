#!/bin/sh
# Uploads a packaged addon zip to CurseForge via the Upload API.
#
# Required environment variables:
#   CF_PROJECT_ID        Numeric CurseForge project ID
#   CF_VERSION           Release version string (e.g. 0.1.0)
#   CF_ZIP               Path to the packaged zip file
#   CF_CHANGELOG_FILE    Path to the Markdown changelog file
#   CF_API_KEY           CurseForge API token (required unless CF_DRY_RUN=true and CF_GAME_VERSION_IDS is set)
#   CF_GAME_VERSIONS     Comma-separated game version names (required unless CF_GAME_VERSION_IDS is set)
#
# Optional environment variables:
#   CF_GAME_VERSION_IDS  Comma-separated numeric CurseForge gameVersion IDs (skips API lookup)
#   CF_DRY_RUN           "true" to print resolved metadata and skip the upload (default: "false")
#   CF_API_BASE          CurseForge API base URL (default: "https://wow.curseforge.com")
set -eu

die() {
	echo "curseforge: $*" >&2
	exit 1
}

for cmd in curl jq basename; do
	command -v "$cmd" >/dev/null 2>&1 || die "missing required command: $cmd"
done

CF_API_BASE=${CF_API_BASE:-https://wow.curseforge.com}
CF_DRY_RUN=${CF_DRY_RUN:-false}
CF_GAME_VERSION_IDS=${CF_GAME_VERSION_IDS:-}
CF_GAME_VERSIONS=${CF_GAME_VERSIONS:-}
CF_API_KEY=${CF_API_KEY:-}

[ -n "${CF_PROJECT_ID:-}" ] || die "CF_PROJECT_ID is required"
case "$CF_PROJECT_ID" in
*[!0-9]*) die "CF_PROJECT_ID must be numeric: $CF_PROJECT_ID" ;;
esac

[ -n "${CF_VERSION:-}" ] || die "CF_VERSION is required"
[ -n "${CF_ZIP:-}" ] && [ -s "$CF_ZIP" ] || die "CF_ZIP missing or empty: ${CF_ZIP:-}"
[ -n "${CF_CHANGELOG_FILE:-}" ] && [ -s "$CF_CHANGELOG_FILE" ] ||
	die "CF_CHANGELOG_FILE missing or empty: ${CF_CHANGELOG_FILE:-}"

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

fetch_api() {
	endpoint=$1
	out_file=$2
	[ -n "$CF_API_KEY" ] || die "CF_API_KEY is required for $endpoint"
	http_code=$(
		curl -sS \
			-H "X-Api-Token: $CF_API_KEY" \
			-w '%{http_code}' \
			-o "$out_file" \
			"$CF_API_BASE$endpoint"
	)
	case "$http_code" in
	2??) ;;
	*)
		echo "curseforge: GET $endpoint failed (HTTP $http_code):" >&2
		cat "$out_file" >&2
		echo >&2
		exit 1
		;;
	esac
}

if [ -n "$CF_GAME_VERSION_IDS" ]; then
	ids_lines=""
	IFS=','
	set -f
	for raw_id in $CF_GAME_VERSION_IDS; do
		set +f
		id=$(printf '%s' "$raw_id" | tr -d '[:space:]')
		case "$id" in
		"" | 0 | *[!0-9]*)
			die "CF_GAME_VERSION_IDS must be positive integers (got '$id')"
			;;
		esac
		ids_lines="${ids_lines}${id}
"
	done
	set +f
	unset IFS
	[ -n "$ids_lines" ] || die "CF_GAME_VERSION_IDS resolved to no IDs"
	game_versions_json=$(printf '%s' "$ids_lines" | jq -R 'select(length > 0) | tonumber' | jq -s '.')
else
	[ -n "$CF_GAME_VERSIONS" ] || die "CF_GAME_VERSIONS is required when CF_GAME_VERSION_IDS is unset"

	fetch_api "/api/game/version-types" "$WORK/version-types.json"
	type_count=$(
		jq '[.[] | select(((.slug // "") | ascii_downcase | test("forever")) or ((.name // "") | ascii_downcase | test("forever")))] | length' \
			"$WORK/version-types.json"
	)
	if [ "$type_count" -ne 1 ]; then
		echo "curseforge: expected exactly 1 Forever gameVersionType, found $type_count. Available types:" >&2
		jq -c '.[] | {id, name, slug}' "$WORK/version-types.json" >&2
		exit 1
	fi
	type_id=$(
		jq -r '[.[] | select(((.slug // "") | ascii_downcase | test("forever")) or ((.name // "") | ascii_downcase | test("forever")))][0].id' \
			"$WORK/version-types.json"
	)

	fetch_api "/api/game/versions" "$WORK/versions.json"

	ids_lines=""
	IFS=','
	set -f
	for raw_ver in $CF_GAME_VERSIONS; do
		set +f
		ver=$(printf '%s' "$raw_ver" | tr -d '[:space:]')
		[ -n "$ver" ] || die "empty version entry in CF_GAME_VERSIONS"
		match_count=$(
			jq --argjson tid "$type_id" --arg ver "$ver" \
				'[.[] | select(.gameVersionTypeID == $tid and .name == $ver)] | length' \
				"$WORK/versions.json"
		)
		if [ "$match_count" -ne 1 ]; then
			echo "curseforge: expected 1 version matching '$ver' under type $type_id, found $match_count. Available Forever versions:" >&2
			jq -r --argjson tid "$type_id" '.[] | select(.gameVersionTypeID == $tid) | .name' \
				"$WORK/versions.json" >&2
			exit 1
		fi
		ver_id=$(
			jq -r --argjson tid "$type_id" --arg ver "$ver" \
				'[.[] | select(.gameVersionTypeID == $tid and .name == $ver)][0].id' \
				"$WORK/versions.json"
		)
		ids_lines="${ids_lines}${ver_id}
"
	done
	set +f
	unset IFS
	game_versions_json=$(printf '%s' "$ids_lines" | jq -R 'select(length > 0) | tonumber' | jq -s '.')
fi

metadata=$(
	jq -nc \
		--rawfile changelog "$CF_CHANGELOG_FILE" \
		--arg display "Known Foes v$CF_VERSION" \
		--argjson versions "$game_versions_json" \
		'{
			changelog: $changelog,
			changelogType: "markdown",
			displayName: $display,
			gameVersions: $versions,
			releaseType: "release"
		}'
)

upload_url="$CF_API_BASE/api/projects/$CF_PROJECT_ID/upload-file"

if [ "$CF_DRY_RUN" = "true" ]; then
	echo "curseforge: dry-run (no upload)"
	echo "curseforge: url=$upload_url"
	echo "curseforge: zip=$CF_ZIP"
	printf '%s\n' "$metadata" | jq .
	exit 0
fi

[ -n "$CF_API_KEY" ] || die "CF_API_KEY is required for upload"

http_code=$(
	curl -sS \
		-H "X-Api-Token: $CF_API_KEY" \
		--form-string "metadata=$metadata" \
		-F "file=@$CF_ZIP;type=application/zip" \
		-w '%{http_code}' \
		-o "$WORK/upload-response.json" \
		"$upload_url"
)

case "$http_code" in
2??) ;;
*)
	echo "curseforge: upload failed (HTTP $http_code):" >&2
	cat "$WORK/upload-response.json" >&2
	echo >&2
	exit 1
	;;
esac

file_id=$(jq -r '.id // empty' "$WORK/upload-response.json")
[ -n "$file_id" ] || die "upload response missing file id: $(cat "$WORK/upload-response.json")"

echo "curseforge: uploaded $(basename "$CF_ZIP") (file id $file_id)"
