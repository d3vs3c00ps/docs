#!/usr/bin/env bash
# The practice machine of the Nix course, in a container (tests/nixos/learn.nix).
#
# Usage: scripts/nixos-learn.sh [two|reset]
#   Opens a shell as alice (password: alice). The machine is kept between runs.
#   two also starts course-02, for the lessons about several machines. The first one
#   reaches it by this name. reset throws both away: the next run starts from new ones.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
NAME=nix-course
hosts=(course-01)

case ${1:-} in
  '') ;;
  two) hosts=(course-02 course-01) ;;
  reset)
    docker rm -fv "$NAME-course-01" "$NAME-course-02" >/dev/null 2>&1 || true
    echo "The next start gives a new machine."
    exit 0
    ;;
  *) sed -n '2,8p' "$0" >&2; exit 1 ;;
esac

docker network inspect "$NAME" >/dev/null 2>&1 || docker network create "$NAME" >/dev/null
for h in "${hosts[@]}"; do
  c=$NAME-$h
  new=
  if docker container inspect "$c" >/dev/null 2>&1; then
    docker start "$c" >/dev/null
  else
    new=1
    echo "Preparing $h. The first time takes a few minutes." >&2
    image=$("$ROOT/scripts/nixos-image.sh" tests/nixos/learn.nix)
    docker run -d --name "$c" --hostname "$h" --network "$NAME" --network-alias "$h" --privileged \
      --cgroupns=private --tmpfs /run --tmpfs /run/lock -e container=docker "$image" >/dev/null
  fi
  for _ in $(seq 90); do
    state=$(docker exec "$c" systemctl is-system-running 2>/dev/null || true)
    [[ $state == running || $state == degraded ]] && break
    sleep 1
  done
  if [[ $state != running && $state != degraded ]]; then
    echo "$h did not start (state: ${state:-none}). Try: task nixos:learn -- reset" >&2
    exit 1
  fi
  # Both start from one image, whose files say course-01.
  [[ -z $new ]] || docker exec "$c" sed -i "s/course-01/$h/" /etc/nixos/lab.nix
done
tty=(-i)
[[ -t 0 && -t 1 ]] && tty+=(-t)
status=0
docker exec "${tty[@]}" "$NAME-course-01" su - alice || status=$?
for h in "${hosts[@]}"; do docker stop "$NAME-$h" >/dev/null; done
exit "$status"
