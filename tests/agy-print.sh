#!/usr/bin/env bash
# A real mugen; a stand-in for the official CLI. No Google account,
# credentials, network, or chat. The fake may emit sensitive diagnostics:
# none should be forwarded by the one-prompt command.
set -eu
m=$1
d=$2
mkdir -p "$d"
cd "$d"
export HOME="$PWD" MUGEN_DIR="$PWD/no-chat" MUGEN_AGY="$PWD/agy"
export MUGEN_CLAUDE=/nonexistent MUGEN_CURL=/nonexistent MUGEN_WIRE=api
export MUGEN_GEMINI_KEY="$PWD/key with spaces"
export GOOGLE_GEMINI_BASE_URL=https://invalid.invalid AGY_ADC_AUTH=true
export GEMINI_API_KEY=ambient GOOGLE_API_KEY=other ANTHROPIC_API_KEY=other
export GOOGLE_APPLICATION_CREDENTIALS=other DBUS_SESSION_BUS_ADDRESS=other
cat > agy <<'STUB'
#!/bin/sh
set -eu
d=${0%/*}
echo called >> "$d/count"
test "$GEMINI_API_KEY" = fixture-only
test -z "${GOOGLE_GEMINI_BASE_URL+x}${AGY_ADC_AUTH+x}${GOOGLE_API_KEY+x}${ANTHROPIC_API_KEY+x}${GOOGLE_APPLICATION_CREDENTIALS+x}${DBUS_SESSION_BUS_ADDRESS+x}"
test "$HOME" = "$PWD/home"
test "$1 $2 $3 $4 $5 $6 $7" = "--input-format stream-json --output-format stream-json --agent mugen --model"
test "$9" = "--disable-slash-commands"
test "${10}" = "--settings"
test "$#" = 11
printf '%s' "${11}" | jq -e '.modelProvider == "gemini" and (.permissions.deny | index("command(*)") != null)' > /dev/null
jq -e '.mcpServers == {}' .agents/mcp_config.json > /dev/null
grep -qx 'inheritCustomizations: false' .agents/agents/mugen.md
grep -qx 'tools: \[send_message\]' .agents/agents/mugen.md
cat > "$d/in"
jq -es 'length == 1 and .[0].event == "user" and (.[0].message.content | length == 1 and .[0].type == "text")' "$d/in" > /dev/null
printf '%s\n' "$8" > "$d/model"
echo fixture-only >&2
cat "$d/events"
STUB
chmod 700 agy
reject() {
  if "$m" agy "$@" > out 2> err; then echo "unexpected success"; exit 1; fi
  test ! -s out && test -s err || exit 1
  if grep -q 'fixture-only' err; then exit 1; fi
}
reject -p x
printf 'fixture-only\n' > "$MUGEN_GEMINI_KEY"
chmod 644 "$MUGEN_GEMINI_KEY"
reject -p x
chmod 600 "$MUGEN_GEMINI_KEY"
printf ' \n' > "$MUGEN_GEMINI_KEY"
reject -p x
printf 'fixture-only\nother\n' > "$MUGEN_GEMINI_KEY"
reject -p x
printf 'fixture-only\n' > "$MUGEN_GEMINI_KEY"
reject --model not-gemini -p x
reject -p ''
reject -p a b
test ! -e count
printf '%s\n' '{"event":"init"}' '{"event":"result","result":{"status":"SUCCESS","response":"one\ntwo"}}' > events
"$m" agy -p '$(false) "quoted"' > out 2> err
test ! -s err
printf 'one\ntwo\n' | cmp - out
grep -qx gemini-4-carbon model
jq -e --arg prompt '$(false) "quoted"' '.message.content[0].text == $prompt' in > /dev/null
printf 'first\nsegunda línea\n' | "$m" agy --model gemini-4-neon -p > out
printf 'one\ntwo\n' | cmp - out
grep -qx gemini-4-neon model
jq -e '.message.content[0].text == "first\nsegunda línea\n"' in > /dev/null
# The two bytes of é straddle our read boundary.
printf '%065535d%s' 1 'éabc' > boundary
"$m" agy -p < boundary > out
jq -jr '.message.content[0].text' in | cmp - boundary
printf '%s\n' '{"event":"result","result":{"status":"ERROR","error":"Error 429, fixture-only"}}' > events
reject -p quota
test "$(wc -l < count)" -eq 4
test ! -e "$MUGEN_DIR"
echo 'PASS: agy -p'
