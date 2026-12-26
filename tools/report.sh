#!/usr/bin/env bash
# Keeps one open issue per problem and closes it once the problem is gone.
# usage: tools/report.sh <label> <title> <file with the text; empty or missing means solved>
# Needs GH_TOKEN and GH_REPO.
set -euo pipefail

label=$1 title=$2 text=$3
open=$(gh api "repos/$GH_REPO/issues?labels=$label&state=open" --jq '.[].number')

if [[ ! -s $text ]]; then
	for issue in $open; do
		gh issue close "$issue" --comment "Solved."
	done
elif [[ -n $open ]]; then
	gh issue edit "${open%%$'\n'*}" --body-file "$text"
else
	gh label create "$label" --force >/dev/null
	gh issue create --label "$label" --title "$title" --body-file "$text"
fi
