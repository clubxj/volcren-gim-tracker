#!/usr/bin/env bash
# Loads the plugin with Volcren's own loader and sandbox, from the source in .client/, by adding tests/loader_test.rs to it.
set -euo pipefail

cd "$(dirname -- "${BASH_SOURCE[0]}")/.."
installed=.client/plugins/group_ironmen_tracker
module=.client/src/injector/src/plugins/mod.rs

rm -rf "$installed"
cp -r plugin "$installed"
cp tests/loader_test.rs .client/src/injector/src/plugins/tracker_loader_test.rs
grep -q tracker_loader_test "$module" || printf '\n#[cfg(test)]\nmod tracker_loader_test;\n' >>"$module"

cd .client
result=$(cargo test -p injector --lib --no-default-features plugins:: 2>&1) || {
	echo "$result"
	exit 1
}
echo "$result" | tail -n 4
grep -q 'the_tracker_loads_and_draws_in_the_real_sandbox ... ok' <<<"$result"
