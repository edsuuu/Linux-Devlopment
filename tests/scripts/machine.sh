#!/usr/bin/env bash
# Sobe o container "machine" com systemd como processo 1. Só para o runner do Actions.
# Uso: machine.sh <imagem base>
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

docker build --quiet --build-arg BASE="$1" --tag machine "$ROOT/tests/scripts"
install -d -m 777 "$ROOT/out"
docker run -d --name machine --privileged --cgroupns=host \
    -v "$ROOT:/repo:ro" -v "$ROOT/out:/out" machine

for _ in {1..30}; do
    STATE="$(docker exec machine systemctl is-system-running 2> /dev/null || true)"
    case "$STATE" in
        running | degraded) break ;;
    esac
    sleep 1
done

echo "processo 1: $(docker exec machine cat /proc/1/comm), estado: $STATE"
docker exec machine systemctl --failed --no-legend
test "$(docker exec machine cat /proc/1/comm)" = systemd
