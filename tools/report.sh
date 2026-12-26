#!/usr/bin/env bash
# Keeps one open issue per problem and closes it once the problem is gone.
# usage: tools/report.sh <label> <title> <file with the text; empty or missing means solved>
# Needs GH_TOKEN and GH_REPO.
set -euo pipefail

label=$1 title=$2 text=$3
open=$(gh issue list --label "$label" --state open --json number --jq '.[0].number // empty')

if [[ ! -s $text ]]; then
	if [[ -n $open ]]; then
		gh issue close "$open" --comment "Solved."
	fi
elif [[ -n $open ]]; then
	gh issue edit "$open" --body-file "$text"
else
	gh label create "$label" --force >/dev/null
	gh issue create --label "$label" --title "$title" --body-file "$text"
fi
