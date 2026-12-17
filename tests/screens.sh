#!/usr/bin/env bash
# Isolated interactive screens. No sign-in, real provider, user tmux or
# production data: even the web pane lives in this check's own server.
set -eu
: "${TMPDIR:?}" "${MUGEN:?}" "${FAKE_API:?}"
# Never point at a real session, even when run by hand.
TMPDIR=$(mktemp -d "$TMPDIR/screens.XXXXXXXX")
export HOME="$TMPDIR" MUGEN_DIR="$TMPDIR/.mugen" MUGEN_WIRE=api MUGEN_CURL="$TMPDIR/curl" MUGEN_SYNC=0
unset MUGEN_GEMINI_KEY SSH_CONNECTION SSH_TTY SSH_CLIENT MUGEN_COMPACTOR MUGEN_PICK MUGEN_FAKE MUGEN_FAKE_LOG
printf '#!%s\nexec %s %s "$@"\n' "$(command -v sh)" "$(command -v bun)" "$FAKE_API" > "$MUGEN_CURL"
chmod +x "$MUGEN_CURL"
export MUGEN_FAKE_CHAT="$TMPDIR/answers"
printf '%s\n' '[{"sleep":1.5},{}]' > "$MUGEN_FAKE_CHAT"
export TERM=xterm-256color SHELL="$(command -v bash)"
# /restart execs the mugen on PATH: this one.
export PATH="$(dirname "$MUGEN"):$PATH"
unset TMUX TMUX_PANE
t() { tmux -f /dev/null -S "$TMPDIR/test.sock" "$@"; }
pane() { t capture-pane -p -J -t "$1"; }
expect() {
  for i in {1..150}; do
    if pane "$1" | grep -Fq -- "$2"; then return; fi
    sleep .05
  done
  echo "expected $2 in $1" >&2; pane "$1" >&2; exit 1
}
typein() { t send-keys -t "$1" -l -- "$2"; }
line() { typein "$@"; t send-keys -t "$1" Enter; }
t new-session -d -x 140 -y 38 -s web "$MUGEN" serve
r() { tmux -f /dev/null -S "$TMPDIR/remote.sock" "$@"; }
trap 'r kill-server 2>/dev/null || :; t kill-server 2>/dev/null || :' EXIT
expect web 'summaries on'
pid=$(head -1 "$MUGEN_DIR/lock")
# Deliberately no working provider on the clients. Test both CLI paths.
export MUGEN_SERVER=required
t new-session -d -x 100 -y 28 -s phone env SSH_CONNECTION=test MUGEN_WIRE=cli MUGEN_CLAUDE=false "$MUGEN" attach
t new-session -d -x 125 -y 36 -s lan env SSH_CONNECTION=test MUGEN_WIRE=cli MUGEN_CLAUDE=false "$MUGEN"
t new-session -d -x 140 -y 36 -s desk "$MUGEN"
for p in phone lan desk; do expect "$p" 'attached to mugen'; done
typein phone 'private-phone-draft'
line lan /plan
for p in web desk phone lan; do
  expect "$p" 'plan mode:'
  if [ "$p" != phone ] && pane "$p" | grep -Fq 'private-phone-draft'; then exit 1; fi
done
expect phone 'private-phone-draft'
line web /auto
expect phone 'auto mode:'
# Same paste protocol the web UI uses. Keep a reply in flight while
# another client queues and retrieves a message and the phone drops.
printf '%s' 'from-web-console' | t load-buffer -b webmsg -
t paste-buffer -p -r -d -b webmsg -t web
t send-keys -t web Enter
expect lan from-web-console
line lan held-on-lan
expect desk held-on-lan
line desk /back
expect desk 'another screen'
line lan /back
expect lan 'taken back'
t kill-session -t phone
expect desk 'fake reply'
expect web 'fake reply'
t send-keys -t lan C-u
line lan /quit
ver=$("$MUGEN" --version)
line desk /version
expect desk "$ver"
expect web "$ver"
test "$pid" = "$(head -1 "$MUGEN_DIR/lock")"
t new-session -d -x 115 -y 36 -s again "$MUGEN" attach
expect again 'attached to mugen'
expect again from-web-console
expect again 'fake reply'
line again 'from-new-session'
expect web from-new-session
expect desk from-new-session
expect desk 'fake reply'
# The log, not the shell history: no unsent text, no duplicate turns.
if grep -rE 'private-phone-draft|held-on-lan' "$MUGEN_DIR/main"; then exit 1; fi
test "$(grep -rohF from-web-console "$MUGEN_DIR/main" | wc -l)" -eq 1
test "$(grep -rohF from-new-session "$MUGEN_DIR/main" | wc -l)" -eq 1
if t has-session -t lan 2>/dev/null; then exit 1; fi
test "$pid" = "$(head -1 "$MUGEN_DIR/lock")"
# The picker belongs to this screen, the selection to every screen.
line desk /compactor
expect desk 'Choose a summary model'
if pane again | grep -Fq 'Choose a summary model'; then exit 1; fi
t send-keys -t desk 8
expect again 'summaries on sonnet-5.5'
expect web 'summaries on sonnet-5.5'
line again '/compactor gemini-3.1-flash-lite'
expect desk 'summaries unchanged:'
line desk '/model haiku-5.5'
expect web 'the chat now runs on haiku-5.5'
expect desk 'summaries on sonnet-5.5'
# /restart from an attached screen: the owner execs mugen serve again (in
# its own pane, same pid); every attached screen reattaches by itself.
line desk /restart
expect again "lost mugen's server"
for p in again desk; do
  for i in {1..200}; do
    if ! pane "$p" | grep -Fq "lost mugen's server" && pane "$p" | grep -Fq 'attached to mugen'; then break; fi
    sleep .05
  done
  expect "$p" 'attached to mugen'
  if pane "$p" | grep -Fq "lost mugen's server"; then pane "$p" >&2; exit 1; fi
  # the server that answers now says its version, under the screen's last
  # "attached to mugen" (so after this reattach, not from the first attach)
  said=0
  for i in {1..150}; do
    if pane "$p" | tac | sed '/attached to mugen/q' | grep -Fq -- "$("$MUGEN" --version)"; then said=1; break; fi
    sleep .05
  done
  test "$said" = 1 || { echo "expected the version after the reattach in $p" >&2; pane "$p" >&2; exit 1; }
done
test "$pid" = "$(head -1 "$MUGEN_DIR/lock")"
expect again 'summaries on sonnet-5.5'
line again '/summaries auto'
expect web 'summaries now follow'
expect desk 'summaries on haiku-5.5'
line again 'after-restart'
expect web after-restart
expect desk after-restart
test "$(grep -rohF after-restart "$MUGEN_DIR/main" | wc -l)" -eq 1
# Olimpo: the command comes from a different tmux server. Both have a
# %0. A fake ns alias asks on its tty without echo; no sudo is invoked.
# Never put the dummy input into a pane unless the prompt is visible.
printf '%s\n' "alias ns='echo fake-sudo-prompt; read -rs key; test -n \"\$key\" && echo accepted-tty-input'" > "$HOME/.bashrc"
r new-session -d -x 125 -y 36 -s sender "$MUGEN" attach
remote_expect() {
  local i
  for i in {1..150}; do
    if r capture-pane -p -t sender | grep -Fq -- "$1"; then return; fi
    sleep .05
  done
  echo "missing on sender: $1" >&2
  r capture-pane -p -t sender >&2; pane web >&2; exit 1
}
remote_expect 'attached to mugen'
r send-keys -t sender '!ns' Enter
remote_expect fake-sudo-prompt
test "$(r display-message -p -t sender '#{window_name}')" = '!ns'
test "$(t list-windows -t web | wc -l)" -eq 1
test ! -e "$MUGEN_DIR/run/term.json"
r send-keys -t sender fake-tty-only-123 Enter
remote_expect '[exit 0]'
r send-keys -t sender Enter
remote_expect 'attached to mugen'
expect desk 'accepted-tty-input'
if grep -rF fake-tty-only-123 "$MUGEN_DIR"; then exit 1; fi
# Same server, different screen. No fallback to the web pane even if
# the sender has no tmux metadata.
t new-session -d -x 120 -y 36 -s bare env -u TMUX -u TMUX_PANE "$MUGEN" attach
expect bare 'attached to mugen'
line bare '!ns'
expect bare 'no reachable tmux pane'
test "$(t list-windows -t web | wc -l)" -eq 1
test ! -e "$MUGEN_DIR/run/term.json"
# A web command still belongs to the web socket and can be discovered
# through term.json. Finish it on its own terminal.
line web '!ns'
# The old transcript already contains fake-sudo-prompt. Wait until the
# owner announces an actual new window, not a match in scrollback.
expect desk 'window web:'
test -s "$MUGEN_DIR/run/term.json"
test "$(t display-message -p -t web '#{window_name}')" = '!ns'
expect web 'fake-sudo-prompt'
t send-keys -t web fake-web-only-123 Enter
expect web '[exit 0]'
t send-keys -t web Enter
expect web 'summaries on haiku-5.5'
if grep -rF fake-web-only-123 "$MUGEN_DIR"; then exit 1; fi
echo "PASS: independent screens, owner, detach, reconnect, restart and password windows"
