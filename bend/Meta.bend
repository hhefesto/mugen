
import Base
import ./Text.bend as T
import ./Json.bend as J
import ./MetaPrompts.bend as Pr

# Meta: Metamorphism Design (/meta), pure: a codebase rebuilt from its laws,
# in two steps, each a fresh agent on the model the user picks. Step 1, the
# catamorphism: an agent reads PATH and distills what it defines into Bend
# laws in a new dir beside it, PATH-laws (LAWSDIR: Spec.bend, LAWS.bend,
# README.md, flake.nix); PATH stays as it is. Step 2, the anamorphism: a
# blind agent, told to read LAWSDIR alone, builds the implementation there
# (impl/, PROOF.bend). `/meta [MODEL] PATH [AIMS]` runs both: the hub starts
# step 2 when step 1's report ends with LAWS READY and LAWSDIR has LAWS.bend
# and README.md (Hub.bend hb.meta.*, from the agent's end). `/meta laws`
# runs step 1 alone, `/meta build LAWSDIR` step 2 alone. Each step's run is
# kept in the data dir's run/meta/NAME (NAME the agent's): this module says
# what a /meta's words ask, the record, when step 1 is ready, and the texts;
# the hub reads and writes the files and starts the agents.
#
# Every def is prefixed `mt.`.

# a /meta's words: what is wrong with them ("" nothing), the steps (0n both,
# the laws then the build; 1n the laws alone; 2n the build alone), the
# model ("" the chat's), the codebase (none for the build alone: its PATH
# is the laws' dir), the laws' dir, the user's aims ("" none)
type mt.Ask is Data:
  mt.Ask{err: String, step: Nat, model: String, path: String, laws: String, aims: String}

# a step's run, kept in run/meta/NAME: its step ("laws" or "build"), what
# follows it ("build": step 2 once this one is ready; "" nothing), the
# model, the codebase, the laws' dir, the aims, and the agent that followed
# it ("" none yet)
type mt.Rec is Data:
  mt.Rec{step: String, next: String, model: String, path: String, laws: String, aims: String, by: String}

def mt.ask.err(a: mt.Ask) -> String:
  match a:
    case mt.Ask{e, k, m, p, l, x}:
      e

def mt.ask.step(a: mt.Ask) -> Nat:
  match a:
    case mt.Ask{e, k, m, p, l, x}:
      k

def mt.ask.model(a: mt.Ask) -> String:
  match a:
    case mt.Ask{e, k, m, p, l, x}:
      m

def mt.ask.path(a: mt.Ask) -> String:
  match a:
    case mt.Ask{e, k, m, p, l, x}:
      p

def mt.ask.laws(a: mt.Ask) -> String:
  match a:
    case mt.Ask{e, k, m, p, l, x}:
      l

def mt.ask.aims(a: mt.Ask) -> String:
  match a:
    case mt.Ask{e, k, m, p, l, x}:
      x

def mt.rec.step(r: mt.Rec) -> String:
  match r:
    case mt.Rec{s, n, m, p, l, x, b}:
      s

def mt.rec.next(r: mt.Rec) -> String:
  match r:
    case mt.Rec{s, n, m, p, l, x, b}:
      n

def mt.rec.model(r: mt.Rec) -> String:
  match r:
    case mt.Rec{s, n, m, p, l, x, b}:
      m

def mt.rec.path(r: mt.Rec) -> String:
  match r:
    case mt.Rec{s, n, m, p, l, x, b}:
      p

def mt.rec.laws(r: mt.Rec) -> String:
  match r:
    case mt.Rec{s, n, m, p, l, x, b}:
      l

def mt.rec.aims(r: mt.Rec) -> String:
  match r:
    case mt.Rec{s, n, m, p, l, x, b}:
      x

def mt.rec.by(r: mt.Rec) -> String:
  match r:
    case mt.Rec{s, n, m, p, l, x, b}:
      b

# The words ----------------------------------------------------------------------

# the first word of s (up to a space)
def mt.word(s: String, +acc: String) -> String:
  match s:
    case SNil{}:
      String.reverse(acc)
    case SCon{Chr{32}, t}:
      String.reverse(acc)
    case SCon{c, t}:
      mt.word(t, SCon{c, acc})

# what follows the word w at s's front
def mt.after(+s: String, +w: String) -> String:
  T.tx.trim(String.drop(s, String.length(w)))

def mt.has(xs: List<&2, String>, +x: String) -> Bool:
  match xs:
    case []:
      False{}
    case +y <> t:
      Bool.or(String.eq(x, y), mt.has(t, x))

# the first label that is w and a version (`opus` the first `opus-...`),
# "" none
def mt.short(ids: List<&2, String>, +w: String) -> String:
  match ids:
    case []:
      ""
    case +i <> rest:
      Bool.pick(String, String.starts_with(i, w ++ "-"), i, mt.short(rest, w))

# the model a word names, of /model's labels (ids): the label itself, or
# its short name (`opus`, `fable`, `sonnet`); "" no model
def mt.model(+ids: List<&2, String>, +w: String) -> String:
  Bool.pick(String, mt.has(ids, w), w, mt.short(ids, w))

# the step a first word names: 1n `laws`, 2n `build`, else 0n (none named:
# both)
def mt.step.of(+w: String) -> Nat:
  Bool.pick(Nat, String.eq(w, "laws"), 1n, Bool.pick(Nat, String.eq(w, "build"), 2n, 0n))

def mt.slashes(s: String) -> String:
  match s:
    case SNil{}:
      SNil{}
    case SCon{Chr{47}, t}:
      mt.slashes(t)
    case SCon{c, t}:
      SCon{c, t}

# a path without the slashes it ends with ("/" alone: "")
def mt.strip(+p: String) -> String:
  String.reverse(mt.slashes(String.reverse(p)))

# a path as written, absolute: `~` and `~/...` from home, `/...` as it is,
# else from cwd (the directory mugen started in; `.` is it, `./x` is x)
def mt.abs(+home: String, +cwd: String, +p: String) -> String:
  Bool.pick(String, String.eq(p, "~"), home,
    Bool.pick(String, String.starts_with(p, "~/"), home ++ String.drop(p, 1n),
      Bool.pick(String, String.starts_with(p, "/"), p,
        Bool.pick(String, String.eq(p, "."), cwd,
          cwd ++ "/" ++ Bool.pick(String, String.starts_with(p, "./"), String.drop(p, 2n), p)))))

def mt.usage() -> String:
  "/meta needs a path: /meta [laws|build] [MODEL] PATH [AIMS] (/help meta)."

# What a /meta's words ask (rest: what follows `/meta`, trimmed): `laws` or
# `build` first names one step; then a model, a label of /model's list
# (ids) or its short name; then PATH, the codebase (the laws' dir for
# `build`); the rest is the user's aims. The laws' dir is PATH-laws.
def mt.parse(+ids: List<&2, String>, +home: String, +cwd: String, +rest: String) -> mt.Ask:
  +w1 = mt.word(rest, "")
  +k = mt.step.of(w1)
  +r1 = Bool.pick(String, Nat.is_eq(k, 0n), rest, mt.after(rest, w1))
  +w2 = mt.word(r1, "")
  +m = mt.model(ids, w2)
  +r2 = Bool.pick(String, String.is_empty(m), r1, mt.after(r1, w2))
  +w3 = mt.word(r2, "")
  +path = mt.strip(mt.abs(home, cwd, w3))
  +err = Bool.pick(String, String.is_empty(w3), mt.usage(), Bool.pick(String, String.is_empty(path), "/meta takes a directory other than /.", ""))
  mt.Ask{err, k, m, path, Bool.pick(String, Nat.is_eq(k, 2n), path, path ++ "-laws"), mt.after(r2, w3)}

# why a /meta can't start ("" it can), given what is there: the codebase
# (path), the laws' dir (laws), its LAWS.bend (lb). Step 1 writes a new
# laws' dir, never over one; step 2 builds on one with its laws.
def mt.ask.why.on(k: Nat, +a: mt.Ask, +path: Bool, +laws: Bool, +lb: Bool) -> String:
  match k:
    case 2n:
      Bool.pick(String, lb, "", "/meta build: " ++ mt.ask.laws(a) ++ " has no LAWS.bend (step 2 builds on a laws' dir; step 1 makes one: /meta laws PATH).")
    case _:
      Bool.pick(String, Bool.not(path), "/meta: there is no " ++ mt.ask.path(a) ++ ".",
        Bool.pick(String, laws, "/meta: " ++ mt.ask.laws(a) ++ " is there already, and step 1 writes a new one, never over one: move it away, or build on it with /meta build " ++ mt.ask.laws(a) ++ ".", ""))

def mt.ask.why(+a: mt.Ask, +path: Bool, +laws: Bool, +lb: Bool) -> String:
  Bool.pick(String, String.is_empty(mt.ask.err(a)), mt.ask.why.on(mt.ask.step(a), a, path, laws, lb), mt.ask.err(a))

# The steps ----------------------------------------------------------------------

def mt.ready.mark() -> String:
  "LAWS READY"

def mt.line.go(s: String, +acc: String) -> String:
  match s:
    case SNil{}:
      acc
    case SCon{Chr{10}, t}:
      acc
    case SCon{c, t}:
      mt.line.go(t, SCon{c, acc})

# a text's last line that is not blank, trimmed
def mt.last.line(+text: String) -> String:
  T.tx.trim(mt.line.go(String.reverse(T.tx.trim(text)), ""))

def mt.last(rs: List<&2, String>, +d: String) -> String:
  match rs:
    case []:
      d
    case +r <> t:
      mt.last(t, r)

# Why step 1 is not ready ("" it is), from its agent's end: stopped, its
# last call failed, its report not ending with LAWS READY, the laws' dir
# without LAWS.bend or README.md (laws, readme: there)
def mt.why(+stop: Bool, +replies: List<&2, String>, +laws: Bool, +readme: Bool, +dir: String) -> String:
  +last = mt.last(replies, "")
  Bool.pick(String, stop, "it was stopped",
    Bool.pick(String, String.starts_with(last, "failed: "), "its call failed",
      Bool.pick(String, Bool.not(String.eq(mt.last.line(last), mt.ready.mark())), "its report doesn't end with " ++ mt.ready.mark(),
        Bool.pick(String, Bool.not(laws), dir ++ " has no LAWS.bend",
          Bool.pick(String, Bool.not(readme), dir ++ " has no README.md", "")))))

# the task of a step: 1n step 1's (the laws), else step 2's (the build)
def mt.task.of(k: Nat, +path: String, +laws: String, +aims: String) -> String:
  match k:
    case 1n:
      Pr.pr.meta.laws(path, laws, aims)
    case _:
      Pr.pr.meta.build(laws, aims)

# the task of the agent a /meta starts: step 1's, unless it is the build alone
def mt.task(+a: mt.Ask) -> String:
  mt.task.of(Bool.pick(Nat, Nat.is_eq(mt.ask.step(a), 2n), 2n, 1n), mt.ask.path(a), mt.ask.laws(a), mt.ask.aims(a))

# the record of the agent a /meta starts
def mt.rec.of(+a: mt.Ask) -> mt.Rec:
  +k = mt.ask.step(a)
  mt.Rec{Bool.pick(String, Nat.is_eq(k, 2n), "build", "laws"), Bool.pick(String, Nat.is_eq(k, 0n), "build", ""), mt.ask.model(a), mt.ask.path(a), mt.ask.laws(a), mt.ask.aims(a), ""}

# step 2's record, after step 1's
def mt.rec.built(r: mt.Rec) -> mt.Rec:
  match r:
    case mt.Rec{s, n, m, p, l, x, b}:
      mt.Rec{"build", "", m, p, l, x, ""}

# step 1's record once step 2 started: nothing follows it now, `by` did
def mt.rec.with.by(r: mt.Rec, +by: String) -> mt.Rec:
  match r:
    case mt.Rec{s, n, m, p, l, x, b}:
      mt.Rec{s, "", m, p, l, x, by}

# step 2's task, after step 1's
def mt.rec.task(+r: mt.Rec) -> String:
  Pr.pr.meta.build(mt.rec.laws(r), mt.rec.aims(r))

# The record's file ----------------------------------------------------------------

def mt.rec.write(r: mt.Rec) -> String:
  match r:
    case mt.Rec{s, n, m, p, l, x, b}:
      J.js.write(J.JObj{[J.JKv{"step", J.JStr{s}}, J.JKv{"next", J.JStr{n}}, J.JKv{"model", J.JStr{m}}, J.JKv{"path", J.JStr{p}}, J.JKv{"laws", J.JStr{l}}, J.JKv{"aims", J.JStr{x}}, J.JKv{"by", J.JStr{b}}]}) ++ "\n"

def mt.str(+j: J.Json, +k: String) -> String:
  Maybe.default(&2, String, J.js.str(j, k), "")

def mt.rec.of.json(m: Maybe<&2, J.Json>) -> Maybe<&2, mt.Rec>:
  match m:
    case Some{+j}:
      Bool.pick(Maybe<&2, mt.Rec>, String.is_empty(mt.str(j, "laws")), None{}, Some{mt.Rec{mt.str(j, "step"), mt.str(j, "next"), mt.str(j, "model"), mt.str(j, "path"), mt.str(j, "laws"), mt.str(j, "aims"), mt.str(j, "by")}})
    case None{}:
      None{}

# a record's text read (not JSON, or no laws' dir in it: none)
def mt.rec.read(+text: String) -> Maybe<&2, mt.Rec>:
  mt.rec.of.json(J.js.read(text))

# the record's file read: none when there is none (an agent no /meta started)
def mt.rec.got(r: Result<&1, &1, U32 & String, String>) -> Maybe<&2, mt.Rec>:
  match r:
    case Done{+t}:
      mt.rec.read(t)
    case Fail{e}:
      None{}

# The texts --------------------------------------------------------------------------

def mt.on(+model: String) -> String:
  Bool.pick(String, String.is_empty(model), "on the chat's model", "on " ++ model)

def mt.aims.said(+aims: String) -> String:
  Bool.pick(String, String.is_empty(aims), "", "\n\nThe user's aims: " ++ aims)

# the chat's note of a /meta started (by step: 0n both, 1n the laws, 2n the
# build), its agent `name`
def mt.started.on(k: Nat, +name: String, +on: String, +path: String, +laws: String) -> String:
  match k:
    case 0n:
      "The user started " ++ name ++ ", step 1 of Metamorphism Design (/meta), a fresh agent " ++ on ++ ": it distills " ++ path ++ " into Bend laws in " ++ laws ++ ", and leaves " ++ path ++ " as it is. When its report ends with LAWS READY and " ++ laws ++ " has LAWS.bend and README.md, mugen starts step 2: a blind agent " ++ on ++ " that builds an implementation from " ++ laws ++ " alone."
    case 1n:
      "The user started " ++ name ++ ", step 1 of Metamorphism Design (/meta laws), a fresh agent " ++ on ++ ": it distills " ++ path ++ " into Bend laws in " ++ laws ++ ", and leaves " ++ path ++ " as it is. Step 2 waits for /meta build " ++ laws ++ "."
    case _:
      "The user started " ++ name ++ ", step 2 of Metamorphism Design (/meta build), a blind agent " ++ on ++ ": it builds an implementation from the laws in " ++ laws ++ " alone (impl/ and PROOF.bend there)."

def mt.started(+name: String, +a: mt.Ask) -> String:
  mt.started.on(mt.ask.step(a), name, mt.on(mt.ask.model(a)), mt.ask.path(a), mt.ask.laws(a)) ++ mt.aims.said(mt.ask.aims(a))

# after step 1's report: step 2 started, its agent `name`
def mt.built(+r: mt.Rec, +name: String) -> String:
  "\n\nMetamorphism Design: step 1 is ready (LAWS READY, and " ++ mt.rec.laws(r) ++ " has LAWS.bend and README.md), so step 2 started: " ++ name ++ ", a blind agent " ++ mt.on(mt.rec.model(r)) ++ " that builds an implementation from " ++ mt.rec.laws(r) ++ " alone."

# after step 1's report: step 2 not started, and why
def mt.not.built(+r: mt.Rec, +why: String) -> String:
  "\n\nMetamorphism Design: step 2 did not start: " ++ why ++ ". It starts when this agent reports again with all of it, or by /meta build " ++ Bool.pick(String, String.is_empty(mt.rec.model(r)), "", mt.rec.model(r) ++ " ") ++ mt.rec.laws(r) ++ "."
