#!/usr/bin/env bash
# Starts a throwaway tracker server (the original's published image and a database) for tests/run.py --server.
# usage: tests/server.sh start|stop; start prints its address
set -euo pipefail

cd "$(dirname -- "${BASH_SOURCE[0]}")/.."
name=gim-tracker-test

stop() {
	docker rm -f "$name-server" "$name-db" >/dev/null 2>&1 || true
	docker network rm "$name" >/dev/null 2>&1 || true
}

case ${1:-} in
stop) stop ;;
start)
	stop
	schema=$(mktemp)
	curl -fsSLo "$schema" https://raw.githubusercontent.com/christoabrown/group-ironmen/HEAD/server/src/sql/schema.sql
	chmod 644 "$schema"
	docker network create "$name" >/dev/null
	docker run -d --name "$name-db" --network "$name" -e POSTGRES_PASSWORD=test -e POSTGRES_DB=test \
		-v "$schema:/docker-entrypoint-initdb.d/schema.sql:ro" postgres:17-alpine >/dev/null
	# The database restarts once after its first setup, so only a connection over the network counts
	for _ in $(seq 60); do
		docker exec "$name-db" pg_isready -q -h 127.0.0.1 -U postgres && break
		sleep 1
	done
	docker run -d --name "$name-server" --network "$name" -p 127.0.0.1::8080 -e PG_USER=postgres \
		-e PG_PASSWORD=test -e PG_HOST="$name-db" -e PG_PORT=5432 -e PG_DB=test -e BACKEND_SECRET=test \
		chrisleeeee/group-ironmen-tracker-backend:latest >/dev/null
	address=http://$(docker port "$name-server" 8080 | head -n 1)
	for _ in $(seq 60); do
		curl -fs "$address/api/captcha-enabled" >/dev/null && echo "$address" && exit 0
		sleep 1
	done
	docker logs "$name-server" >&2
	exit 1
	;;
*)
	sed -n '2,3p' "$0" >&2
	exit 2
	;;
esac
