
import Base
import ./Sys.bend as S
import ./Text.bend as T
import ./Json.bend as J
import ./View.bend as V
import ./Pic.bend as Pc
import ./Code.bend as C
import ./Codex.bend as X
import ./Compactor.bend as Cm
import ./GeminiApi.bend as Ga
import ./Usage.bend as Us
import ./Cache.bend as Ca
import ./Restrict.bend as Rx

# Api: the Messages API by curl, as the original's Anthropic.ts and Agent.ts
# shape and read it, but not streamed (v1): a request is one Process.run of
# curl, its body on stdin, the key read by curl from the environment (never
# in argv); or (the default wire) one call of Claude Code's CLI, a turn
# with no tools (Code.bend cc.once), read into the same step. A step sends every item and reads one message; an error is
# `busy` (no connection, a retry status) and asked again, TRIES times at
# most, after its retry-after or a doubling wait, else `down`; a refusal or
# a stop reason is `fail` (the input's doing: asked again, it fails alike).
# A patient call (a summary's) asks anew every minute while the API is down,
# so an outage only delays it.
#
# Every def is prefixed `ap.` (a program's defs share one namespace).

# Settings ------------------------------------------------------------------

# the curl to run (MUGEN_CURL: a stand-in for tests), the endpoint, the
# most tokens a reply writes, the web search tool's type, how many ms a
# second of waiting takes (1000; tests make waits short), Claude Code's
# settings (its wire, when on, the calls')
type ap.Cfg is Data:
  ap.Cfg{curl: String, url: String, max: U32, web: String, unit: U32, cc: C.cc.Cfg, gkey: String}

def ap.cfg.curl(c: ap.Cfg) -> String:
  match c:
    case ap.Cfg{curl, url, max, web, unit, cc, gkey}:
      curl

def ap.cfg.url(c: ap.Cfg) -> String:
  match c:
    case ap.Cfg{curl, url, max, web, unit, cc, gkey}:
      url

def ap.cfg.max(c: ap.Cfg) -> U32:
  match c:
    case ap.Cfg{curl, url, max, web, unit, cc, gkey}:
      max

def ap.cfg.web(c: ap.Cfg) -> String:
  match c:
    case ap.Cfg{curl, url, max, web, unit, cc, gkey}:
      web

def ap.cfg.unit(c: ap.Cfg) -> U32:
  match c:
    case ap.Cfg{curl, url, max, web, unit, cc, gkey}:
      unit

def ap.cfg.cc(c: ap.Cfg) -> C.cc.Cfg:
  match c:
    case ap.Cfg{curl, url, max, web, unit, cc, gkey}:
      cc

def ap.cfg.gkey(c: ap.Cfg) -> String:
  match c:
    case ap.Cfg{curl, url, max, web, unit, cc, gkey}:
      gkey

def ap.tries() -> U32:
  8

# a patient call's wait between tries, in seconds (AskAI.ts AGAIN)
def ap.again() -> U32:
  60

def ap.busy.text() -> String:
  "the AI service is busy or unavailable right now"

# What a call runs on (Pick.ts): a model by its label (opus-5.5, or an id
# as is), an effort, a speed.
type ap.Pick is Data:
  ap.Pick{model: String, effort: String, speed: String}

def ap.id(+label: String) -> String:
  Bool.pick(String, String.eq(label, "opus-5.5"), "claude-opus-5-5",
    Bool.pick(String, String.eq(label, "sonnet-5.5"), "claude-sonnet-5-5",
      Bool.pick(String, String.eq(label, "haiku-5.5"), "claude-haiku-5-5",
        Bool.pick(String, String.eq(label, "fable-5.2"), "claude-fable-5-2", label))))

# (no server-side refusal fallback, the fallbacks field: mugen takes answers
# from the model it asked only, never an earlier one; Code.bend cc.env)

def ap.fast(+p: ap.Pick) -> Bool:
  match p:
    case ap.Pick{m, e, +s}:
      String.eq(s, "fast")

# A call: what it runs on, its system prompt, the blocks of its message
# (marked: a cache entry ends after it), its tools' definitions, the most web
# searches it runs (0: none), whether it is patient, whether its thoughts'
# summaries are asked for (/thoughts on; else none is asked for, so none
# comes: nothing of a model's reasoning to show, keep or leak. The user,
# 12-16: "Off by default, with /thoughts on|off to turn them back on").
type ap.Ask is Data:
  ap.Ask{pick: ap.Pick, system: String, blocks: List<&2, V.vw.B>, tools: List<&2, J.Json>, searches: U32, patient: Bool, think: Bool}

# a tool's result: its call's id, its text, whether it failed
type ap.Bk is Data:
  ap.Bk{id: String, text: String, fail: Bool}

# what the conversation holds: the user's blocks, a model's output as the
# API gave it (passed back verbatim: thinking blocks keep their
# signatures), tool results
type ap.Item is Data:
  ap.User{parts: List<&2, V.vw.B>}
  ap.Turn{out: List<&2, J.Json>}
  ap.Back{backs: List<&2, ap.Bk>}

# The body --------------------------------------------------------------------

def ap.mark() -> J.Json:
  J.JObj{[J.JKv{"type", J.JStr{"ephemeral"}}]}

def ap.text(+text: String, mark: Bool) -> J.Json:
  match mark:
    case True{}:
      J.JObj{[J.JKv{"type", J.JStr{"text"}}, J.JKv{"text", J.JStr{text}}, J.JKv{"cache_control", ap.mark()}]}
    case False{}:
      J.JObj{[J.JKv{"type", J.JStr{"text"}}, J.JKv{"text", J.JStr{text}}]}

# the blocks with text, each marked as it is
def ap.parts(bs: List<&2, V.vw.B>) -> List<&2, J.Json>:
  match bs:
    case []:
      []
    case V.vw.B{SNil{}, mark} <> t:
      ap.parts(t)
    case V.vw.B{SCon{Chr{1}, p}, mark} <> t:
      Pc.pc.json(p) <> ap.parts(t)
    case V.vw.B{text, mark} <> t:
      ap.text(text, mark) <> ap.parts(t)

def ap.content(+text: String) -> List<&2, J.Json>:
  Bool.pick(List<&2, J.Json>, String.is_empty(text), [], [J.JObj{[J.JKv{"type", J.JStr{"text"}}, J.JKv{"text", J.JStr{text}}]}])

def ap.backs(bs: List<&2, ap.Bk>) -> List<&2, J.Json>:
  match bs:
    case []:
      []
    case ap.Bk{id, +text, fail} <> t:
      J.JObj{[J.JKv{"type", J.JStr{"tool_result"}}, J.JKv{"tool_use_id", J.JStr{id}}, J.JKv{"content", J.JArr{List.append(&2, J.Json, ap.content(Pc.pc.text(text)), Pc.pc.jsons(Pc.pc.pics(text)))}}, J.JKv{"is_error", J.JBool{fail}}]} <> ap.backs(t)

# an item's role (true: the user's) and content
def ap.role(+it: ap.Item) -> Bool:
  match it:
    case ap.Turn{out}:
      False{}
    case _:
      True{}

def ap.blocks(it: ap.Item) -> List<&2, J.Json>:
  match it:
    case ap.User{parts}:
      ap.parts(parts)
    case ap.Turn{out}:
      out
    case ap.Back{backs}:
      ap.backs(backs)

def ap.msg(user: Bool, content: List<&2, J.Json>) -> J.Json:
  match user:
    case True{}:
      J.JObj{[J.JKv{"role", J.JStr{"user"}}, J.JKv{"content", J.JArr{content}}]}
    case False{}:
      J.JObj{[J.JKv{"role", J.JStr{"assistant"}}, J.JKv{"content", J.JArr{content}}]}

# the messages, items of one role in a row joined (Anthropic.body): `user`
# and `acc` the message being gathered
def ap.msgs(its: List<&2, ap.Item>, +user: Bool, +acc: List<&2, J.Json>) -> List<&2, J.Json>:
  match its:
    case []:
      Bool.pick(List<&2, J.Json>, List.is_empty(&2, J.Json, acc), [], [ap.msg(user, acc)])
    case +it <> t:
      +r = ap.role(it)
      +join = Bool.or(Bool.not(Bool.xor(r, user)), List.is_empty(&2, J.Json, acc))
      +bs = ap.blocks(it)
      List.append(&2, J.Json, Bool.pick(List<&2, J.Json>, join, [], [ap.msg(user, acc)]),
        ap.msgs(t, r, Bool.pick(List<&2, J.Json>, join, List.append(&2, J.Json, acc, bs), bs)))

def ap.last.mark(bs: List<&2, V.vw.B>, +m: Bool) -> Bool:
  match bs:
    case []:
      m
    case V.vw.B{text, mark} <> t:
      ap.last.mark(t, mark)

# the tools: ours, then web search if any
def ap.tools(+cfg: ap.Cfg, +defs: List<&2, J.Json>, +searches: U32) -> List<&2, J.Json>:
  Bool.pick(List<&2, J.Json>, U32.is_eq(searches, 0), defs,
    List.append(&2, J.Json, defs, [J.JObj{[J.JKv{"type", J.JStr{ap.cfg.web(cfg)}}, J.JKv{"name", J.JStr{"web_search"}}, J.JKv{"max_uses", J.js.u32(searches)}]}]))

def ap.opt(b: Bool, kv: J.JKv) -> List<&2, J.JKv>:
  match b:
    case True{}:
      [kv]
    case False{}:
      []

# the request's body (Anthropic.body), not streamed: adaptive thinking,
# summarized if the call asks for its thoughts, else omitted (the blocks
# come empty, signed); the system prompt marked, and the top level as the last block
# is; no fallback to another model
def ap.body(+cfg: ap.Cfg, a: ap.Ask, its: List<&2, ap.Item>) -> String:
  match a:
    case ap.Ask{+p, system, +blocks, defs, +searches, patient, think}:
      match p:
        case ap.Pick{+label, effort, +speed}:
          +id = ap.id(label)
          +tools = ap.tools(cfg, defs, searches)
          J.js.write(J.JObj{List.concat(&2, J.JKv, [
            [J.JKv{"model", J.JStr{id}}, J.JKv{"max_tokens", J.js.u32(ap.cfg.max(cfg))},
              J.JKv{"system", J.JArr{[ap.text(system, True{})]}},
              J.JKv{"thinking", J.JObj{[J.JKv{"type", J.JStr{"adaptive"}}, J.JKv{"display", J.JStr{Bool.pick(String, think, "summarized", "omitted")}}]}},
              J.JKv{"output_config", J.JObj{[J.JKv{"effort", J.JStr{effort}}]}}],
            ap.opt(ap.last.mark(blocks, False{}), J.JKv{"cache_control", ap.mark()}),
            ap.opt(Bool.not(List.is_empty(&2, J.Json, tools)), J.JKv{"tools", J.JArr{tools}}),
            ap.opt(String.eq(speed, "fast"), J.JKv{"speed", J.JStr{"fast"}}),
            [J.JKv{"messages", J.JArr{ap.msgs(its, True{}, [])}}]])})

# The request -------------------------------------------------------------------

def ap.betas(+fast: Bool) -> List<&2, String>:
  Bool.pick(List<&2, String>, fast, ["fast-mode-2026-02-01"], [])

def ap.beta.args(bs: List<&2, String>) -> List<String>:
  match bs:
    case []:
      []
    case _:
      ["-H", "anthropic-beta: " ++ T.tx.join(bs, ",")]

def ap.list(xs: List<&2, String>) -> List<String>:
  match xs:
    case []:
      []
    case x <> t:
      x <> ap.list(t)

# curl's arguments: the key from the environment into its header (curl
# >= 8.3), the body from stdin, after it a line of the status, retry-after
# and x-should-retry
def ap.args(+url: String, betas: List<&2, String>) -> List<String>:
  List.append(&1, String, ["-sS", "--variable", "%ANTHROPIC_API_KEY", "--expand-header", "x-api-key: {{ANTHROPIC_API_KEY}}",
      "-H", "anthropic-version: 2023-06-01", "-H", "content-type: application/json"],
    List.append(&1, String, ap.beta.args(betas),
      ["--connect-timeout", "30", "--max-time", "900", "--data-binary", "@-",
        "-w", "\n%{http_code} %header{retry-after} %header{x-should-retry}", url]))

# A response: curl's status (999: it could not run), the HTTP status, the
# retry-after seconds (0: none), x-should-retry ("" none), the body, curl's
# complaint.
type ap.Res is Data:
  ap.Res{exit: U32, code: U32, after: U32, should: String, body: String, err: String}

# the body and the last line, split at the last newline: r is the output
# reversed, acc the last line so far
def ap.split.go(r: String, +acc: String) -> String & String:
  match r:
    case SNil{}:
      ("", acc)
    case SCon{Chr{10}, t}:
      (String.reverse(t), acc)
    case SCon{c, t}:
      ap.split.go(t, SCon{c, acc})

def ap.words(s: String, +cur: String, acc: List<&2, String>) -> List<&2, String>:
  match s:
    case SNil{}:
      List.reverse(&2, String, String.reverse(cur) <> acc)
    case SCon{Chr{32}, t}:
      ap.words(t, "", String.reverse(cur) <> acc)
    case SCon{c, t}:
      ap.words(t, SCon{c, cur}, acc)

def ap.word(+ws: List<&2, String>, +k: Nat) -> String:
  Maybe.default(&2, String, List.get(&2, String, ws, k), "")

def ap.num(+s: String) -> U32:
  U32.from_nat(Maybe.default(&2, Nat, Nat.read(s), 0n))

def ap.res.ws(+exit: U32, body: String, +ws: List<&2, String>, +err: String) -> ap.Res:
  ap.Res{exit, ap.num(ap.word(ws, 0n)), ap.num(ap.word(ws, 1n)), ap.word(ws, 2n), body, err}

def ap.res.of(+exit: U32, parts: String & String, +err: String) -> ap.Res:
  match parts:
    case (body, last):
      ap.res.ws(exit, body, ap.words(last, "", []), err)

def ap.res(o: S.mu.Out) -> ap.Res:
  match o:
    case S.mu.Out{+status, out, err}:
      ap.res.of(status, ap.split.go(String.reverse(out), ""), T.tx.trim(err))

# curl as run: itself, or (a call that can be stopped: ctl, its control
# files' prefix) by an sh that names its pid in ctl.pid, then becomes it
def ap.argv(wrap: Bool, +ctl: String, +curl: String, args: List<String>) -> List<String>:
  match wrap:
    case False{}:
      args
    case True{}:
      List.append(&1, String, ["-c", "echo $$ > \"$0\"; exec \"$@\"", ctl ++ ".pid", curl], args)

# one request, its body on curl's stdin (64 MiB at most back, 16 minutes)
def ap.send(+cfg: ap.Cfg, +id: String, +fast: Bool, +ctl: String, body: String) -> IO(ap.Res):
  +curl = ap.cfg.curl(cfg)
  IO.bind(S.mu.Out, ap.Res, S.mu.run(Bool.pick(String, String.is_empty(ctl), curl, "sh"), ap.argv(Bool.not(String.is_empty(ctl)), ctl, curl, ap.args(ap.cfg.url(cfg), ap.betas(fast))), body, 67108864, 960000), o => IO.pure(ap.Res, ap.res(o)))

# a stop was asked (ctl.stop is there); never for a call that can't be stopped
def ap.stopped.of(r: Result<&1, &1, U32 & String, Nat>) -> Bool:
  match r:
    case Done{n}:
      True{}
    case Fail{e}:
      False{}

def ap.stopped(+ctl: String) -> IO(Bool):
  Bool.pick(IO(Bool), String.is_empty(ctl), IO.pure(Bool, False{}),
    IO.bind(Result<&1, &1, U32 & String, Nat>, Bool, S.mu.size(ctl ++ ".stop"), r => IO.pure(Bool, ap.stopped.of(r))))

# a wait of `left` ms, a quarter second at a time, cut short by a stop
def ap.nap(n: Nat, go: Bool, +left: U32, +ctl: String) -> IO(Unit):
  match n go:
    case 1n+f True{}:
      do IO<Unit>:
        Unit <- IO.sleep(U32.min(left, 250))
        st : Bool <- ap.stopped(ctl)
        ap.nap(f, Bool.and(Bool.not(st), U32.is_gt(left, 250)), (left - 250 : U32), ctl)
    case _ _:
      IO.pure(Unit, Unit{})

# Reading a response --------------------------------------------------------------
#
# A step: the output (its text blocks with text), the tool calls in it, the
# messages it shows (Entry), how it stopped and why, the retry-after of a
# busy one. Meter carries counts only, never another copy of the output.

type ap.Use is Data:
  ap.Use{id: String, name: String, input: J.Json}

# a message the output shows: a reply (mugen), a thought (mind), a tool call
# (tool: "name {json}") or a server tool's result (echo); of: the call's id
type ap.Entry is Data:
  ap.Entry{kind: String, text: String, of: String}

# 0 done, 1 tools, 2 again (pause_turn), 3 busy, 4 down, 5 lost, 6 fail;
# rx: a restriction of the answer's (Restrict.bend rx.text, "" none), done
# or not (a summary cut by length, an answer Claude Code's safeguards
# stopped midway and went on from)
type ap.Step is Data:
  ap.Step{out: List<&2, J.Json>, uses: List<&2, ap.Use>, entries: List<&2, ap.Entry>, stop: U32, why: String, after: U32, meter: Ca.ca.Meter, rx: String}

def ap.fail(+why: String, +stop: U32, +after: U32) -> ap.Step:
  ap.Step{[], [], [], stop, why, after, Ca.ca.Empty{}, ""}

def ap.step.meter(s: ap.Step) -> Ca.ca.Meter:
  match s:
    case ap.Step{o, u, e, st, w, a, m, x}:
      m

def ap.step.rx(s: ap.Step) -> String:
  match s:
    case ap.Step{o, u, e, st, w, a, m, x}:
      x

def ap.with.rx(s: ap.Step, +rx: Maybe<&2, Rx.rx.R>) -> ap.Step:
  match s:
    case ap.Step{o, u, e, st, w, a, m, x}:
      ap.Step{o, u, e, st, w, a, m, Rx.rx.text.of(rx)}

def ap.ty(+b: J.Json) -> String:
  Maybe.default(&2, String, J.js.str(b, "type"), "")

# a server tool's result as text (Anthropic.result)
def ap.titles(xs: List<&2, J.Json>) -> List<&2, String>:
  match xs:
    case []:
      []
    case +x <> t:
      (Maybe.default(&2, String, J.js.str(x, "title"), "undefined") ++ " " ++ Maybe.default(&2, String, J.js.str(x, "url"), "undefined")) <> ap.titles(t)

def ap.result(+c: Maybe<&2, J.Json>) -> String:
  match c:
    case Some{J.JArr{xs}}:
      T.tx.join(ap.titles(xs), "\n")
    case Some{+o}:
      +ty = ap.ty(o)
      +err = Maybe.default(&2, String, J.js.str(o, "stderr"), "")
      Bool.pick(String, String.starts_with(ty, "encrypted"), T.tx.trim("(output encrypted by the API)\n" ++ err),
        Bool.pick(String, Maybe.is_some(&2, String, J.js.str(o, "stdout")), T.tx.trim(Maybe.default(&2, String, J.js.str(o, "stdout"), "") ++ err), J.js.write(o)))
    case None{}:
      "undefined"

def ap.is.result(+ty: String) -> Bool:
  String.ends_with(ty, "_tool_result")

def ap.nonempty(+e: ap.Entry) -> List<&2, ap.Entry>:
  match e:
    case ap.Entry{+k, +t, +o}:
      Bool.pick(List<&2, ap.Entry>, String.is_empty(T.tx.trim(t)), [], [ap.Entry{k, T.tx.trim(t), o}])

# a block's message, if any (Anthropic.entry)
def ap.or.none(+t: String) -> String:
  Bool.pick(String, String.is_empty(t), "(no output)", t)

def ap.s(+b: J.Json, +k: String) -> String:
  Maybe.default(&2, String, J.js.str(b, k), "")

# a thinking block's entry: none for an empty one (thoughts not asked for)
def ap.thought(+t: String) -> List<&2, ap.Entry>:
  Bool.pick(List<&2, ap.Entry>, String.is_empty(t), [], [ap.Entry{"mind", t, ""}])

def ap.entry(+b: J.Json) -> List<&2, ap.Entry>:
  +ty = ap.ty(b)
  Bool.pick(List<&2, ap.Entry>, String.eq(ty, "text"), [ap.Entry{"mugen", ap.s(b, "text"), ""}],
    Bool.pick(List<&2, ap.Entry>, String.eq(ty, "thinking"), ap.thought(ap.s(b, "thinking")),
      Bool.pick(List<&2, ap.Entry>, Bool.or(String.eq(ty, "tool_use"), String.eq(ty, "server_tool_use")),
        [ap.Entry{"tool", ap.s(b, "name") ++ " " ++ J.js.write(Maybe.default(&2, J.Json, J.js.field(b, "input"), J.JObj{[]})), ap.s(b, "id")}],
        Bool.pick(List<&2, ap.Entry>, ap.is.result(ty),
          [ap.Entry{"echo", ap.or.none(ap.result(J.js.field(b, "content"))), ap.s(b, "tool_use_id")}], []))))

# the messages of an output, in order: a run of replies is one (split where
# citations go), each trimmed, none empty (Anthropic.entries)
def ap.join.go(es: List<&2, ap.Entry>, +top: Maybe<&2, ap.Entry>) -> List<&2, ap.Entry>:
  match es top:
    case [] None{}:
      []
    case [] Some{e}:
      ap.nonempty(e)
    case ap.Entry{+k, +t, +o} <> rest None{}:
      ap.join.go(rest, Some{ap.Entry{k, t, o}})
    case ap.Entry{+k, +t, +o} <> rest Some{ap.Entry{+k0, +t0, +o0}}:
      +same = Bool.and(String.eq(k, "mugen"), String.eq(k0, "mugen"))
      List.append(&2, ap.Entry, Bool.pick(List<&2, ap.Entry>, same, [], ap.nonempty(ap.Entry{k0, t0, o0})),
        ap.join.go(rest, Some{Bool.pick(ap.Entry, same, ap.Entry{k0, t0 ++ t, o0}, ap.Entry{k, t, o})}))

def ap.entries.all(bs: List<&2, J.Json>) -> List<&2, ap.Entry>:
  match bs:
    case []:
      []
    case +b <> t:
      List.append(&2, ap.Entry, ap.entry(b), ap.entries.all(t))

def ap.entries(+out: List<&2, J.Json>) -> List<&2, ap.Entry>:
  ap.join.go(ap.entries.all(out), None{})

# the output kept: a text block only with text
def ap.out(bs: List<&2, J.Json>) -> List<&2, J.Json>:
  match bs:
    case []:
      []
    case +b <> t:
      +empty = Bool.and(String.eq(ap.ty(b), "text"), String.is_empty(Maybe.default(&2, String, J.js.str(b, "text"), "")))
      List.append(&2, J.Json, Bool.pick(List<&2, J.Json>, empty, [], [b]), ap.out(t))

def ap.uses(bs: List<&2, J.Json>) -> List<&2, ap.Use>:
  match bs:
    case []:
      []
    case +b <> t:
      List.append(&2, ap.Use, Bool.pick(List<&2, ap.Use>, String.eq(ap.ty(b), "tool_use"),
        [ap.Use{ap.s(b, "id"), ap.s(b, "name"), Maybe.default(&2, J.Json, J.js.field(b, "input"), J.JObj{[]})}], []), ap.uses(t))

def ap.paren(x: Maybe<&2, String>) -> String:
  match x:
    case Some{x}:
      " (" ++ x ++ ")"
    case None{}:
      ""

def ap.explain(+d: Maybe<&2, J.Json>) -> String:
  match d:
    case Some{+o}:
      ap.paren(J.js.str(o, "explanation"))
    case None{}:
      ""

# a message's step (Anthropic.step)
def ap.step.of(+m: J.Json) -> ap.Step:
  +out = ap.out(J.js.arr(m, "content"))
  +uses = ap.uses(out)
  +stop = Maybe.default(&2, String, J.js.str(m, "stop_reason"), "")
  +turn = Bool.or(String.eq(stop, "end_turn"), String.eq(stop, "tool_use"))
  +code = Bool.pick(U32, turn, Bool.pick(U32, List.is_empty(&2, ap.Use, uses), 0, 1), Bool.pick(U32, String.eq(stop, "pause_turn"), 2, 6))
  +why = Bool.pick(String, U32.is_eq(code, 6), "stopped: " ++ stop ++ ap.explain(J.js.field(m, "stop_details")), "")
  ap.Step{out, uses, ap.entries(out), code, why, 0, Us.us.meter.of(m), ""}

# an error body's why: the API's message, else the body's start (Agent.reason)
def ap.reason.of(+body: String, e: Maybe<&2, J.Json>) -> String:
  match e:
    case Some{+e}:
      Maybe.default(&2, String, J.js.str(e, "message"), String.take(body, 2000n))
    case None{}:
      String.take(body, 2000n)

def ap.reason.got(+body: String, j: Maybe<&2, J.Json>) -> String:
  match j:
    case Some{+j}:
      ap.reason.of(body, J.js.field(j, "error"))
    case None{}:
      String.take(body, 2000n)

def ap.reason(+body: String) -> String:
  ap.reason.got(body, J.js.read(body))

# a status asked again: x-should-retry says, else 408, 409, 429, 5xx
def ap.passing(+code: U32, +should: String) -> Bool:
  Bool.or(String.eq(should, "true"), Bool.and(Bool.not(String.eq(should, "false")),
    Bool.or(Bool.or(U32.is_eq(code, 408), U32.is_eq(code, 409)), Bool.or(U32.is_eq(code, 429), U32.is_ge(code, 500)))))

def ap.ok.body(m: Maybe<&2, J.Json>) -> ap.Step:
  match m:
    case Some{+j}:
      ap.step.of(j)
    case None{}:
      ap.fail("the response was not JSON", 3, 0)

# a response's step: curl failed (no connection, a timeout): busy; an HTTP
# error: busy if passing, else down; a message: its step
def ap.read(r: ap.Res) -> ap.Step:
  match r:
    case ap.Res{+exit, +code, +after, +should, +body, +err}:
      Bool.pick(ap.Step, Bool.not(U32.is_eq(exit, 0)), ap.fail(Bool.pick(String, String.is_empty(err), "curl exited " ++ U32.show(exit), err), 3, 0),
        Bool.pick(ap.Step, U32.is_eq(code, 200), ap.ok.body(J.js.read(body)),
          ap.fail("HTTP " ++ U32.show(code) ++ ": " ++ ap.reason(body), Bool.pick(U32, ap.passing(code, should), 3, 4), after)))

# Claude Code's run read into a step: no result (it could not run, or died):
# busy; a result's error: busy for a retry status, else down; an answer: its
# blocks' step, as a message of them would be
def ap.cc.why.cc(+status: U32, +why: String) -> String:
  Bool.pick(String, Bool.or(U32.is_eq(status, 401), String.contains(why, "/login")), "Claude Code is not signed in (/login signs it in, or `mugen login` in another window; this chat goes on once you have): " ++ why,
    "Claude Code: " ++ why)

# agy's (Agy.bend): not signed in (it runs on agy's own sign-in, `agy`,
# never an API key of the environment's)
def ap.cc.why.ay(+status: U32, +why: String) -> String:
  +w = String.to_lower(why)
  Bool.pick(String, Bool.or(Bool.or(U32.is_eq(status, 401), U32.is_eq(status, 403)),
      Bool.or(String.contains(w, "authentication required"), Bool.or(String.contains(w, "not logged in"), String.contains(w, "sign in")))),
    "agy is not signed in (run `agy` in another terminal to sign in with your Google account; this chat goes on once you have): " ++ why,
    "agy: " ++ why)

# codex's (Codex.bend): not signed in (it runs on its own sign-in, `codex
# login`, never an API key of the environment's)
def ap.cc.why.cx(+status: U32, +why: String) -> String:
  +w = String.to_lower(why)
  Bool.pick(String, Bool.or(U32.is_eq(status, 401), Bool.or(String.contains(w, "not logged in"), String.contains(w, "codex login"))),
    "codex is not signed in (run `codex login` in another window: an OpenAI model runs on codex's own sign-in; this chat goes on once you have): " ++ why,
    "codex: " ++ why)

# why a call on a CLI failed (wire: 2 on agy, 3 on codex, else on Claude
# Code)
def ap.cc.why.on(k: Nat, +status: U32, +why: String) -> String:
  match k:
    case 2n:
      ap.cc.why.ay(status, why)
    case 3n:
      ap.cc.why.cx(status, why)
    case _:
      ap.cc.why.cc(status, why)

def ap.cc.why(wire: U32, +status: U32, +why: String) -> String:
  ap.cc.why.on(U32.to_nat(wire), status, why)

# a failed run's stop: a refusal `fail` (6: the input's doing, asked again
# it fails alike; Claude Code 2.1.347 ends one as an error, is_error true,
# stop_reason "refusal", no status), a quota `down`, a retry status `busy`,
# else `down`. A refusal taken as `down` was asked anew every minute by a
# patient summary, forever, its job slot held (12-15: seven of eight held,
# the turn waited on summaries till mugen was restarted).
def ap.cc.stop(+stop: String, +status: U32, +why: String) -> U32:
  Bool.pick(U32, String.eq(stop, "refusal"), 6, Bool.pick(U32, Cm.cm.quota(why), 4, Bool.pick(U32, ap.passing(status, ""), 3, 4)))

def ap.cc.res(+cc: C.cc.Cfg, +exit: U32, +err: String, o: C.cc.Once) -> ap.Step:
  match o:
    case C.cc.Once{+out, C.cc.Res{got, ok, +status, +stop, +why}}:
      +said = String.take(T.tx.trim(err), 2000n)
      Bool.pick(ap.Step, Bool.not(got), ap.fail(Bool.pick(String, String.is_empty(said), C.cc.cli(cc) ++ " exited " ++ U32.show(exit), said), 3, 0),
        Bool.pick(ap.Step, ok, ap.step.of(J.JObj{[J.JKv{"content", J.JArr{out}}, J.JKv{"stop_reason", J.JStr{Bool.pick(String, String.is_empty(stop), "end_turn", stop)}}]}),
          ap.fail(ap.cc.why(C.cc.cfg.wire(cc), status, why), ap.cc.stop(stop, status, why), 0)))

# (its restriction, the run's first: Restrict.bend rx.stream)
def ap.cc.read(+cc: C.cc.Cfg, +id: String, o: S.mu.Out) -> ap.Step:
  match o:
    case S.mu.Out{+status, +out, +err}:
      ap.with.rx(ap.cc.res(cc, status, err, C.cc.once.read(id, out)), Rx.rx.stream(id, Rx.rx.wire.vendor(C.cc.cfg.wire(cc)), out))

def ap.step.stop(s: ap.Step) -> U32:
  match s:
    case ap.Step{o, u, e, stop, w, a, m, x}:
      stop

def ap.step.why(s: ap.Step) -> String:
  match s:
    case ap.Step{o, u, e, stop, w, a, m, x}:
      w

# The retries -------------------------------------------------------------------

# a busy step at try k: down once TRIES are spent
def ap.final(+s: ap.Step, +k: U32) -> Bool:
  Bool.or(Bool.not(U32.is_eq(ap.step.stop(s), 3)), U32.is_ge(k, ap.tries()))

def ap.down(s: ap.Step) -> ap.Step:
  match s:
    case ap.Step{o, u, e, +stop, w, a, m, x}:
      ap.Step{o, u, e, Bool.pick(U32, U32.is_eq(stop, 3), 4, stop), w, a, m, x}

def ap.wait.of(s: ap.Step, +k: U32) -> U32:
  match s:
    case ap.Step{o, u, e, stop, w, +a, m, x}:
      Bool.pick(U32, U32.is_gt(a, 0), a, U32.shln(1, U32.to_nat(k)))

# a busy note told without waiting: dropped if nobody has room for it
def ap.note(+notes: Chan(String), +text: String) -> IO(Unit):
  IO.bind(Poll<&1, &1, Result<&1, &1, String, Unit>, String>, Unit, Chan.try_send(String, notes, text, 0), r => IO.pure(Unit, Unit{}))

def ap.ask.system(a: ap.Ask) -> String:
  match a:
    case ap.Ask{p, sy, b, t, se, pa, th}:
      sy

def ap.pick.effort(p: ap.Pick) -> String:
  match p:
    case ap.Pick{m, e, s}:
      e

# its speed: slow, or fast (the API's fast mode; Claude Code's hidden
# --fast-mode on); Shift-Tab and /speed go round it
def ap.pick.speed(p: ap.Pick) -> String:
  match p:
    case ap.Pick{m, e, s}:
      s

def ap.pick.id(p: ap.Pick) -> String:
  match p:
    case ap.Pick{m, e, s}:
      ap.id(m)

# a Gemini model on agy with agy's own sign-in (Agy.bend); Flash-Lite and
# explicit `gemini-api:` labels run on the Gemini Developer REST API instead
def ap.gemini(+label: String) -> Bool:
  Cm.cm.is.agy(label)

# a Gemini Developer REST API model (`gemini-*-flash-lite` or `gemini-api:ID`)
def ap.gapi(+label: String) -> Bool:
  Cm.cm.is.gapi(label)

# an OpenAI model's label (gpt-6.3-astra and the like): its calls run on
# codex with codex's own sign-in (Codex.bend), whatever the chat's wire
def ap.openai(+label: String) -> Bool:
  X.cx.is(label)

# how it goes, as the status line says it after the model: the effort,
# then the speed ("xhigh slow": Claude's fast mode, OpenAI's priority
# tier); Gemini has no slow/fast mode
def ap.pick.pace(+p: ap.Pick) -> String:
  Bool.pick(String, Bool.or(ap.gemini(ap.pick.id(p)), ap.gapi(ap.pick.id(p))), ap.pick.effort(p), ap.pick.effort(p) ++ " " ++ ap.pick.speed(p))

def ap.ask.think(a: ap.Ask) -> Bool:
  match a:
    case ap.Ask{p, sy, b, t, se, pa, th}:
      th

def ap.ask.pick(a: ap.Ask) -> ap.Pick:
  match a:
    case ap.Ask{p, sy, b, t, se, pa, th}:
      p

def ap.ask.blocks(a: ap.Ask) -> List<&2, V.vw.B>:
  match a:
    case ap.Ask{p, sy, b, t, se, pa, th}:
      b

def ap.res.body(r: ap.Res) -> String:
  match r:
    case ap.Res{exit, code, after, should, body, err}:
      body

def ap.gapi.ok(o: Ga.ga.Out) -> ap.Step:
  match o:
    case Ga.ga.Out{True{}, +text, why}:
      ap.Step{[J.JObj{[J.JKv{"type", J.JStr{"text"}}, J.JKv{"text", J.JStr{text}}]}], [], [ap.Entry{"mugen", text, ""}], 0, "", 0, Ca.ca.Empty{}, ""}
    case Ga.ga.Out{False{}, text, why}:
      ap.fail(why, 6, 0)

def ap.read.gapi(r: ap.Res) -> ap.Step:
  match r:
    case ap.Res{+exit, +code, +after, +should, +body, +err}:
      Bool.pick(ap.Step, U32.is_eq(exit, 78), ap.fail(Bool.pick(String, String.is_empty(err), "missing Gemini API key", err), 4, 0),
        Bool.pick(ap.Step, Bool.not(U32.is_eq(exit, 0)), ap.fail(Bool.pick(String, String.is_empty(err), "curl exited " ++ U32.show(exit), err), 3, 0),
          Bool.pick(ap.Step, U32.is_eq(code, 200), ap.gapi.ok(Ga.ga.parse(body)),
            ap.fail("HTTP " ++ U32.show(code) ++ ": " ++ ap.reason(body), Bool.pick(U32, Cm.cm.quota(ap.reason(body)), 4, Bool.pick(U32, ap.passing(code, should), 3, 4)), after))))

# a response's restriction (Restrict.bend): a message's (a refusal, max_tokens)
# or the filter's error, on the Messages API; a Gemini answer's (gemini:
# Gemini's REST API)
def ap.rx.of(gemini: Bool, +id: String, r: ap.Res) -> Maybe<&2, Rx.rx.R>:
  match gemini r:
    case True{} ap.Res{exit, +code, after, should, +body, err}:
      Bool.pick(Maybe<&2, Rx.rx.R>, U32.is_eq(code, 200), Rx.rx.gemini.body(id, body), None{})
    case False{} ap.Res{exit, +code, after, should, +body, err}:
      Bool.pick(Maybe<&2, Rx.rx.R>, U32.is_eq(code, 200), Rx.rx.anthropic(id, Maybe.default(&2, J.Json, J.js.read(body), J.JObj{[]})), Rx.rx.ant.err(id, body))

def ap.send.gapi(+cfg: ap.Cfg, +id: String, +ctl: String, body: String) -> IO(ap.Res):
  IO.bind(S.mu.Out, ap.Res, S.mu.run("sh", Ga.ga.args(ap.cfg.curl(cfg), ap.cfg.gkey(cfg), ctl, id), body, 67108864, 960000), o => IO.pure(ap.Res, ap.res(o)))

def ap.try.mode(gapi: Bool, on: Bool) -> Nat:
  match gapi on:
    case True{} _:
      2n
    case False{} True{}:
      1n
    case False{} False{}:
      0n

# one try: direct Gemini REST API (2), CLI (1: Claude Code, agy or codex),
# or Anthropic Messages API by curl (0)
def ap.try.on(mode: Nat, +cfg: ap.Cfg, +a: ap.Ask, +id: String, +fast: Bool, +ctl: String, +body: String) -> IO(ap.Step):
  match mode:
    case 2n:
      +gbody = Ga.ga.body(id, ap.pick.effort(ap.ask.pick(a)), ap.cfg.max(cfg), ap.ask.system(a), ap.ask.blocks(a))
      do IO<ap.Step>:
        +r : ap.Res <- ap.send.gapi(cfg, id, ctl, gbody)
        Unit <- Us.us.keep.gapi(C.cc.cfg.run(ap.cfg.cc(cfg)), ctl, Cm.cm.gapi.id(id), ap.res.body(r))
        return ap.with.rx(ap.read.gapi(r), ap.rx.of(True{}, Cm.cm.gapi.id(id), r))
    case 1n:
      IO.bind(S.mu.Out, ap.Step, C.cc.once(ap.cfg.cc(cfg), id, ap.pick.effort(ap.ask.pick(a)), fast, ap.ask.system(a), ap.ask.blocks(a), ctl), o => IO.pure(ap.Step, ap.cc.read(ap.cfg.cc(cfg), id, o)))
    case _:
      do IO<ap.Step>:
        +r : ap.Res <- ap.send(cfg, id, fast, ctl, body)
        Unit <- Us.us.keep.api(C.cc.cfg.run(ap.cfg.cc(cfg)), ctl, id, Bool.not(String.contains(body, "\"role\":\"assistant\"")), ap.res.body(r))
        return ap.with.rx(ap.read(r), ap.rx.of(False{}, id, r))

# One step: the request sent, asked again while busy, TRIES in all, each
# wait told as a thought on `notes` (Agent.step); a stop (ctl) ends it at the
# next try or within a wait. v: what comes next (this loop's previous verdict
# as a parameter: no mutual recursion): 0 a try, if no stop came; 4 the try;
# 1 the end (the last step `s`, try k); 2 a wait; 3 stopped.
def ap.step.go(n: Nat, v: Nat, +cfg: ap.Cfg, +a: ap.Ask, +id: String, +fast: Bool, +body: String, +notes: Chan(String), +ctl: String, +k: U32, +s: ap.Step) -> IO(ap.Step):
  match n v:
    case 0n _:
      IO.pure(ap.Step, ap.down(s))
    case 1n+f 0n:
      do IO<ap.Step>:
        st : Bool <- ap.stopped(ctl)
        ap.step.go(f, Bool.pick(Nat, st, 3n, 4n), cfg, a, id, fast, body, notes, ctl, k, s)
    case 1n+f 4n:
      do IO<ap.Step>:
        +s2 : ap.Step <- ap.try.on(ap.try.mode(ap.gapi(id), C.cc.on(ap.cfg.cc(cfg))), cfg, a, id, fast, ctl, body)
        st : Bool <- ap.stopped(ctl)
        ap.step.go(f, Bool.pick(Nat, st, 3n, Bool.pick(Nat, ap.final(s2, k), 1n, 2n)), cfg, a, id, fast, body, notes, ctl, k, s2)
    case 1n+f 1n:
      IO.pure(ap.Step, ap.down(s))
    case 1n+f 3n:
      IO.pure(ap.Step, ap.fail("stopped", 5, 0))
    case 1n+f _:
      +w = ap.wait.of(s, k)
      +ms = (w * ap.cfg.unit(cfg) : U32)
      do IO<ap.Step>:
        Unit <- ap.note(notes, "The AI service is busy: asking again in " ++ U32.show(w) ++ " s.")
        Unit <- ap.nap(U32.to_nat((U32.div(ms, 250) + 2 : U32)), True{}, ms, ctl)
        ap.step.go(f, 0n, cfg, a, id, fast, body, notes, ctl, (k + 1 : U32), s)

# the body, for curl only
def ap.body.if(on: Bool, +cfg: ap.Cfg, +a: ap.Ask, its: List<&2, ap.Item>) -> String:
  match on:
    case True{}:
      ""
    case False{}:
      ap.body(cfg, a, its)

# the settings of a call on its model: on a Gemini model, agy's wire with
# its own sign-in (Code.bend cc.gem); on an OpenAI model, codex's with its
# own sign-in (cc.cdx); else c's
def ap.cfg.on(gem: Bool, c: ap.Cfg) -> ap.Cfg:
  match gem c:
    case True{} ap.Cfg{curl, url, max, web, unit, cc, gkey}:
      ap.Cfg{curl, url, max, web, unit, C.cc.gem(cc), gkey}
    case False{} x:
      x

def ap.cfg.cx(openai: Bool, c: ap.Cfg) -> ap.Cfg:
  match openai c:
    case True{} ap.Cfg{curl, url, max, web, unit, cc, gkey}:
      ap.Cfg{curl, url, max, web, unit, C.cc.cdx(cc), gkey}
    case False{} x:
      x

def ap.cfg.for(c: ap.Cfg, +p: ap.Pick) -> ap.Cfg:
  ap.cfg.cx(ap.openai(ap.pick.id(p)), ap.cfg.on(ap.gemini(ap.pick.id(p)), c))

# a step of a call: its body sent, as often as busy calls for; on a Gemini
# model, on agy with its own sign-in (ap.cfg.for), or direct Gemini REST API
def ap.step(cfg0: ap.Cfg, +a: ap.Ask, its: List<&2, ap.Item>, +notes: Chan(String), +ctl: String) -> IO(ap.Step):
  +p = ap.ask.pick(a)
  +cfg = ap.cfg.for(cfg0, p)
  +id = ap.pick.id(p)
  ap.step.go(Nat.add(Nat.mul(U32.to_nat(ap.tries()), 4n), 4n), 0n, cfg, a, id, ap.fast(p), ap.body.if(Bool.or(ap.gapi(id), C.cc.on(ap.cfg.cc(cfg))), cfg, a, its), notes, ctl, 1, ap.fail(ap.busy.text(), 3, 0))
