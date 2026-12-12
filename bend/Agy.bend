
import Base
import ./Text.bend as T
import ./Json.bend as J
import ./Print.bend as P

# Agy: the calls on Google's Antigravity CLI (agy), for Gemini (the user,
# 11-29: "add antigravity compatibility ('agy -p' or whatever fits best): i
# want to be able to use gemini 4 with mugen"), with a Gemini API key only
# (the user, 11-30: "Google has strict ToS and it only allows custom ai
# harness to use gemini over an api key ... remove being able to login with
# my subscription and just keep the api key access"). A call on a Gemini
# model (`/model gemini-4-carbon`: Api.bend ap.cfg.for) runs on agy with
# the key in its environment, read from its file by the shell (ay.sh;
# ~/.config/mugen/gemini-api-key, MUGEN_GEMINI_KEY: never an argument, so
# never in a process list nor in the chat), agy's modelProvider "gemini"
# (the Gemini API), in a home of its own (run/agy), where no Google sign-in
# is, and none of agy's is reached (no other key, credentials, D-Bus). With
# no key in the file, the call fails, saying so; it never falls back to a
# sign-in. Code.bend runs agy as it runs Claude Code: one process a call,
# its stdin a FIFO of stream-json messages, its events on stdout, a JSON a
# line, our tools through the same MCP relay. What differs is here:
#
# - agy's arguments (ay.args): the key's wrapper, stream-json both ways, the
#   model and its effort (one the model has, ay.effort), the custom agent
#   `mugen`, no slash commands, and settings for this run only: the
#   workspace trusted; our MCP server's tools allowed and agy's own
#   commands, files and URLs denied; the Gemini API.
# - the workspace a call runs in (a dir of its own, ctl.agy): agy takes a
#   system prompt only as a custom agent's (.agents/agents/mugen.md: its
#   body), and MCP servers from the workspace (.agents/mcp_config.json:
#   ours, every tool eager, so in the model's own tool list).
# - a message as agy takes it (ay.user): text blocks only (agy refuses any
#   other; an image is named by its message's line).
# - agy's events read as Claude Code's (ay.feed), so Agent.bend reads one
#   stream: a response step's text deltas joined into one output; a user
#   input step, a message taken (its id ay.taken: Agent.bend gives it the
#   oldest sent, as agy takes them in order); agy's own tools' steps (web
#   search) a call and its result (ours are logged as they are served); its
#   result, a result: its usage as Claude Code's, the HTTP status read from
#   its error ("Error 429, ..."). Its usage is the session's so far (agy's
#   stream-json counts a session's turns together).
#
# Every def is prefixed `ay.` (a program's defs share one namespace).

def ay.s(+j: J.Json, +k: String) -> String:
  Maybe.default(&2, String, J.js.str(j, k), "")

def ay.n(+j: J.Json, +k: String) -> Nat:
  Maybe.default(&2, Nat, J.js.num(j, k), 0n)

def ay.obj(+j: J.Json, +k: String) -> J.Json:
  Maybe.default(&2, J.Json, J.js.field(j, k), J.JObj{[]})

def ay.opt(b: Bool, xs: List<&2, String>) -> List<&2, String>:
  match b:
    case True{}:
      xs
    case False{}:
      []

# Arguments -----------------------------------------------------------------

def ay.strs(xs: List<&2, String>) -> List<&2, J.Json>:
  match xs:
    case []:
      []
    case x <> t:
      J.JStr{x} <> ay.strs(t)

# agy's own tools that are denied: commands, files, the web's pages
def ay.denied() -> List<&2, String>:
  ["command(*)", "write_file(*)", "read_file(*)", "read_url(*)", "execute_url(*)"]

# the settings of one run (--settings: never saved): the workspace trusted
# (its agent and MCP config read), our MCP server's tools allowed, agy's own
# denied; the Gemini API (with the key, never a sign-in)
def ay.settings(+ws: String) -> String:
  J.js.write(J.JObj{[J.JKv{"trustedWorkspaces", J.JArr{[J.JStr{ws}]}},
    J.JKv{"permissions", J.JObj{[J.JKv{"allow", J.JArr{[J.JStr{"mcp(mugen/*)"}]}}, J.JKv{"deny", J.JArr{ay.strs(ay.denied())}}]}},
    J.JKv{"modelProvider", J.JStr{"gemini"}}]})

# Start empty. In particular no ambient key, keyring, ADC, proxy or
# GOOGLE_GEMINI_BASE_URL override. GNU env expands PATH before clearing
# the environment. Only the key's wrapper sees the path to the file.
def ay.env(+home: String) -> List<&2, String>:
  ["-i", "-S", "PATH=${PATH}", "HOME=" ++ home, "XDG_CONFIG_HOME=" ++ home ++ "/.config",
   "XDG_DATA_HOME=" ++ home ++ "/.local/share", "XDG_CACHE_HOME=" ++ home ++ "/.cache", "XDG_STATE_HOME=" ++ home ++ "/.local/state"]

# $0 is the file, not the key. Check the owner and permissions on the
# opened descriptor, not a second look at the filename. Nothing secret
# goes into argv. Exit 78 before exec if the key is unusable.
def ay.sh() -> String:
  "umask 077\nbad() { echo 'mugen: need a private Gemini API key file (one line, chmod 600; MUGEN_GEMINI_KEY names it)' >&2; exit 78; }\n[ -f \"$0\" ] && [ -s \"$0\" ] || bad\nexec 8< \"$0\" || bad\nowner=$(id -u) || bad\ncase $(stat -Lc '%u:%a' /proc/$$/fd/8) in \"$owner:600\"|\"$owner:400\") ;; *) bad ;; esac\nkey=$(cat <&8) || bad\nexec 8<&-\ncase \"$key\" in ''|*[[:space:]]*) bad ;; esac\nmkdir -p \"$HOME/.gemini/antigravity-cli\" || exit 1\nexport GEMINI_API_KEY=\"$key\"\nexec \"$@\"\n"

# efforts by rank: low 1, medium 2, high 3, xhigh 4, max 5 (else 0)
def ay.rank(+e: String) -> Nat:
  Bool.pick(Nat, String.eq(e, "low"), 1n, Bool.pick(Nat, String.eq(e, "medium"), 2n, Bool.pick(Nat, String.eq(e, "high"), 3n,
    Bool.pick(Nat, String.eq(e, "xhigh"), 4n, Bool.pick(Nat, String.eq(e, "max"), 5n, 0n)))))

# the efforts a Gemini model has (`agy models`, 1.5.21): xhigh on neon and
# hydrogen; low and high on 3.1 pro; low, medium, high on the rest
def ay.efforts(+model: String) -> List<&2, String>:
  Bool.pick(List<&2, String>, Bool.or(String.starts_with(model, "gemini-4-neon"), String.starts_with(model, "gemini-4-hydrogen")), ["low", "medium", "high", "xhigh"],
    Bool.pick(List<&2, String>, String.starts_with(model, "gemini-3.1-pro"), ["low", "high"], ["low", "medium", "high"]))

# the highest of es at or under rank r (best: the one so far, "" none),
# else the lowest (es's first)
def ay.under(es: List<&2, String>, +r: Nat, +best: String, +first: String) -> String:
  match es:
    case []:
      Bool.pick(String, String.is_empty(best), first, best)
    case +e <> t:
      ay.under(t, r, Bool.pick(String, Bool.not(Nat.is_lt(r, ay.rank(e))), e, best), Bool.pick(String, String.is_empty(first), e, first))

# the effort a call asks of its model: the one picked, if the model has it;
# else the highest it has under it (xhigh on carbon: high), else its lowest;
# "" (the model's own) and an effort mugen doesn't know stay as they are
def ay.effort(+model: String, +e: String) -> String:
  Bool.pick(String, Nat.is_eq(ay.rank(e), 0n), e, ay.under(ay.efforts(model), ay.rank(e), "", ""))

# A call's arguments to env: agy's environment (home its home), the key's
# wrapper (key its file), agy (prog), stream-json both ways, the model, its
# effort ("" the model's own), the agent, no slash commands, the settings;
# ws: the call's workspace
def ay.args(+prog: String, +key: String, +home: String, +model: String, +effort: String, +ws: String) -> List<&2, String>:
  +e = ay.effort(model, effort)
  List.concat(&2, String, [ay.env(home), ["sh", "-c", ay.sh(), key],
    [prog, "--input-format", "stream-json", "--output-format", "stream-json", "--agent", "mugen", "--model", model],
    ay.opt(Bool.not(String.is_empty(e)), ["--effort", e]),
    ["--disable-slash-commands", "--settings", ay.settings(ws)]])

# The workspace ----------------------------------------------------------------

# the built-in tools the agent keeps: send_message (agy keeps it always),
# and web search when the call searches
def ay.tools(search: Bool) -> String:
  match search:
    case True{}:
      "send_message, search_web"
    case False{}:
      "send_message"

# the agent a call runs as (.agents/agents/mugen.md): its body the system
# prompt, no customizations of the user's (rules, skills, hooks), the
# workspace's MCP servers (ours)
def ay.agent(+system: String, search: Bool) -> String:
  "---\nname: mugen\ndescription: mugen's chat, one that never ends, with mugen's own tools through MCP\nmainAgent: true\nsubagent: false\ntools: ["
    ++ ay.tools(search) ++ "]\ninheritCustomizations: false\ninheritMcp: true\n---\n" ++ system ++ "\n"

def ay.eager(ns: List<&2, String>) -> List<&2, J.JKv>:
  match ns:
    case []:
      []
    case n <> t:
      J.JKv{n, J.JObj{[J.JKv{"eager", J.JBool{True{}}}]}} <> ay.eager(t)

# our MCP server, as agy starts it (.agents/mcp_config.json): the relay
# (Code.bend makes its sh's arguments), no time limit (a tool runs as long
# as it does), every tool eager (in the model's own tool list, as
# mcp_mugen_NAME, not read from a file first)
def ay.mcp(args: List<&2, J.Json>, names: List<&2, String>) -> String:
  J.js.write(J.JObj{[J.JKv{"mcpServers", J.JObj{[J.JKv{"mugen", J.JObj{[J.JKv{"command", J.JStr{"sh"}}, J.JKv{"args", J.JArr{args}},
    J.JKv{"timeoutSeconds", J.JNum{"-1"}}, J.JKv{"tools", J.JObj{ay.eager(names)}}]}}]}}]})

# a call with no tools (a compaction's)
def ay.no.mcp() -> String:
  "{\"mcpServers\":{}}"

# Messages ----------------------------------------------------------------------

def ay.text(+t: String) -> J.Json:
  J.JObj{[J.JKv{"type", J.JStr{"text"}}, J.JKv{"text", J.JStr{t}}]}

# a message's blocks as agy takes them: its text blocks, each its text alone
def ay.texts(bs: List<&2, J.Json>) -> List<&2, J.Json>:
  match bs:
    case []:
      []
    case +b <> t:
      List.append(&2, J.Json, Bool.pick(List<&2, J.Json>, String.eq(ay.s(b, "type"), "text"), [ay.text(ay.s(b, "text"))], []), ay.texts(t))

def ay.some(ts: List<&2, J.Json>) -> List<&2, J.Json>:
  match ts:
    case []:
      [ay.text("(an image, which agy can't take)")]
    case t <> rest:
      t <> rest

# a message on agy's stdin (stream-json's user event)
def ay.user(bs: List<&2, J.Json>) -> String:
  J.js.write(J.JObj{[J.JKv{"event", J.JStr{"user"}}, J.JKv{"message", J.JObj{[J.JKv{"content", J.JArr{ay.some(ay.texts(bs))}}]}}]}) ++ "\n"

# Events --------------------------------------------------------------------------

# a line read: Claude Code's events it makes, in order; the response text so
# far (a step's deltas joined, till it is done)
type ay.Fed is Data:
  ay.Fed{lines: List<&2, String>, text: String}

def ay.fed.lines(f: ay.Fed) -> List<&2, String>:
  match f:
    case ay.Fed{ls, t}:
      ls

def ay.fed.text(f: ay.Fed) -> String:
  match f:
    case ay.Fed{ls, t}:
      t

# the id of the user event that says agy took a message (Agent.bend reads
# it as the oldest one sent: agy takes them in order)
def ay.taken() -> String:
  "mugen-agy-taken"

# an output of Claude Code's (an assistant event)
def ay.out(+id: String, content: List<&2, J.Json>) -> String:
  J.js.write(J.JObj{[J.JKv{"type", J.JStr{"assistant"}}, J.JKv{"message", J.JObj{[J.JKv{"id", J.JStr{id}}, J.JKv{"role", J.JStr{"assistant"}}, J.JKv{"content", J.JArr{content}}]}}]})

# a user event (a message taken: its id; tool results: none)
def ay.in(content: List<&2, J.Json>, +uuid: String) -> String:
  J.js.write(J.JObj{[J.JKv{"type", J.JStr{"user"}}, J.JKv{"uuid", J.JStr{uuid}}, J.JKv{"message", J.JObj{[J.JKv{"role", J.JStr{"user"}}, J.JKv{"content", J.JArr{content}}]}}]})

# a step's id: the conversation's, the step's index
def ay.sid(+su: J.Json) -> String:
  ay.s(su, "conversation_id") ++ "/" ++ Nat.show(ay.n(su, "step_index"))

# a response's text as an output (none if blank)
def ay.said(+id: String, +text: String) -> List<&2, String>:
  Bool.pick(List<&2, String>, String.is_empty(T.tx.trim(text)), [], [ay.out(id, [ay.text(text)])])

# one of our tools' calls: logged as it is served (Agent.bend ag.cc.call)
def ay.ours(+name: String, +params: J.Json) -> Bool:
  Bool.or(String.starts_with(name, "mcp_mugen_"), Bool.and(String.eq(name, "call_mcp_tool"), String.eq(ay.s(params, "ServerName"), "mugen")))

# a tool's failure, as its result says it ("" none)
def ay.fail(e: Maybe<&2, J.Json>) -> String:
  match e:
    case Some{+x}:
      Bool.pick(String, String.is_empty(ay.s(x, "message")), J.js.write(x), ay.s(x, "message"))
    case None{}:
      ""

# agy's own tool's step, done (web search): its call and its result
def ay.tool(+id: String, +info: J.Json, +name0: String) -> List<&2, String>:
  +name = Maybe.default(&2, String, J.js.str(info, "name"), name0)
  +params = ay.obj(info, "parameters")
  +fail = ay.fail(J.js.field(info, "error"))
  +out = ay.s(info, "output")
  +text = Bool.pick(String, String.is_empty(fail), out, Bool.pick(String, String.is_empty(out), fail, out ++ "\n" ++ fail))
  Bool.pick(List<&2, String>, ay.ours(name, params), [],
    [ay.out(id, [J.JObj{[J.JKv{"type", J.JStr{"tool_use"}}, J.JKv{"id", J.JStr{id}}, J.JKv{"name", J.JStr{name}}, J.JKv{"input", params}]}]),
     ay.in([J.JObj{[J.JKv{"type", J.JStr{"tool_result"}}, J.JKv{"tool_use_id", J.JStr{id}}, J.JKv{"content", J.JStr{text}}, J.JKv{"is_error", J.JBool{Bool.not(String.is_empty(fail))}}]}], "")])

# a step (k: 1 a response, 2 a user input, 3 a tool, 0 else), done or not;
# joined: the text with its delta
def ay.step.of(k: Nat, done: Bool, +su: J.Json, +joined: String, +text: String) -> ay.Fed:
  match k done:
    case 1n True{}:
      ay.Fed{ay.said(ay.sid(su), joined), ""}
    case 1n False{}:
      ay.Fed{[], joined}
    case 2n True{}:
      ay.Fed{[ay.in([], ay.taken())], text}
    case 3n True{}:
      ay.Fed{ay.tool(ay.sid(su), ay.obj(su, "tool_info"), ay.s(su, "tool_name")), text}
    case _ _:
      ay.Fed{[], text}

def ay.step(+su: J.Json, +text: String) -> ay.Fed:
  +ty = ay.s(su, "step_type")
  +k = Bool.pick(Nat, String.eq(ty, "agent_response"), 1n, Bool.pick(Nat, String.eq(ty, "user_input"), 2n, Bool.pick(Nat, String.eq(ty, "tool"), 3n, 0n)))
  ay.step.of(k, String.eq(ay.s(su, "state"), "DONE"), su, text ++ ay.s(su, "text_delta"), text)

# the HTTP status in agy's words: the number after the first "Error " (0 none)
def ay.code.go(s: String, here: Bool) -> Nat:
  match s here:
    case SNil{} _:
      0n
    case SCon{c, t} True{}:
      Maybe.default(&2, Nat, Nat.read(String.take(String.drop(t, 5n), 3n)), 0n)
    case SCon{c, +t} False{}:
      ay.code.go(t, String.starts_with(t, "Error "))

def ay.code(+s: String) -> Nat:
  ay.code.go(s, String.starts_with(s, "Error "))

# agy's result as Claude Code's: a success, or an error with agy's words (its
# status if it has no words), the HTTP status in them; its usage (agy's
# input counts what came from the cache too; its output, the thoughts too)
def ay.result(+r: J.Json) -> String:
  +ok = String.eq(ay.s(r, "status"), "SUCCESS")
  +err = ay.s(r, "error")
  +why = Bool.pick(String, String.is_empty(err), "agy ended: " ++ ay.s(r, "status"), err)
  +u = ay.obj(r, "usage")
  +cache = ay.n(u, "cache_read_tokens")
  J.js.write(J.JObj{[J.JKv{"type", J.JStr{"result"}}, J.JKv{"subtype", J.JStr{Bool.pick(String, ok, "success", "error")}}, J.JKv{"is_error", J.JBool{Bool.not(ok)}},
    J.JKv{"result", J.JStr{Bool.pick(String, ok, ay.s(r, "response"), why)}}, J.JKv{"api_error_status", J.js.nat(ay.code(err))},
    J.JKv{"usage", J.JObj{[J.JKv{"input_tokens", J.js.nat(Nat.sub(ay.n(u, "input_tokens"), cache))}, J.JKv{"cache_read_input_tokens", J.js.nat(cache)},
      J.JKv{"cache_creation_input_tokens", J.js.nat(0n)}, J.JKv{"output_tokens", J.js.nat(ay.n(u, "output_tokens"))}]}}]})

# an event of agy's (ev: its name): a step's; the result (a response not
# done before it said first); the start and the rest, nothing. A line that
# is no event of agy's (our wrapper's last line) is passed on as it is.
def ay.feed.on(ev: Maybe<&2, String>, +j: J.Json, +line: String, +text: String) -> ay.Fed:
  match ev:
    case None{}:
      ay.Fed{[line], text}
    case Some{+e}:
      +r = ay.obj(j, "result")
      Bool.pick(ay.Fed, String.eq(e, "step_update"), ay.step(ay.obj(j, "step_update"), text),
        Bool.pick(ay.Fed, String.eq(e, "result"), ay.Fed{List.append(&2, String, ay.said(ay.s(r, "conversation_id") ++ "/end", text), [ay.result(r)]), ""}, ay.Fed{[], text}))

# a line of agy's stdout, the response text so far: Claude Code's events
def ay.feed(+line: String, +text: String) -> ay.Fed:
  +j = Maybe.default(&2, J.Json, J.js.read(line), J.JNull{})
  ay.feed.on(J.js.str(j, "event"), j, line, text)

def ay.lines.go(ls: List<&2, String>, +text: String, +acc: List<&2, String>) -> List<&2, String>:
  match ls:
    case []:
      acc
    case l <> t:
      +f = ay.feed(l, text)
      ay.lines.go(t, ay.fed.text(f), List.append(&2, String, acc, ay.fed.lines(f)))

# a run's stdout read whole (a call of one turn) as Claude Code's
def ay.read(+out: String) -> String:
  T.tx.join(ay.lines.go(String.lines(out), "", []), "\n")

# One prompt only: take the final response, never an intermediate delta.
# Record failures too, even a bad frame: no later success can erase one.
def ay.terminal(+r: J.Json) -> Maybe<&2, String>:
  +text = ay.s(r, "response")
  +ok = Bool.and(String.eq(ay.s(r, "status"), "SUCCESS"), String.is_empty(ay.s(r, "error")))
  Bool.pick(Maybe<&2, String>, Bool.and(ok, Bool.not(String.is_empty(T.tx.trim(text)))), Some{text}, None{})

def ay.take(+j: J.Json, +rs: List<&2, Maybe<&2, String>>) -> List<&2, Maybe<&2, String>>:
  +ev = ay.s(j, "event")
  Bool.pick(List<&2, Maybe<&2, String>>, String.eq(ev, "result"), ay.terminal(ay.obj(j, "result")) <> rs,
    Bool.pick(List<&2, Maybe<&2, String>>, String.is_empty(ev), None{} <> rs, rs))

def ay.results(ls: List<&2, String>, +rs: List<&2, Maybe<&2, String>>) -> List<&2, Maybe<&2, String>>:
  match ls:
    case []:
      rs
    case +l <> t:
      +j = Maybe.default(&2, J.Json, J.js.read(l), J.JNull{})
      ay.results(t, Bool.pick(List<&2, Maybe<&2, String>>, String.is_empty(T.tx.trim(l)), rs, ay.take(j, rs)))

def ay.answer(status: U32, out: String) -> Maybe<&2, String>:
  P.op.answer(U32.is_eq(status, 0), ay.results(String.lines(out), []))
