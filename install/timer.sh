#!/usr/bin/env bash
# Runs install/update.sh once a day through a systemd user timer.
# usage: install/timer.sh [plugins folder] | --remove
set -euo pipefail

name=volcren-gim-tracker
units=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user
update=$(cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/update.sh

if [[ ${1:-} == --remove ]]; then
	systemctl --user disable --now "$name.timer"
	rm -f "$units/$name.timer" "$units/$name.service"
	systemctl --user daemon-reload
	exit 0
fi

"$update" "$@"
mkdir -p "$units"
cat >"$units/$name.service" <<UNIT
[Unit]
Description=Update the Group Ironmen Tracker plugin for Volcren

[Service]
Type=oneshot
Environment="PATH=$PATH"
ExecStart="$update"${1:+ "$1"}
UNIT
cat >"$units/$name.timer" <<UNIT
[Unit]
Description=Update the Group Ironmen Tracker plugin for Volcren every day

[Timer]
OnCalendar=daily
RandomizedDelaySec=1h
Persistent=true

[Install]
WantedBy=timers.target
UNIT
systemctl --user daemon-reload
systemctl --user enable --now "$name.timer"
echo "Updates run daily. Their log: journalctl --user -u $name"
