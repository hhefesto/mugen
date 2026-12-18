#!/usr/bin/env bash
# The shell tool's own cgroup and memory cap (Tools.bend, tl.shell.script),
# against tests/reference/tools-cap.jsonl: a job in a scope of mugen.slice,
# at an OOM score of 500; one past MUGEN_SHELL_MEM killed alone, said so;
# the next one as ever; a command's own ${name} kept (systemd's scope
# would expand it: --expand-environment=no). Not a flake check: it needs systemd running the
# user's session, which the build sandbox has not (there the shell tool runs
# as before, which `goldens` checks). Run it from anywhere: tools/capcheck.sh
set -euo pipefail
cd "$(dirname "$0")/.."
tc=$(nix build --no-link --print-out-paths .#toolcheck)/bin/toolcheck
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
MUGEN_SHELL_MEM=200M "$tc" tests/reference/tools-cap.jsonl "$work" 2> /dev/null | tee "$work/result"
tail -1 "$work/result" | grep -q '^PASS: \([0-9]*\) / \1$'
