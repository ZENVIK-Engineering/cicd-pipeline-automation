#!/bin/sh
# Every pipeline step lives here, so Jenkins, GitHub Actions and a laptop all
# run exactly the same commands. Needs only Docker.
#
#   pipeline.sh test | build | scan | deploy | rollback | status | clean
#
# VERSION   image tag to build or deploy (default: current git commit)
# STACK     name of the environment      (default: cicd-demo)
# PORT      port on this computer        (default: 8088)
set -eu
cd "$(dirname "$0")"
export MSYS_NO_PATHCONV=1 # stops Git Bash on Windows from rewriting container paths

IMAGE=${IMAGE:-cicd-demo-app}
STACK=${STACK:-cicd-demo}
PORT=${PORT:-8088}
PROXY_IMAGE=nginx:1.30.9-alpine-slim
TRIVY_IMAGE=aquasec/trivy:0.76.0
PROXY=$STACK-proxy

say() { echo "==> $*"; }
version() { echo "${VERSION:-$(git rev-parse --short=12 HEAD)}"; }
exists() { docker container inspect "$1" >/dev/null 2>&1; }

# The proxy's own configuration records which colour is live.
live_colour() {
  docker exec "$PROXY" sed -n 's/^# live: //p' /etc/nginx/conf.d/default.conf 2>/dev/null || true
}

other() { if [ "$1" = blue ]; then echo green; else echo blue; fi; }

# Asks through the proxy, as a visitor would.
served_version() {
  docker exec "$PROXY" wget -qO- -T 3 http://127.0.0.1/version 2>/dev/null |
    sed -n 's/.*"version": *"\([^"]*\)".*/\1/p'
}

point_proxy_at() {
  docker exec -i "$PROXY" sh -c 'cat >/etc/nginx/conf.d/default.conf && nginx -t -q && nginx -s reload' <<CONF
# live: $1
server {
  listen 80;
  location / {
    proxy_pass http://$STACK-$1:8000;
    proxy_set_header Host \$host;
    proxy_set_header X-Forwarded-For \$remote_addr;
  }
}
CONF
}

wait_until_healthy() {
  i=0
  while [ $i -lt 40 ]; do
    case $(docker inspect -f '{{.State.Status}} {{.State.Health.Status}}' "$1") in
      "running healthy") return 0 ;;
      exited*|dead*|"running unhealthy") return 1 ;;
    esac
    i=$((i + 1)); sleep 1
  done
  return 1
}

# Reloading is not instant, so give the new version a few seconds to answer.
wait_until_served() {
  i=0
  while [ $i -lt 10 ]; do
    [ "$(served_version)" = "$1" ] && return 0
    i=$((i + 1)); sleep 1
  done
  return 1
}

image_version() {
  docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' "$1" | sed -n 's/^APP_VERSION=//p'
}

switch_to() { # new colour, colour to go back to (may be empty)
  point_proxy_at "$1"
  if wait_until_served "$(image_version "$STACK-$1")"; then return 0; fi
  if [ -n "$2" ]; then say "Visitors do not get the new version. Going back to $2"; point_proxy_at "$2"; fi
  return 1
}

cmd_test()  { docker build --target test -t "$IMAGE:test" .; }
cmd_build() { docker build --target release --build-arg "APP_VERSION=$(version)" -t "$IMAGE:$(version)" .; }

# Fails on serious problems that already have a fix.
cmd_scan() {
  docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v cicd-demo-trivy:/root/.cache \
    "$TRIVY_IMAGE" image --quiet --scanners vuln --ignore-unfixed \
    --severity HIGH,CRITICAL --exit-code 1 "$IMAGE:$(version)"
}

cmd_deploy() {
  new_version=$(version)
  docker network inspect "$STACK" >/dev/null 2>&1 || docker network create "$STACK" >/dev/null
  if ! exists "$PROXY"; then
    docker run -d --name "$PROXY" --network "$STACK" -m 32m --restart unless-stopped \
      -p "127.0.0.1:$PORT:80" "$PROXY_IMAGE" >/dev/null
  fi
  live=$(live_colour)
  new=$(other "${live:-green}")

  say "Starting $new_version as $new (live now: ${live:-nothing})"
  docker rm -f "$STACK-$new" >/dev/null 2>&1 || true
  docker run -d --name "$STACK-$new" --network "$STACK" -m 128m --restart unless-stopped \
    --read-only --tmpfs /tmp --cap-drop ALL --security-opt no-new-privileges \
    -e "FAIL_HEALTH=${FAIL_HEALTH:-false}" "$IMAGE:$new_version" >/dev/null

  if ! wait_until_healthy "$STACK-$new"; then
    say "$new_version is not healthy. Visitors stay on ${live:-nothing}"
    docker logs --tail 20 "$STACK-$new" || true
    docker rm -f "$STACK-$new" >/dev/null
    exit 1
  fi
  if ! switch_to "$new" "$live"; then
    docker rm -f "$STACK-$new" >/dev/null
    exit 1
  fi
  say "Live: $new_version ($new). ${live:-Nothing} is kept for rollback"
}

cmd_rollback() {
  live=$(live_colour)
  [ -n "$live" ] || { say "Nothing is deployed"; exit 1; }
  previous=$(other "$live")
  exists "$STACK-$previous" || { say "There is no earlier version to go back to"; exit 1; }
  wait_until_healthy "$STACK-$previous" || { say "The earlier version is not healthy. Nothing changed"; exit 1; }
  switch_to "$previous" "$live"
  say "Live: $(served_version) ($previous)"
}

cmd_status() {
  live=$(live_colour)
  [ -n "$live" ] || { say "Nothing is deployed"; return; }
  say "Live: $(served_version) ($live) at http://localhost:$PORT"
}

cmd_clean() {
  docker rm -f "$PROXY" "$STACK-blue" "$STACK-green" >/dev/null 2>&1 || true
  docker network rm "$STACK" >/dev/null 2>&1 || true
}

case ${1:-} in
  test|build|scan|deploy|rollback|status|clean) "cmd_$1" ;;
  *) sed -n '5,9s/^# \{0,1\}//p' "$0"; exit 2 ;;
esac
