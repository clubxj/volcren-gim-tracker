#!/usr/bin/env bash
# Format check (StyLua) and type check (luau-analyze) of the plugin against Volcren's SDK; --fix formats.
# Needs .client/ from tools/fetch_client.sh.
set -euo pipefail

cd "$(dirname -- "${BASH_SOURCE[0]}")/.."
mode=--check
[[ ${1:-} == --fix ]] && mode=
stylua --config-path tools/stylua.toml $mode plugin tests

problems=$(luau-analyze plugin 2>&1 || true)
if [[ -n $problems ]]; then
	echo "$problems"
	exit 1
fi
