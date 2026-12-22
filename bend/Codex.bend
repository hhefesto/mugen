
import Base
import ./Text.bend as T
import ./Json.bend as J
import ./Agy.bend as Y
import ./Restrict.bend as Rx

# Codex: the calls on OpenAI's Codex CLI (codex), for OpenAI's models (the
# user, 12-11: "add integration for openai models into mugen. I want to
# test the new Astra within mugen with codex. Use the equivalent to `claude
# -p` for `codex`": `codex exec`). A call on an OpenAI model (`/model
# gpt-6.3-astra`: Api.bend ap.cfg.for) runs on codex with codex's own
# sign-in (`codex login`, a ChatGPT plan: ~/.codex/auth.json; no API key of
# the environment's is passed on), whatever the chat's wire. Code.bend runs
# it as it runs Claude Code and agy: one process a call, its events on
# stdout, a JSON a line (`--json`), our tools through the same MCP relay.
# What differs is here:
#
# - codex's arguments (cx.args): the model, its effort (codex has mugen's
#   own, low to max) and speed (fast: the priority service tier); the
#   system prompt as its instructions (model_instructions_file); a
#   read-only sandbox and no approval asked (nothing of codex's own writes
#   or runs: its shell, its apps, plugins, agents, images, browser, memories
#   and hooks are off, apply_patch is refused by the sandbox), none of the
#   user's config (--ignore-user-config, --ignore-rules, no project doc);
#   our MCP server, its tools approved, with no time limit of codex's (a
#   tool runs as long as it does); web search live when the call searches.
#   What codex still adds of its own, each the same from call to call: its
#   skills' list, its agents' role, and ~/.codex/AGENTS.md if there is one.
# - the message: `codex exec` takes one prompt, on stdin, and no other
#   while it runs. The call's message is its file (cx.sh reads it); a
#   message the hub sends later is never taken, so it goes again as the
#   next turn, as any message a call did not take does (Agent.bend).
# - the prompt cache (the user, 12-11: "you should also be able to show
#   cache hit and adjust for that"). OpenAI caches a prompt's prefix by
#   itself, and codex asks with its thread's id as the cache's key: a new
#   thread a call (`codex exec`'s way) reads little from the cache (seen,
#   12-11: of 14,107 tokens with the same 13,952 first, six calls in a row
#   read 0, 3,968, 13,952, 3,072, 3,072, 3,072), the same thread nearly all
#   (17,024 of 18,241, four in a row; with a view of 116,594 tokens,
#   111,232, where a thread of its own read 3,072 to 8,064 of 119,370). So
#   a call runs in a thread kept for it (cx.sh, a seed): a session made
#   once, by a first message of one line, kept as codex wrote it (its
#   rollout file, copied under run/codex); each call puts that file back
#   and resumes it (`codex exec resume ID`), so it starts from the same
#   short history with the same key, and reads the instructions and the
#   view's unchanged part from the cache. A seed is made for what it was
#   made with (codex's version, the model, its effort and speed, the system
#   prompt: another of them, another seed, the old one kept). codex lets
#   one process write a thread at a time ("already has an active writer"),
#   so the chat's turns have one thread (run/codex/main: they come one
#   after another) and the calls of one turn (the summaries, a goal's
#   check), which run side by side, share cx.slots() of them
#   (run/codex/once.N: each takes the first free, by flock, so the first
#   ones stay warm; none free, or no flock: a thread of its own). An
#   agent's call is a thread of its own (--ephemeral): its requests after
#   the first read the cache as any thread's do. A resume that fails
#   before its turn starts (a codex that no longer takes the file put
#   back) is run again as a thread of its own.
# - codex's events read as Claude Code's (cx.feed), so Agent.bend reads one
#   stream: a turn started, the message taken (Agy.bend ay.taken); an
#   answer, an output; its thoughts' summary, a thinking block; its own web
#   search, a call and its result (our tools are logged as they are
#   served); the turn's end, a result: its usage as Claude Code's (codex's
#   input counts what the cache gave, cached_input_tokens, and what was
#   written to it: both are taken off, so /cache and the line after a turn
#   show the hit as they do Claude's), a failure with the API's words and
#   status. The usage is the turn's, all its requests together.
#
# Every def is prefixed `cx.` (a program's defs share one namespace).

# an OpenAI model's label (gpt-6.3-astra and the like, or codex's own)
def cx.is(+label: String) -> Bool:
  Bool.or(String.starts_with(label, "gpt-"), String.starts_with(label, "codex-"))

# Arguments -----------------------------------------------------------------

def cx.opt(b: Bool, xs: List<&2, String>) -> List<&2, String>:
  match b:
    case True{}:
      xs
    case False{}:
      []

# a string as TOML takes it (a JSON string is a TOML basic string)
def cx.str(+s: String) -> String:
  J.js.write(J.JStr{s})

# a setting of this run only (-c key=value: the value TOML's)
def cx.set(+k: String, +v: String) -> List<&2, String>:
  ["-c", k ++ "=" ++ v]

# codex's environment, as env makes it: no API key nor token of the
# environment's (its own sign-in only, as Claude Code's calls use the plan's)
def cx.env() -> List<&2, String>:
  ["-u", "OPENAI_API_KEY", "-u", "CODEX_API_KEY", "-u", "CODEX_ACCESS_TOKEN", "-u", "OPENAI_BASE_URL"]

# codex's own features a call runs without: its commands and files (ours
# run through MCP), its apps, plugins, goals, images, browser, computer
# use, sleep, tool suggestions, hooks, memories, its agents, its own
# messages to the user, and the app's
def cx.off() -> List<&2, String>:
  ["shell_tool", "unified_exec", "apps", "plugins", "goals", "image_generation", "browser_use", "browser_use_external", "computer_use", "view_image",
   "sleep_tool", "tool_suggest", "hooks", "memories", "multi_agent", "defer_async_user_messaging", "pets", "in_app_browser", "in_app_chat", "in_app_local_automation"]

def cx.offs(fs: List<&2, String>) -> List<&2, String>:
  match fs:
    case []:
      []
    case f <> t:
      "--disable" <> f <> cx.offs(t)

# what codex puts in the prompt by itself, and may be told not to: the
# work dir and date, the sandbox's rules, the apps', its modes'
def cx.plain() -> List<&2, String>:
  List.concat(&2, String, [cx.set("include_environment_context", "false"), cx.set("include_permissions_instructions", "false"),
    cx.set("include_apps_instructions", "false"), cx.set("include_collaboration_mode_instructions", "false")])

# our MCP server, as codex starts it: the relay (Code.bend makes its sh's
# arguments; none: a call with no tools), every tool approved (codex asks
# no one), a day for a tool to answer and two minutes to start
def cx.mcp(args: List<&2, J.Json>) -> List<&2, String>:
  match args:
    case []:
      []
    case a <> t:
      List.concat(&2, String, [cx.set("mcp_servers.mugen.command", cx.str("sh")), cx.set("mcp_servers.mugen.args", J.js.write(J.JArr{a <> t})),
        cx.set("mcp_servers.mugen.default_tools_approval_mode", cx.str("approve")), cx.set("mcp_servers.mugen.tool_timeout_sec", "86400"),
        cx.set("mcp_servers.mugen.startup_timeout_sec", "120")])

# what a seed is made for, besides codex's version and the system prompt
# (cx.sh adds both): the model, its effort and speed, whether it searches
def cx.tag(+model: String, +effort: String, fast: Bool, search: Bool) -> String:
  model ++ ":" ++ effort ++ ":" ++ Bool.pick(String, fast, "fast", "slow") ++ ":" ++ Bool.pick(String, search, "search", "plain")

# the first message of the chat's thread (the seed's): one line, answered ok
def cx.seed.text() -> String:
  "(mugen: this first message only opens the thread, so that its prompt cache stays warm from call to call. Reply with exactly: ok)"

# the threads the calls of one turn share (the summaries run eight at once
# on a CLI, Main.bend MUGEN_JOBS)
def cx.slots() -> Nat:
  8n

# The wrapper ($0 the message's file, "" stdin as it is; $1 the seeds' dir,
# "" a thread of its own; $2 the seed's tag; $3 the system prompt's file;
# $4 our MCP answers' file, "" none; $5 how many threads to choose from, 0
# the chat's own; then codex, `exec`, its arguments and `-`). With no
# seeds' dir: codex exec --ephemeral. With one: the thread's lock taken
# (fd 9, held while the call lives: the chat's is waited for, of the others
# the first free is taken); the seed made if none is kept for this key
# (codex's version, the tag, the system prompt: the same arguments, the
# seed's one line, a session codex keeps; its rollout file copied; our MCP
# answers to it dropped, so the call's own relay starts clean); then its
# rollout file put back and resumed with the message (stdin kept in a
# file, to send it again). A resume that ended badly before its turn
# started, a seed that can't be made or put back, no thread free: a thread
# of its own.
def cx.sh() -> String:
  T.tx.join(["p=$0 d=$1 g=$2 s=$3 m=$4 n=$5", "shift 5", "prog=$1", "shift 2",
    "if [ -n \"$p\" ]; then exec < \"$p\" || exit 2; fi",
    "if [ -z \"$d\" ]; then exec \"$prog\" exec --ephemeral \"$@\"; fi",
    "mkdir -p \"$d\"",
    "if [ \"$n\" -gt 0 ]; then",
    "  i=0",
    "  while [ \"$i\" -lt \"$n\" ]; do",
    "    exec 9> \"$d/once.$i.lock\"",
    "    if flock -n 9 2> /dev/null; then break; fi",
    "    i=$((i + 1))",
    "  done",
    "  if [ \"$i\" -ge \"$n\" ]; then exec 9>&-; exec \"$prog\" exec --ephemeral \"$@\"; fi",
    "  d=$d/once.$i",
    "else",
    "  exec 9> \"$d/main.lock\"",
    "  flock 9 2> /dev/null",
    "  d=$d/main",
    "fi",
    "k=$( { \"$prog\" --version; printf '%s\\n' \"$g\"; cat \"$s\"; } 2> /dev/null | cksum | tr ' ' '-' )",
    "d=$d/$k",
    "if [ ! -s \"$d/rollout\" ] || [ ! -s \"$d/id\" ] || [ ! -s \"$d/path\" ]; then",
    "  mkdir -p \"$d\"",
    "  id=$(printf '%s' '" ++ cx.seed.text() ++ "' | \"$prog\" exec \"$@\" 2> /dev/null | sed -n 's/.*\"type\":\"thread.started\",\"thread_id\":\"\\([^\"]*\\)\".*/\\1/p' | head -n 1)",
    "  f=",
    "  if [ -n \"$id\" ]; then f=$(ls \"${CODEX_HOME:-$HOME/.codex}\"/sessions/*/*/*/rollout-*\"$id\".jsonl 2> /dev/null | head -n 1); fi",
    "  if [ -n \"$f\" ] && cp \"$f\" \"$d/rollout\"; then printf '%s\\n' \"$id\" > \"$d/id\"; printf '%s\\n' \"$f\" > \"$d/path\"; fi",
    "  if [ -n \"$m\" ]; then : > \"$m\"; fi",
    "fi",
    "if [ -s \"$d/rollout\" ] && [ -s \"$d/id\" ] && [ -s \"$d/path\" ]; then",
    "  f=$(cat \"$d/path\")",
    "  if mkdir -p \"$(dirname \"$f\")\" && cp \"$d/rollout\" \"$f\"; then",
    "    if [ -z \"$p\" ]; then p=$d/prompt; cat > \"$p\"; exec < \"$p\"; fi",
    "    rm -f \"$d/status\"",
    "    { \"$prog\" exec resume \"$(cat \"$d/id\")\" \"$@\"; echo $? > \"$d/status\"; } | tee \"$d/out\"",
    "    st=$(cat \"$d/status\" 2> /dev/null)",
    "    if [ \"$st\" = 0 ] || grep -q '\"type\":\"turn.started\"' \"$d/out\"; then exit \"${st:-1}\"; fi",
    "    exec < \"$p\"",
    "    if [ -n \"$m\" ]; then : > \"$m\"; fi",
    "  fi",
    "fi",
    "exec \"$prog\" exec --ephemeral \"$@\""], "\n") ++ "\n"

# A call's arguments to env: codex's environment, the wrapper (prompt: the
# message's file, "" stdin; seed: the seeds' dir, "" none; slots: how many
# threads to choose from, 0 the chat's own; sys: the system
# prompt's file; out: our MCP answers' file, "" none), codex (prog), exec,
# JSON events, none of the user's config, the model, the sandbox and no
# approvals, the instructions, a plain prompt, web search or not, the
# thoughts summarized (think) or none, the effort ("" the model's own), the speed, codex's
# own features off, our MCP server (relay: its sh's arguments, [] none),
# the prompt on stdin
def cx.args(+prog: String, +prompt: String, +seed: String, slots: Nat, +sys: String, +out: String, +model: String, +effort: String, +fast: Bool, +search: Bool, think: Bool, relay: List<&2, J.Json>) -> List<&2, String>:
  List.concat(&2, String, [cx.env(), ["sh", "-c", cx.sh(), prompt, seed, cx.tag(model, effort, fast, search), sys, out, Nat.show(slots)],
    [prog, "exec", "--json", "--skip-git-repo-check", "--ignore-user-config", "--ignore-rules", "-m", model],
    cx.set("sandbox_mode", cx.str("read-only")), cx.set("approval_policy", cx.str("never")), cx.set("project_doc_max_bytes", "0"),
    cx.set("model_instructions_file", cx.str(sys)), cx.plain(),
    cx.set("web_search", cx.str(Bool.pick(String, search, "live", "disabled"))), cx.set("model_reasoning_summary", cx.str(Bool.pick(String, think, "auto", "none"))),
    cx.opt(Bool.not(String.is_empty(effort)), cx.set("model_reasoning_effort", cx.str(effort))),
    cx.opt(fast, cx.set("service_tier", cx.str("priority"))),
    cx.offs(cx.off()), cx.mcp(relay), ["-"]])

# Messages ----------------------------------------------------------------------

# an image's place in a prompt (codex exec takes a prompt's text on stdin)
def cx.image() -> String:
  "(an image, which mugen can't pass to codex)"

# the prompt: the message's texts, a blank line between
def cx.prompt(ts: List<&2, String>) -> String:
  T.tx.join(ts, "\n\n")

# Events --------------------------------------------------------------------------

# What a run's lines are read with: the thread's id, a newline, the last
# answer's text (the result's own)
def cx.st(+id: String, +text: String) -> String:
  id ++ "\n" ++ text

def cx.st.id(+st: String) -> String:
  Maybe.default(&2, String, List.get(&2, String, String.lines(st), 0n), "")

def cx.st.text(+st: String) -> String:
  String.drop(st, Nat.add(String.length(cx.st.id(st)), 1n))

# codex's usage as Claude Code's: its input counts what the cache gave and
# what was written to it, so what was sent anew is the rest
def cx.usage(+u: J.Json) -> J.Json:
  +read = Y.ay.n(u, "cached_input_tokens")
  +made = Y.ay.n(u, "cache_write_input_tokens")
  J.JObj{[J.JKv{"input_tokens", J.js.nat(Nat.sub(Nat.sub(Y.ay.n(u, "input_tokens"), read), made))}, J.JKv{"cache_read_input_tokens", J.js.nat(read)},
    J.JKv{"cache_creation_input_tokens", J.js.nat(made)}, J.JKv{"output_tokens", J.js.nat(Y.ay.n(u, "output_tokens"))}]}

# a turn's end as Claude Code's result: its thread the session, its last
# answer (or why it failed, with the API's status), its usage
def cx.result(+ok: Bool, +id: String, +text: String, +status: Nat, +u: J.Json) -> String:
  J.js.write(J.JObj{[J.JKv{"type", J.JStr{"result"}}, J.JKv{"subtype", J.JStr{Bool.pick(String, ok, "success", "error")}}, J.JKv{"is_error", J.JBool{Bool.not(ok)}},
    J.JKv{"result", J.JStr{text}}, J.JKv{"api_error_status", J.js.nat(status)}, J.JKv{"session_id", J.JStr{id}}, J.JKv{"usage", cx.usage(u)}]})

def cx.kvs(m: Maybe<&2, J.Json>) -> Maybe<&2, List<&2, J.JKv>>:
  match m:
    case Some{J.JObj{kvs}}:
      Some{kvs}
    case _:
      None{}

# a failure's words: the API's, when codex says its error whole (a JSON
# with the error's message), else codex's
def cx.why(+m: String) -> String:
  +w = Y.ay.s(Y.ay.obj(Maybe.default(&2, J.Json, J.js.read(m), J.JNull{}), "error"), "message")
  +e = Y.ay.obj(Maybe.default(&2, J.Json, J.js.read(m), J.JNull{}), "error")
  +cap = String.eq(Y.ay.s(e, "type"), "usage_limit_reached") || String.eq(Y.ay.s(e, "code"), "usage_limit_reached")
  Bool.pick(String, cap, "usage_limit_reached: ", "") ++ Bool.pick(String, String.is_empty(w), m, w)

# its HTTP status: the API's error's, else 401 for words of no sign-in (0
# none: codex's own words, a usage limit's too, are shown as they are)
def cx.code(+m: String) -> Nat:
  +n = Y.ay.n(Maybe.default(&2, J.Json, J.js.read(m), J.JNull{}), "status")
  +l = String.to_lower(m)
  Bool.pick(Nat, Nat.is_gt(n, 0n), n,
    Bool.pick(Nat, Bool.or(String.contains(l, "not logged in"), Bool.or(String.contains(l, "unauthorized"), String.contains(l, "401 "))), 401n, 0n))

# its thoughts' summary, as Claude Code's thinking block (none if blank)
def cx.thought(+id: String, +text: String) -> List<&2, String>:
  Bool.pick(List<&2, String>, String.is_empty(T.tx.trim(text)), [],
    [Y.ay.out(id, [J.JObj{[J.JKv{"type", J.JStr{"thinking"}}, J.JKv{"thinking", J.JStr{text}}]}])])

# what a search found, a line each: its title, and its address if it has one
def cx.found(+r: J.Json) -> String:
  +u = Y.ay.s(r, "url")
  Y.ay.s(r, "title") ++ Bool.pick(String, String.is_empty(u), "", " " ++ u)

def cx.founds(rs: List<&2, J.Json>) -> List<&2, String>:
  match rs:
    case []:
      []
    case r <> t:
      cx.found(r) <> cx.founds(t)

# (the first ten; none said: that it searched)
def cx.found.text(+it: J.Json) -> String:
  +ls = cx.founds(List.take(&2, J.Json, J.js.arr(it, "results"), 10n))
  Bool.pick(String, List.is_empty(&2, String, ls), "(codex searched the web)", T.tx.join(ls, "\n"))

# codex's own web search, done: its call (the query, or the page opened)
# and its result (what it found: the titles and addresses codex says)
def cx.search(+id: String, +it: J.Json) -> List<&2, String>:
  [Y.ay.out(id, [J.JObj{[J.JKv{"type", J.JStr{"tool_use"}}, J.JKv{"id", J.JStr{id}}, J.JKv{"name", J.JStr{"web_search"}},
     J.JKv{"input", J.JObj{[J.JKv{"query", J.JStr{Y.ay.s(it, "query")}}]}}]}]),
   Y.ay.in([J.JObj{[J.JKv{"type", J.JStr{"tool_result"}}, J.JKv{"tool_use_id", J.JStr{id}}, J.JKv{"content", J.JStr{cx.found.text(it)}}, J.JKv{"is_error", J.JBool{False{}}}]}], "")]

# the state after an answer: its text the last (a blank one changes nothing)
def cx.st.said(+st: String, +text: String) -> String:
  Bool.pick(String, String.is_empty(T.tx.trim(text)), st, cx.st(cx.st.id(st), text))

# an item done (k: 1 an answer, 2 thoughts, 3 a web search, 0 else: our
# tools' calls, logged as they are served, and codex's notices)
def cx.item.of(k: Nat, +id: String, +it: J.Json, +st: String) -> Y.ay.Fed:
  match k:
    case 1n:
      Y.ay.Fed{Y.ay.said(id, Y.ay.s(it, "text")), cx.st.said(st, Y.ay.s(it, "text"))}
    case 2n:
      Y.ay.Fed{cx.thought(id, Y.ay.s(it, "text")), st}
    case 3n:
      Y.ay.Fed{cx.search(id, it), st}
    case _:
      Y.ay.Fed{[], st}

def cx.item(+it: J.Json, +st: String) -> Y.ay.Fed:
  +ty = Y.ay.s(it, "type")
  +k = Bool.pick(Nat, String.eq(ty, "agent_message"), 1n, Bool.pick(Nat, String.eq(ty, "reasoning"), 2n, Bool.pick(Nat, String.eq(ty, "web_search"), 3n, 0n)))
  cx.item.of(k, cx.st.id(st) ++ "/" ++ Y.ay.s(it, "id"), it, st)

# a failed turn's result, with its restriction if codex's words say one
# (Restrict.bend rx.codex: a content filter, an answer cut by length; the
# model is the call's, Agent.bend's reading fills it in)
def cx.result.rx(+line: String, m: Maybe<&2, Rx.rx.R>) -> String:
  match m:
    case Some{r}:
      J.js.write(J.JObj{List.append(&2, J.JKv, Maybe.default(&2, List<&2, J.JKv>, cx.kvs(J.js.read(line)), []), [J.JKv{"restricted", Rx.rx.json(r)}])})
    case None{}:
      line

# a turn that failed: a result with why
def cx.failed(+j: J.Json, +st: String) -> Y.ay.Fed:
  +m = Y.ay.s(Y.ay.obj(j, "error"), "message")
  Y.ay.Fed{[cx.result.rx(cx.result(False{}, cx.st.id(st), cx.why(m), cx.code(m), J.JObj{[]}), Rx.rx.codex("", m))], st}

# an event of codex's (k: 1 the thread started, 2 a turn started: the
# message taken, 3 an item done, 4 the turn's end, 5 its failure, 6 the
# rest of codex's: nothing; 0 no event of codex's: our wrapper's last line,
# passed on as it is)
def cx.feed.of(k: Nat, +j: J.Json, +line: String, +st: String) -> Y.ay.Fed:
  match k:
    case 0n:
      Y.ay.Fed{[line], st}
    case 1n:
      Y.ay.Fed{[], cx.st(Y.ay.s(j, "thread_id"), "")}
    case 2n:
      Y.ay.Fed{[Y.ay.in([], Y.ay.taken())], st}
    case 3n:
      cx.item(Y.ay.obj(j, "item"), st)
    case 4n:
      Y.ay.Fed{[cx.result(True{}, cx.st.id(st), cx.st.text(st), 0n, Y.ay.obj(j, "usage"))], st}
    case 5n:
      cx.failed(j, st)
    case _:
      Y.ay.Fed{[], st}

def cx.kind(+ty: String) -> Nat:
  Bool.pick(Nat, String.eq(ty, "thread.started"), 1n, Bool.pick(Nat, String.eq(ty, "turn.started"), 2n, Bool.pick(Nat, String.eq(ty, "item.completed"), 3n,
    Bool.pick(Nat, String.eq(ty, "turn.completed"), 4n, Bool.pick(Nat, String.eq(ty, "turn.failed"), 5n,
      Bool.pick(Nat, Bool.or(Bool.or(String.eq(ty, "item.started"), String.eq(ty, "item.updated")), String.eq(ty, "error")), 6n, 0n))))))

# a line of codex's stdout, the state so far: Claude Code's events
def cx.feed(+line: String, +st: String) -> Y.ay.Fed:
  +j = Maybe.default(&2, J.Json, J.js.read(line), J.JNull{})
  cx.feed.of(cx.kind(Y.ay.s(j, "type")), j, line, st)

def cx.lines.go(ls: List<&2, String>, +st: String, +acc: List<&2, String>) -> List<&2, String>:
  match ls:
    case []:
      acc
    case l <> t:
      +f = cx.feed(l, st)
      cx.lines.go(t, Y.ay.fed.text(f), List.append(&2, String, acc, Y.ay.fed.lines(f)))

# a run's stdout read whole (a call of one turn) as Claude Code's
def cx.read(+out: String) -> String:
  T.tx.join(cx.lines.go(String.lines(out), "\n", []), "\n")
