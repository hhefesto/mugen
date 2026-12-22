
import Base
import ./Text.bend as T
import ./Json.bend as J
import ./Tree.bend as R
import ./View.bend as V
import ./Api.bend as A
import ./Memory.bend as M
import ./Compactor.bend as Cm

# Compact: a compaction job run (Memory.ts build): its blocks asked of the
# compactor, patient (an outage only delays it), till a line fits, TRIES lines
# at most, the shortest kept. Each try sends the job's blocks, never a try's
# words or thoughts; one after a line too long adds only where the limit cuts
# it (Tree.bend tr.over). No line (a refusal: its input's doing): its source
# flattened and cut. The hub runs one per job and logs the line it answers.
#
# Every def is prefixed `cp.` (a program's defs share one namespace).

def cp.tries() -> U32:
  5

# A call's end (AskAI.ts End): answered, its text (the replies, each a
# paragraph); else why, and whose doing it was: 0 ours (no key), 1 the
# model's (a refusal or stop reason: `fail`), 2 a stop (`lost`), 3 the
# vendor's (`down`). rx: a restriction of the answer's (Restrict.bend; ""
# none), the first of the job's tries: the hub notes it in the chat.
type cp.End is Data:
  cp.End{ok: Bool, text: String, stop: U32, rx: String}

def cp.replies(es: List<&2, A.ap.Entry>) -> List<&2, String>:
  match es:
    case []:
      []
    case A.ap.Entry{+k, t, o} <> rest:
      List.append(&2, String, Bool.pick(List<&2, String>, String.eq(k, "mugen"), [t], []), cp.replies(rest))

def cp.end.of(s: A.ap.Step) -> cp.End:
  match s:
    case A.ap.Step{out, uses, es, +stop, +why, after, m, +rx}:
      Bool.pick(cp.End, U32.is_le(stop, 2), cp.End{True{}, T.tx.join(cp.replies(es), "\n\n"), 0, rx},
        cp.End{False{}, Bool.pick(String, U32.is_eq(stop, 4), A.ap.busy.text(), why), Bool.pick(U32, U32.is_eq(stop, 4), 3, Bool.pick(U32, U32.is_eq(stop, 5), 2, 1)), rx})

def cp.end.ok(e: cp.End) -> Bool:
  match e:
    case cp.End{ok, t, s, x}:
      ok

def cp.end.stop(e: cp.End) -> U32:
  match e:
    case cp.End{ok, t, s, x}:
      s

def cp.end.text(e: cp.End) -> String:
  match e:
    case cp.End{ok, t, s, x}:
      t

def cp.end.rx(e: cp.End) -> String:
  match e:
    case cp.End{ok, t, s, x}:
      x

# a try's end, with the first restriction of the tries before it (rx)
def cp.end.after(e: cp.End, +rx: String) -> cp.End:
  match e:
    case cp.End{ok, t, s, +x}:
      cp.End{ok, t, s, Bool.pick(String, String.is_empty(rx), x, rx)}

# asked anew, a minute later, while not answered, but by the model or a stop
# (AskAI.ask patient)
def cp.again(+e: cp.End) -> Bool:
  Bool.not(cp.end.ok(e)) && U32.is_eq(cp.end.stop(e), 3)

# Only the hub knows whether there is another Relay stage. On that
# route a hard quota ends this attempt instead of an infinite busy retry.
def cp.route(+relay: Bool, +s: A.ap.Step) -> cp.End:
  +hit = relay && U32.is_eq(A.ap.step.stop(s), 4) && Cm.cm.quota(A.ap.step.why(s))
  Bool.pick(cp.End, hit, cp.End{False{}, A.ap.step.why(s), 7, A.ap.step.rx(s)}, cp.end.of(s))

def cp.nap(b: Bool, +cfg: A.ap.Cfg, +ctl: String) -> IO(Unit):
  match b:
    case True{}:
      +ms = (A.ap.again() * A.ap.cfg.unit(cfg) : U32)
      A.ap.nap(U32.to_nat((U32.div(ms, 250) + 2 : U32)), True{}, ms, ctl)
    case False{}:
      IO.pure(Unit, Unit{})

# a patient call of these blocks, no tools (one with none takes no step but
# its own: a pause_turn, no server tool running, ends it as done)
def cp.call.go(n: Nat, again: Bool, +relay: Bool, +cfg: A.ap.Cfg, +a: A.ap.Ask, +notes: Chan(String), +ctl: String, +e: cp.End) -> IO(cp.End):
  match n again:
    case 0n _:
      IO.pure(cp.End, e)
    case 1n+f False{}:
      IO.pure(cp.End, e)
    case 1n+f True{}:
      do IO<cp.End>:
        s : A.ap.Step <- A.ap.step(cfg, a, [A.ap.User{A.ap.ask.blocks(a)}], notes, ctl)
        +e2 : cp.End = cp.route(relay, s)
        Unit <- cp.nap(cp.again(e2), cfg, ctl)
        +st : Bool <- A.ap.stopped(ctl)
        cp.call.go(f, Bool.and(Bool.not(st), cp.again(e2)), relay, cfg, a, notes, ctl, Bool.pick(cp.End, st, cp.End{False{}, "stopped", 2, ""}, e2))

def cp.call.ctl(+relay: Bool, +cfg: A.ap.Cfg, +a: A.ap.Ask, +notes: Chan(String), +ctl: String) -> IO(cp.End):
  cp.call.go(U32.to_nat(4294967295), True{}, relay, cfg, a, notes, ctl, cp.End{False{}, "", 0, ""})

def cp.call(+cfg: A.ap.Cfg, +a: A.ap.Ask, +notes: Chan(String)) -> IO(cp.End):
  cp.call.ctl(False{}, cfg, a, notes, "")

# The tries ---------------------------------------------------------------------

def cp.shorter(+a: String, b: Maybe<&2, String>) -> String:
  match b:
    case None{}:
      a
    case Some{+x}:
      Bool.pick(String, U32.is_lt(T.tx.bytes(a), T.tx.bytes(x)), a, x)

# what a job ends with: its line (None: cut by a stop, to build anew)
def cp.best(b: Maybe<&2, String>, +e: cp.End, +text: String) -> Maybe<&2, String>:
  match b:
    case Some{x}:
      Some{x}
    case None{}:
      Bool.pick(Maybe<&2, String>, Bool.and(Bool.not(cp.end.ok(e)), Bool.not(U32.is_eq(cp.end.stop(e), 1))), None{},
        Some{T.tx.cut(T.tx.flat(text), R.tr.node())})

# an answer's line: its own words only (Tree.bend tr.own: no block of
# deliberation written before it)
def cp.line(+e: cp.End) -> String:
  R.tr.own(cp.end.text(e))

# 0: no line (stop; an empty answer; none after the last try); 1: a line to
# keep, the last; 2: to ask again: one too long, or an answer with words
# but no line of its own (all of it deliberation)
def cp.verdict(+e: cp.End, +t: U32) -> Nat:
  +line = cp.line(e)
  +last = U32.is_eq(t, cp.tries())
  +none = String.is_empty(line)
  +blank = String.is_empty(T.tx.trim(cp.end.text(e)))
  Bool.pick(Nat, Bool.or(Bool.not(cp.end.ok(e)), Bool.or(blank, Bool.and(none, last))), 0n,
    Bool.pick(Nat, none, 2n,
      Bool.pick(Nat, Bool.or(U32.is_le(T.tx.bytes(line), R.tr.node()), last), 1n, 2n)))

# the shortest line so far, with a try's: an answer with no line adds none
def cp.kept(+line: String, +best: Maybe<&2, String>) -> Maybe<&2, String>:
  Bool.pick(Maybe<&2, String>, String.is_empty(line), best, Some{cp.shorter(line, best)})

def cp.with(a: A.ap.Ask, bs: List<&2, V.vw.B>) -> A.ap.Ask:
  match a:
    case A.ap.Ask{p, sy, b, t, se, pa, th}:
      A.ap.Ask{p, sy, bs, t, se, pa, th}

# try t ended e, judged v; best: the shortest line so far; rx: the job's
# restriction (cp.End's)
type cp.Outcome is Data:
  cp.Outcome{quota: Bool, line: Maybe<&2, String>, rx: String}

def cp.out(+best: Maybe<&2, String>, +e: cp.End, +text: String) -> cp.Outcome:
  cp.Outcome{U32.is_eq(cp.end.stop(e), 7), cp.best(best, e, text), cp.end.rx(e)}

def cp.tries.go(n: Nat, v: Nat, +relay: Bool, +cfg: A.ap.Cfg, +a: A.ap.Ask, +notes: Chan(String), +ctl: String, +blocks: List<&2, V.vw.B>, +text: String, +t: U32, +e: cp.End, +best: Maybe<&2, String>) -> IO(cp.Outcome):
  match n v:
    case 0n _:
      IO.pure(cp.Outcome, cp.out(best, e, text))
    case 1n+k 0n:
      IO.pure(cp.Outcome, cp.out(best, e, text))
    case 1n+k 1n:
      IO.pure(cp.Outcome, cp.Outcome{False{}, Some{cp.shorter(cp.line(e), best)}, cp.end.rx(e)})
    case 1n+k _:
      +line = cp.line(e)
      +b2 = cp.kept(line, best)
      +t2 = (t + 1 : U32)
      do IO<cp.Outcome>:
        +e1 : cp.End <- cp.call.ctl(relay, cfg, cp.with(a, List.append(&2, V.vw.B, blocks, [V.vw.B{R.tr.over(line), False{}}])), notes, ctl)
        +e2 : cp.End = cp.end.after(e1, cp.end.rx(e))
        cp.tries.go(k, cp.verdict(e2, t2), relay, cfg, a, notes, ctl, blocks, text, t2, e2, b2)

# a job's line: its blocks asked of the compactor on `pick` with the chat's
# system prompt, no tools; ctl stops it when the chat switches vendor
def cp.build.ctl(+relay: Bool, +cfg: A.ap.Cfg, +pick: A.ap.Pick, +system: String, +notes: Chan(String), +ctl: String, job: M.me.Job) -> IO(cp.Outcome):
  match job:
    case M.me.Job{l, i, +blocks, +text}:
      +a = {A.ap.Ask{pick, system, blocks, [], 0, True{}, False{}} : A.ap.Ask}
      do IO<cp.Outcome>:
        +e : cp.End <- cp.call.ctl(relay, cfg, a, notes, ctl)
        cp.tries.go(6n, cp.verdict(e, 1), relay, cfg, a, notes, ctl, blocks, text, 1, e, None{})

def cp.out.line(o: cp.Outcome) -> Maybe<&2, String>:
  match o:
    case cp.Outcome{q, l, x}:
      l

def cp.out.rx(o: cp.Outcome) -> String:
  match o:
    case cp.Outcome{q, l, x}:
      x

def cp.build(+cfg: A.ap.Cfg, +pick: A.ap.Pick, +system: String, +notes: Chan(String), job: M.me.Job) -> IO(Maybe<&2, String>):
  IO.bind(cp.Outcome, Maybe<&2, String>, cp.build.ctl(False{}, cfg, pick, system, notes, "", job), o => IO.pure(Maybe<&2, String>, cp.out.line(o)))
