#!/usr/bin/env bash
# usage-import's check: the transcripts of tests/usage-import/projects (a
# turn of two prompts, with a message of two blocks, tool results, an
# output of Claude Code's own and a line cut short; a summary; a goal's
# check; an agent's) read into day files, three times (the second import writes
# them anew: no request twice; the third, a transcript gone, leaves its day
# as it was), and compared with `expect`. The dates are
# read in UTC.
#
#   USAGE_IMPORT: the program (usage-import); $1: a directory to work in
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
w=$1
rm -rf "$w"
mkdir -p "$w/claude"
cp -r "$here/projects" "$w/claude/projects"
chmod -R u+w "$w/claude"
# the oldest first, as the transcripts' times say
touch -d '2026-12-06 20:02:00 UTC' "$w/claude/projects/-w-main/aaaaaaaa-0000.jsonl"
touch -d '2026-12-06 20:11:00 UTC' "$w/claude/projects/-w-main/bbbbbbbb-0000.jsonl"
touch -d '2026-12-07 06:31:30 UTC' "$w/claude/projects/-w-main/cccccccc-0000.jsonl"
touch -d '2026-12-07 06:32:30 UTC' "$w/claude/projects/-w-RoughJay/dddddddd-0000.jsonl"
export TZ=UTC MUGEN_DIR="$w/d" MUGEN_WORK=/w CLAUDE_CONFIG_DIR="$w/claude"
for i in 1 2; do
  "${USAGE_IMPORT:-usage-import}" > "$w/said.$i" 2> "$w/err.$i"
done
grep -q '6 requests read; 2 days written' "$w/said.2"
# a transcript gone since, as Claude Code deletes them after 30 days: its
# day stays as the import before left it
rm "$w/claude/projects/-w-main/bbbbbbbb-0000.jsonl"
"${USAGE_IMPORT:-usage-import}" > "$w/said.3" 2> "$w/err.3"
grep -q '5 requests read; 1 days written.*; 1 days left' "$w/said.3"
(cd "$w/d/run/usage" && for f in *; do echo "== $f"; cat "$f"; done) > "$w/out"
diff -u "$here/expect" "$w/out"
echo "PASS: usage-import"
