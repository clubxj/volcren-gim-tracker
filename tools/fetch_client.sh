#!/usr/bin/env bash
# Puts the source of Volcren's latest release in .client/: its SDK for the type check and its loader for the tests.
set -euo pipefail

cd "$(dirname -- "${BASH_SOURCE[0]}")/.."
repo=https://github.com/volcren-bot/client

latest=$(curl -fsSLo /dev/null -w '%{url_effective}' "$repo/releases/latest")
tag=${latest##*/tag/}
if [[ $latest == "$tag" ]]; then
	echo "::error::Volcren has no latest release at $latest" >&2
	exit 1
fi
if [[ -d .client/.git && $(git -C .client describe --tags --exact-match 2>/dev/null) == "$tag" ]]; then
	echo "Volcren $tag is already here."
	exit 0
fi
rm -rf .client
git clone -q --depth 1 --branch "$tag" "$repo" .client
echo "Volcren $tag"
