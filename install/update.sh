#!/usr/bin/env bash
# Installs the newest release in Volcren's plugins folder. The version before it stays in .old-group_ironmen_tracker.
# usage: install/update.sh [--rollback] [plugins folder]
# Without a folder it looks for the one Volcren made in a Wine prefix. --rollback puts the version before back and
# skips the one it replaces until a newer one comes out.
set -euo pipefail

repo=clubxj/volcren-gim-tracker
id=group_ironmen_tracker

rollback=
if [[ ${1:-} == --rollback ]]; then
	rollback=1
	shift
fi

find_folder() {
	local found=()
	shopt -s nullglob
	for agent in ~/.local/share/bolt-launcher/*/drive_c/users/*/AppData/Local/agent \
		~/.wine*/drive_c/users/*/AppData/Local/agent; do
		found+=("$agent/plugins")
	done
	if ((${#found[@]} != 1)); then
		echo "Found ${#found[@]} Volcren folders, so give the plugins folder yourself." >&2
		echo "The loader's client page opens it with 'Open plugins folder'." >&2
		printf '  %s\n' "${found[@]}" >&2
		exit 1
	fi
	echo "${found[0]}"
}

version_in() {
	python3 -Ic 'import json, sys; print(json.load(open(sys.argv[1]))["version"])' "$1/manifest.json" 2>/dev/null || true
}

folder=${1:-$(find_folder)}
installed=$folder/$id
old=$folder/.old-$id
new=$folder/.new-$id
skip=$folder/.skip-$id
current=$(version_in "$installed")

if [[ $rollback ]]; then
	if [[ ! -d $old ]]; then
		echo "There is no version before $current to go back to." >&2
		exit 1
	fi
	echo "$current" >"$skip"
	rm -rf "$new"
	mv "$installed" "$new"
	mv "$old" "$installed"
	rm -rf "$new"
	echo "Back to $(version_in "$installed"), and $current won't be installed again."
	exit 0
fi

tag=$(gh release view --repo "$repo" --json tagName --jq .tagName)
latest=${tag#v}
if [[ $latest == "$current" ]]; then
	echo "$latest is installed already."
	exit 0
fi
if [[ -f $skip && $(<"$skip") == "$latest" ]]; then
	echo "$latest was rolled back, so it is skipped."
	exit 0
fi

download=$(mktemp -d)
trap 'rm -rf "$download" "$new"' EXIT
gh release download "$tag" --repo "$repo" --dir "$download" --pattern "$id.zip*"
(cd "$download" && sha256sum --quiet --check "$id.zip.sha256")
python3 -Im zipfile -e "$download/$id.zip" "$download/unpacked"
if [[ $(version_in "$download/unpacked/$id") != "$latest" ]]; then
	echo "The release $tag doesn't hold version $latest." >&2
	exit 1
fi

mkdir -p "$folder"
rm -rf "$new"
cp -r "$download/unpacked/$id" "$new"
if [[ -d $installed ]]; then
	rm -rf "$old"
	mv "$installed" "$old"
fi
mv "$new" "$installed"
echo "Installed $latest${current:+ over $current} in $folder. Press Reload plugins in the VOLCREN panel, or restart the client."
