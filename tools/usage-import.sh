#!/usr/bin/env bash
# usage-import: the requests mugen's calls made before mugen kept them
# (bend/Usage.bend, from 0.35.0), from Claude Code's own transcripts, into
# $MUGEN_DIR/run/usage/DAY.cc.jsonl, for /cache. `nix run .#usage-import`.
#
# A thin driver: it lists the transcripts of mugen's work dirs (the oldest
# first), has jq take the few fields of each line (tools/usage-import.jq),
# as many jq at once as there are cores, and hands the fields' files to
# usageimport (bend/tools/UsageImport.bend), which does the rest. It reads
# the transcripts only, and writes only the DAY.cc.jsonl files (each day
# anew, but one an earlier import left larger, its transcripts deleted
# since, stays; so it can be run again at any time).
#
#   MUGEN_DIR (~/.mugen), MUGEN_WORK ($MUGEN_DIR/work), CLAUDE_CONFIG_DIR
#   (~/.claude); USAGEIMPORT: usageimport; USAGE_JQ: the jq program.
set -euo pipefail

dir=${MUGEN_DIR:-$HOME/.mugen}
work=${MUGEN_WORK:-$dir/work}
projects=${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects
here=$(dirname "$(readlink -f "$0")")
jqf=${USAGE_JQ:-$here/usage-import.jq}
bin=${USAGEIMPORT:-usageimport}

# Claude Code names a project by its directory, every character that is no
# letter or digit a dash
pre=$(printf %s "$work/" | sed 's/[^A-Za-z0-9]/-/g')

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

find "$projects" -mindepth 2 -maxdepth 2 -name '*.jsonl' -path "$projects/$pre*" -printf '%T@\t%p\n' | sort -n | cut -f2- > "$tmp/files"
n=$(wc -l < "$tmp/files")
if [ "$n" -eq 0 ]; then
  echo "usage-import: no transcript of mugen's calls under $projects/$pre*" >&2
  exit 1
fi
echo "usage-import: $n transcripts under $projects/$pre*, from $(date -r "$(head -1 "$tmp/files")" '+%Y-%m-%d %H:%M') to $(date -r "$(tail -1 "$tmp/files")" '+%Y-%m-%d %H:%M')" >&2

split -l 400 -d -a 5 "$tmp/files" "$tmp/part."
export jqf pre
# (a jq a transcript: one that ends in a line cut short, as a transcript
# being written does, would have it joined to the next one's first line)
find "$tmp" -name 'part.*' | sort | xargs -P "$(nproc)" -I{} sh -c 'while IFS= read -r f; do jq -R -r --arg pre "$pre" -f "$jqf" "$f"; done < "$1" > "$1.tsv" 2> "$1.err" || true' sh {}
if cat "$tmp"/part.*.err | grep -q .; then
  echo "usage-import: jq could not read some lines (skipped): $(cat "$tmp"/part.*.err | head -3)" >&2
fi

find "$tmp" -name 'part.*.tsv' | sort | xargs "$bin" "$dir/run/usage"
