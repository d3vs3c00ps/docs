#!/usr/bin/env bash
# The practice machine of the Nix course, in a container (tests/nixos/learn.nix).
#
# Usage: scripts/nixos-learn.sh [reset]
#   Opens a shell as alice (password: alice). The machine is kept between runs;
#   reset throws it away, so the next run starts from a new one.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
NAME=nix-course

case ${1:-} in
  '') ;;
  reset) docker rm -fv "$NAME" >/dev/null 2>&1 || true; echo "The next start gives a new machine."; exit 0 ;;
  *) sed -n '2,7p' "$0" >&2; exit 1 ;;
esac

if docker container inspect "$NAME" >/dev/null 2>&1; then
  docker start "$NAME" >/dev/null
else
  echo "Preparing the machine. The first time takes a few minutes." >&2
  image=$("$ROOT/scripts/nixos-image.sh" tests/nixos/learn.nix)
  docker run -d --name "$NAME" --hostname course-01 --privileged --cgroupns=private \
    --tmpfs /run --tmpfs /run/lock -e container=docker "$image" >/dev/null
fi
for _ in $(seq 90); do
  state=$(docker exec "$NAME" systemctl is-system-running 2>/dev/null || true)
  [[ $state == running || $state == degraded ]] && break
  sleep 1
done
if [[ $state != running && $state != degraded ]]; then
  echo "The machine did not start (state: ${state:-none}). Try: task nixos:learn -- reset" >&2
  exit 1
fi
tty=(-i)
[[ -t 0 && -t 1 ]] && tty+=(-t)
status=0
docker exec "${tty[@]}" "$NAME" su - alice || status=$?
docker stop "$NAME" >/dev/null
exit "$status"
