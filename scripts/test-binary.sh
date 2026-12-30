#!/usr/bin/env bash
# Render every built-in example with a compiled binary and compare it with the
# render from source.
#
#   bash scripts/test-binary.sh ./chartjs2img
#
# The binary is compiled ahead of time (experimental in Bun), so "it starts"
# is not enough. Every PNG and JPEG must be byte-identical to the one that
# `bun run src/index.ts examples` writes on the same machine, and the HTTP
# server must answer.
set -euo pipefail
BIN=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
cd "$(dirname "$0")/.."
WORK=$(mktemp -d "${TMPDIR:-/tmp}/chartjs2img-binary.XXXXXX")
SERVER_PID=""
cleanup() {
  if [ -n "$SERVER_PID" ]; then kill "$SERVER_PID" 2>/dev/null || true; fi
  rm -rf "$WORK"
}
trap cleanup EXIT
FAILED=0

"$BIN" --version

for format in png jpeg; do
  "$BIN" examples -f "$format" -o "$WORK/bin-$format" > /dev/null
  bun run src/index.ts examples -f "$format" -o "$WORK/src-$format" > /dev/null
  COUNT=0
  for f in "$WORK/src-$format"/*; do
    COUNT=$((COUNT + 1))
    cmp -s "$f" "$WORK/bin-$format/$(basename "$f")" || { echo "DIFF $format $(basename "$f")"; FAILED=1; }
  done
  echo "$format: $COUNT files compared"
  [ "$COUNT" -ge 70 ] || { echo "too few files"; FAILED=1; }
done

PORT=${CHARTJS2IMG_TEST_PORT:-18423}
"$BIN" serve --port "$PORT" > "$WORK/serve.log" 2>&1 &
SERVER_PID=$!
for _ in $(seq 50); do curl -sf "http://127.0.0.1:$PORT/health" > /dev/null && break; sleep 0.2; done
curl -sf -X POST "http://127.0.0.1:$PORT/render" -H 'Content-Type: application/json' \
  -d '{"chart":{"type":"bar","data":{"labels":["a","b"],"datasets":[{"data":[1,2]}]}}}' -o "$WORK/serve.png" \
  || { echo "FAIL: serve"; cat "$WORK/serve.log"; FAILED=1; }
[ "$(head -c 4 "$WORK/serve.png" | tail -c 3)" = "PNG" ] || { echo "FAIL: serve did not return a PNG"; FAILED=1; }

[ "$FAILED" = 0 ] && echo "OK"
exit "$FAILED"
