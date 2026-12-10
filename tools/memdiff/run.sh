#!/usr/bin/env bash
# The memory's step-for-step test: Memory.bend (bend/tests/MemDrive.bend)
# runs a stream (bend/tests/MemGen.bend, seed 1, 5000 steps) and must print,
# line for line, the trace recorded in tests/reference/memory/trace.K and
# leave the files listed with their hashes in tests/reference/memory/files.K
# (main/, tree/, and view.json but its "main" and "tree": how far an index
# is built). The recording is the TypeScript memory mugen ports, run on the
# same stream: it printed that trace and left those files, byte for byte.
#
#   tools/memdiff/run.sh
#
# In three segments, each a fresh process loading the directory the last one
# left (so jobs running are cut, as by a crash): steps [0, 2000), [2000,
# 3500), [3500, 5000). Inside a segment the memory also loads anew every 997
# steps. After each segment the trace and the files must be the recorded
# ones.
#
# REF is tests/reference/memory; MEMGEN and MEMDRIVE default to run/memgen
# and run/memdrive; MEMDIFF_DIR to run/memdiff.
set -euo pipefail

N=5000
SEED=1
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
REF=${REF:-$ROOT/tests/reference/memory}
MEMGEN=${MEMGEN:-$ROOT/run/memgen}
MEMDRIVE=${MEMDRIVE:-$ROOT/run/memdrive}
WORK=${MEMDIFF_DIR:-$ROOT/run/memdiff}
export TZ=UTC

rm -rf "$WORK"
mkdir -p "$WORK"
"$MEMGEN" "$SEED" "$N" "$WORK/s"

# each file of a directory and its sha256, view.json's but "main" and "tree"
manifest() {
  (
    cd "$1"
    find main tree -type f | LC_ALL=C sort | xargs sha256sum
    printf '%s  view.json\n' "$(jq -c 'del(.main, .tree)' view.json | sha256sum | cut -d' ' -f1)"
  )
}

# segment k: steps [from, to) on the one directory
seg() {
  local k=$1 from=$2 to=$3
  local t0=$SECONDS
  "$MEMDRIVE" "$WORK/d" "$WORK/s" "$from" "$to" > "$WORK/trace.$k" 2> "$WORK/trace.$k.err"
  if ! cmp -s "$REF/trace.$k" "$WORK/trace.$k"; then
    echo "memdiff: segment $k (steps $from-$to): the trace differs (< recorded, > mugen):" >&2
    diff "$REF/trace.$k" "$WORK/trace.$k" | head -20 >&2
    exit 1
  fi
  manifest "$WORK/d" > "$WORK/files.$k"
  if ! cmp -s "$REF/files.$k" "$WORK/files.$k"; then
    echo "memdiff: segment $k (steps $from-$to): the files differ (< recorded, > mugen):" >&2
    diff "$REF/files.$k" "$WORK/files.$k" | head -20 >&2
    exit 1
  fi
  echo "memdiff: segment $k, steps $from-$to: $(wc -l < "$WORK/trace.$k") trace lines equal, files equal ($((SECONDS - t0)) s)"
}

X1=$((N * 2 / 5))
X2=$((N * 7 / 10))
seg 1 0 "$X1"
seg 2 "$X1" "$X2"
seg 3 "$X2" "$N"
echo "memdiff: PASS, $N steps (seed $SEED)"
