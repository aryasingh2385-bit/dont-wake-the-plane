#!/usr/bin/env bash
# Runs every offline check. Needs `luaurun` (tests are plain Luau with readfile/loadstring) and python3.
set -euo pipefail
cd "$(dirname "$0")/.."
LUAU=${LUAU:-luaurun}
[ -f build/api/api.luau ] || python3 tools/gen_api.py
FILES=$(find src -name '*.luau' | sort)
echo "== unit tests";    $LUAU tests/run.luau .
echo "== compile";       $LUAU tests/compile.luau $FILES
echo "== server smoke";  $LUAU tests/smoke_server.luau . $FILES | grep -E "checks|problems|errors|Warnings|pressed|world built"
echo "== client smoke";  $LUAU tests/smoke_client.luau . $FILES | grep -E "checks|problems|errors|Warnings|pressed|world built"
