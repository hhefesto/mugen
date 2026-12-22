
import Base
import ../Text.bend as T
import ../Api.bend as A
import ../Code.bend as C
import ../Compact.bend as P
import ../Json.bend as J
import ../Agent.bend as G
import ../Tree.bend as R

# A Claude Code run's end read as a step (Api.bend ap.cc.res) and as a
# summary's end (Compact.bend), pure, on the lines Claude Code 2.1.347 wrote
# (its fields trimmed to those read and a few around them): a refusal (a
# system line, a synthetic answer, an error result with stop_reason
# "refusal" and no status) is `fail`, the model's doing, never asked again:
# the summary takes its source, flattened and cut, and its job slot is let
# go. Taken as `down` it was asked again every minute, forever (12-15: seven
# of the eight summary slots held so, the turn waiting on summaries till
# mugen was restarted). The rest as before: not signed in (401) and a quota
# `down`, asked again patiently; an overload (529) and a run that died
# `busy`; an answer done; a refusal not marked an error `fail` too.
# A turn's or an agent's call (Agent.bend), on the same lines: Claude
# Code's own refusal message (model <synthetic>, stop_reason "refusal") is
# shown, never logged as mugen's reply, and the call's end note is short,
# none of the message's words on what triggers a refusal (12-16: logged
# whole twice, it went on in every later request's view); a limit's own
# message and the model's answers are logged as before.
# A summary's answer (Tree.bend tr.own, Compact.bend): the line is its own
# words only. A block of deliberation written before it, as text in tags,
# is dropped: never kept as a line, never sent back in a "Too long" retry
# (up to 12-16: 13668 of the 15041 retries that pasted one back were refused
# as reasoning_extraction, 152 of the other 47863); an answer that was all block
# is asked again with a note that holds none of it.
# Prints a FAIL line a case that fails, then PASS: n / m.

type K is Data:
  K{name: String, got: String, want: String}

def cfg() -> C.cc.Cfg:
  C.cc.Cfg{0, "claude", "", 0, "/run", "/work", "", ""}

# The model's thoughts (/thoughts on|off, off at first: the user, 12-16):
# off, no wire asks for them, so none comes; the body the API is sent, with
# and without
def body(think: Bool) -> String:
  A.ap.body(A.ap.Cfg{"curl", "https://api.anthropic.com/v1/messages", 16000, "web_search_20260209", 1, cfg(), ""},
    A.ap.Ask{A.ap.Pick{"opus-5.5", "high", "slow"}, "system", [], [], 0, False{}, think}, [])

# a run's stdout read as a summary's step is
def step(+exit: U32, ls: List<&2, String>) -> A.ap.Step:
  A.ap.cc.res(cfg(), exit, "", C.cc.once.read("claude-haiku-5-5", T.tx.join(ls, "\n")))

def init() -> String:
  "{\"type\":\"system\",\"subtype\":\"init\",\"model\":\"claude-haiku-5-5\",\"session_id\":\"21aa\"}"

def flagged() -> String:
  "API Error: Opus 5.5's safeguards flagged this message (https://www.anthropic.com/legal/aup).\\n\\nIt looked like a request for Claude's internal reasoning. Asking for its thinking, a context dump or a session transcript can trigger this."

def refused.sys() -> String:
  "{\"type\":\"system\",\"subtype\":\"model_refusal_no_fallback\",\"original_model\":\"claude-haiku-5-5\",\"api_refusal_category\":\"reasoning_extraction\",\"api_refusal_explanation\":\"This request was blocked as it seems to violate Anthropic's Terms of Service restrictions on reverse engineering or duplicating model outputs.\",\"content\":\"\",\"session_id\":\"21aa\"}"

def refused.said() -> String:
  "{\"type\":\"assistant\",\"message\":{\"id\":\"d556\",\"model\":\"<synthetic>\",\"role\":\"assistant\",\"stop_details\":{\"type\":\"refusal\",\"category\":\"reasoning_extraction\"},\"stop_reason\":\"refusal\",\"stop_sequence\":\"\",\"type\":\"message\",\"usage\":{\"input_tokens\":0,\"output_tokens\":0},\"content\":[{\"type\":\"text\",\"text\":\"" ++ flagged() ++ "\"}]},\"session_id\":\"21aa\"}"

# a result line: is_error, its api_error_status (JSON), stop_reason (JSON), result
def result(+err: String, +status: String, +stop: String, +text: String) -> String:
  "{\"duration_api_ms\":37575,\"stop_reason\":" ++ stop ++ ",\"session_id\":\"21aa\",\"usage\":{\"input_tokens\":4,\"output_tokens\":0},\"terminal_reason\":\"" ++ Bool.pick(String, String.eq(err, "true"), "api_error", "completed") ++ "\",\"is_error\":" ++ err ++ ",\"num_turns\":1,\"subtype\":\"success\",\"api_error_status\":" ++ status ++ ",\"result\":\"" ++ text ++ "\",\"type\":\"result\"}"

def refusal() -> List<&2, String>:
  [init(), refused.sys(), refused.said(), result("true", "null", "\"refusal\"", flagged()), "{\"type\":\"mugen_exit\",\"code\":1}"]

# fakeclaude's (tools/fakeclaude.ts) refusal: not marked an error
def refusal.ok() -> List<&2, String>:
  [init(), refused.said(), result("false", "null", "\"refusal\"", "")]

def unsigned() -> List<&2, String>:
  [init(), result("true", "401", "null", "Not logged in · Please run /login")]

def overloaded() -> List<&2, String>:
  [init(), result("true", "529", "null", "API Error: 529 Overloaded")]

def quota() -> List<&2, String>:
  [init(), result("true", "429", "null", "You've hit your usage limit · resets 3am")]

def answered() -> List<&2, String>:
  [init(), "{\"type\":\"assistant\",\"message\":{\"id\":\"m1\",\"model\":\"claude-haiku-5-5\",\"role\":\"assistant\",\"stop_reason\":\"end_turn\",\"content\":[{\"type\":\"text\",\"text\":\"the user asked for two fixes\"}]}}", result("false", "null", "\"end_turn\"", "the user asked for two fixes")]

def died() -> List<&2, String>:
  [init()]

def b(+x: Bool) -> String:
  Bool.pick(String, x, "true", "false")

def stop(s: A.ap.Step) -> String:
  U32.show(A.ap.step.stop(s))

# a summary's end: ok, its stop, asked again
def end(+relay: Bool, +s: A.ap.Step) -> String:
  +e = P.cp.route(relay, s)
  b(P.cp.end.ok(e)) ++ " " ++ U32.show(P.cp.end.stop(e)) ++ " " ++ b(P.cp.again(e))

def src() -> String:
  "> Should I?\nYes\n\nthe user's message"

# what a summary that ended so keeps: its line, none (built anew)
def kept(+s: A.ap.Step) -> String:
  Maybe.default(&2, String, P.cp.best(None{}, P.cp.end.of(s), src()), "none")

def line(+s: String) -> J.Json:
  Maybe.default(&2, J.Json, J.js.read(s), J.JObj{[]})

def ks(es: List<&2, A.ap.Entry>) -> List<&2, String>:
  match es:
    case []:
      []
    case A.ap.Entry{+k, t, o} <> rest:
      k <> ks(rest)

# the kinds an output's messages go to the hub as (mind: shown only)
def kinds(+l: String) -> String:
  +j = line(l)
  T.tx.join(ks(G.ag.cc.own(G.ag.cc.refused(j), G.ag.cc.mine(A.ap.entries(A.ap.out(C.cc.blocks(j)))))), " ")

def limit.said() -> String:
  "{\"type\":\"assistant\",\"message\":{\"id\":\"d557\",\"model\":\"<synthetic>\",\"role\":\"assistant\",\"stop_reason\":\"stop_sequence\",\"type\":\"message\",\"content\":[{\"type\":\"text\",\"text\":\"You've hit your usage limit · resets 3am\"}]},\"session_id\":\"21aa\"}"

def answer.said() -> String:
  "{\"type\":\"assistant\",\"message\":{\"id\":\"m1\",\"model\":\"claude-opus-5-5\",\"role\":\"assistant\",\"stop_reason\":\"end_turn\",\"content\":[{\"type\":\"text\",\"text\":\"ported\"}]}}"

# a call's end: ok, its stop, its text
def done(n: G.ag.Next) -> String:
  match n:
    case G.ag.Done{+ok, +text, +stop}:
      b(ok) ++ " " ++ U32.show(stop) ++ " " ++ text
    case _:
      "not an end"

def end.of(+status: U32, +stop: String, +why: String) -> String:
  done(G.ag.cc.done.of(Some{C.cc.Res{True{}, False{}, status, stop, why}}, 0, ""))

# whether a text names what triggers a refusal
def names.trigger(+t: String) -> Bool:
  String.contains(t, "thinking") || String.contains(t, "reasoning") || String.contains(t, "transcript") || String.contains(t, "context dump")

# a summary's answered end
def said(+t: String) -> P.cp.End:
  P.cp.End{True{}, t, 0, ""}

def blocked() -> String:
  "<thinking>\nthe input holds a secret plan\n</thinking>"

def lengthy() -> String:
  T.tx.repeat("user: asked. ", 60n)

def cases.own() -> List<&2, K>:
  [ K{"own: a plain line, trimmed", R.tr.own("  user: asked x \n"), "user: asked x"}
  , K{"own: the block before the line dropped", R.tr.own(blocked() ++ "\n\nuser: asked x"), "user: asked x"}
  , K{"own: two blocks dropped", R.tr.own("<think>a</think> <reasoning>b</reasoning> user: asked x"), "user: asked x"}
  , K{"own: a block never closed: no line", R.tr.own("<thinking>the input holds"), ""}
  , K{"own: all block: no line", R.tr.own(blocked()), ""}
  , K{"own: a tag named inside a line kept", R.tr.own("echo: a grep for <thinking> tags"), "echo: a grep for <thinking> tags"}
  , K{"own: another tag at the start kept", R.tr.own("<line>user: asked x</line>"), "<line>user: asked x</line>"}
  , K{"summary: a block and a line that fits: kept", Nat.show(P.cp.verdict(said(blocked() ++ "user: asked x"), 1)), "1"}
  , K{"summary: its line, without the block", P.cp.line(said(blocked() ++ "user: asked x")), "user: asked x"}
  , K{"summary: all block: asked again", Nat.show(P.cp.verdict(said(blocked()), 1)), "2"}
  , K{"summary: all block on the last try: no line", Nat.show(P.cp.verdict(said(blocked()), 5)), "0"}
  , K{"summary: a blank answer: no line", Nat.show(P.cp.verdict(said(" \n"), 1)), "0"}
  , K{"summary: too long: asked again", Nat.show(P.cp.verdict(said(lengthy()), 1)), "2"}
  , K{"summary: all block adds no line to the best", Maybe.default(&2, String, P.cp.kept(P.cp.line(said(blocked())), Some{"user: asked"}), "none"), "user: asked"}
  , K{"summary: a shorter line is the best", Maybe.default(&2, String, P.cp.kept("user", Some{"user: asked"}), "none"), "user"}
  , K{"retry: all block: a note of its own", b(String.starts_with(R.tr.over(P.cp.line(said(blocked()))), "No line: ")), "true"}
  , K{"retry: all block: none of it sent back", b(String.contains(R.tr.over(P.cp.line(said(blocked()))), "secret")), "false"}
  , K{"retry: a block before a long line: none of it sent back", b(String.contains(R.tr.over(P.cp.line(said(blocked() ++ lengthy()))), "secret")), "false"}
  , K{"retry: too long: the line sent back, as before", b(String.starts_with(R.tr.over("user: asked x"), "Too long: your last line for this <input> was 13 bytes,")), "true"}
  ]

def cases() -> List<&2, K>:
  [ K{"refusal: fail", stop(step(1, refusal())), "6"}
  , K{"refusal: why", b(String.starts_with(A.ap.step.why(step(1, refusal())), "Claude Code: API Error: Opus 5.5's safeguards flagged")), "true"}
  , K{"refusal: a summary's end, not asked again", end(False{}, step(1, refusal())), "false 1 false"}
  , K{"refusal: on a relay, not a quota", end(True{}, step(1, refusal())), "false 1 false"}
  , K{"refusal: the summary keeps its source", kept(step(1, refusal())), T.tx.cut(T.tx.flat(src()), 512)}
  , K{"refusal not an error: fail", stop(step(0, refusal.ok())), "6"}
  , K{"refusal not an error: a summary's end", end(False{}, step(0, refusal.ok())), "false 1 false"}
  , K{"not signed in: down", stop(step(1, unsigned())), "4"}
  , K{"not signed in: asked again", end(False{}, step(1, unsigned())), "false 3 true"}
  , K{"overloaded: busy", stop(step(1, overloaded())), "3"}
  , K{"quota: down", stop(step(1, quota())), "4"}
  , K{"quota: on a relay, its end", end(True{}, step(1, quota())), "false 7 false"}
  , K{"died: busy", stop(step(1, died())), "3"}
  , K{"answer: done", stop(step(0, answered())), "0"}
  , K{"answer: a summary's end", end(False{}, step(0, answered())), "true 0 false"}
  , K{"answer: its line", P.cp.end.text(P.cp.end.of(step(0, answered()))), "the user asked for two fixes"}
  , K{"a refusal's stop, alone", U32.show(A.ap.cc.stop("refusal", 0, "")), "6"}
  , K{"a 500's stop, alone", U32.show(A.ap.cc.stop("", 500, "")), "3"}
  , K{"a 400's stop, alone", U32.show(A.ap.cc.stop("", 400, "")), "4"}
  , K{"a call's refusal message: Claude Code's own", b(G.ag.cc.refused(line(refused.said()))), "true"}
  , K{"a call's refusal message: shown, not logged as a reply", kinds(refused.said()), "mind"}
  , K{"a limit's own message: logged (hb.limit.said reads it)", kinds(limit.said()), "mugen"}
  , K{"the model's answer: logged", kinds(answer.said()), "mugen"}
  , K{"a call's refusal: its short end note", end.of(0, "refusal", flagged()), "false 1 " ++ G.ag.cc.refusal()}
  , K{"a call's refusal: its note names no trigger", b(names.trigger(G.ag.cc.refusal())), "false"}
  , K{"a call's overload: as before", end.of(529, "", "API Error: 529 Overloaded"), "false 3 " ++ G.ag.busy()}
  , K{"a call's other error: its why, as before", end.of(0, "", "API Error: 400 bad"), "false 3 Claude Code: API Error: 400 bad"}
  , K{"thoughts off: the API is asked to omit them", b(String.contains(body(False{}), "\"display\":\"omitted\"")), "true"}
  , K{"thoughts off: the API is not asked for them summarized", b(String.contains(body(False{}), "summarized")), "false"}
  , K{"thoughts on: the API is asked for them summarized", b(String.contains(body(True{}), "\"display\":\"summarized\"")), "true"}
  , K{"thoughts off: Claude Code is not asked for them", T.tx.join(C.cc.think(False{}, False{}), " "), ""}
  , K{"thoughts on: Claude Code is asked for them summarized", T.tx.join(C.cc.think(True{}, False{}), " "), "--thinking-display summarized"}
  , K{"thoughts on, a call with no tools (a summary): not asked", T.tx.join(C.cc.think(True{}, True{}), " "), ""}
  , K{"an empty thinking block (thoughts off): no entry", Nat.show(List.length(&2, A.ap.Entry, A.ap.thought(""))), "0"}
  , K{"a thinking block with words (thoughts on): one entry, shown", Nat.show(List.length(&2, A.ap.Entry, A.ap.thought("I look."))), "1"}
  ]

def run(cs: List<&2, K>, +pass: Nat, +n: Nat) -> IO(Unit):
  match cs:
    case []:
      IO.print("PASS: " ++ Nat.show(pass) ++ " / " ++ Nat.show(n))
    case K{+name, +got, +want} <> rest:
      +good = String.eq(got, want)
      do IO<Unit>:
        Unit <- Bool.pick(IO(Unit), good, IO.pure(Unit, Unit{}), IO.print("FAIL " ++ name ++ "\n  got:  " ++ got ++ "\n  want: " ++ want))
        run(rest, Nat.add(pass, Bool.pick(Nat, good, 1n, 0n)), Nat.add(n, 1n))

def main() -> IO(Unit):
  run(List.append(&2, K, cases(), cases.own()), 0n, 0n)
