#!/bin/sh
# Proves the deployment with real containers: visitors see no errors during a
# release, a broken release never reaches them, and rollback works.
set -eu
cd "$(dirname "$0")/.."
export STACK=cicd-demo-test PORT=8089 MSYS_NO_PATHCONV=1
FAILS=$(mktemp)
cleanup() { kill "${VISITOR:-}" 2>/dev/null || true; ./pipeline.sh clean; rm -f "$FAILS"; }
trap cleanup EXIT

serves() {
  got=$(docker exec $STACK-proxy wget -qO- http://127.0.0.1/version)
  case $got in *"\"$1\""*) echo "ok: $2" ;; *) echo "FAILED: $2 (got $got)"; exit 1 ;; esac
}

./pipeline.sh clean
VERSION=one ./pipeline.sh build >/dev/null 2>&1
VERSION=two ./pipeline.sh build >/dev/null 2>&1

VERSION=one ./pipeline.sh deploy
serves one "first version is live"

# A visitor who never stops asking, inside the proxy container.
docker exec $STACK-proxy sh -c 'n=0; while [ ! -e /tmp/stop ]; do
  wget -qO- -T 3 http://127.0.0.1/version >/dev/null 2>&1 || echo failed; n=$((n+1)); done; echo "requests $n"' >"$FAILS" &
VISITOR=$!

VERSION=two ./pipeline.sh deploy
serves two "second version is live"

if VERSION=one FAIL_HEALTH=true ./pipeline.sh deploy; then echo "FAILED: broken release was accepted"; exit 1; fi
serves two "broken release was refused, visitors stayed on the second version"

VERSION=one ./pipeline.sh deploy
serves one "another release still works after a refused one"
./pipeline.sh rollback
serves two "rollback returned to the second version"

docker exec $STACK-proxy touch /tmp/stop
wait "$VISITOR"
if grep -q failed "$FAILS"; then echo "FAILED: visitors saw errors: $(grep -c failed "$FAILS")"; exit 1; fi
echo "ok: no failed visitor requests ($(cat "$FAILS"))"
