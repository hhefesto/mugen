
import Base
import ./Sys.bend as S
import ./Json.bend as J

# Emacs: what an Emacs asks of the mugen of a data dir (emacs/mugen.el, M-x
# mugen: a buffer to write mugen's messages in, beside mugen's own input).
# Each ask is a JSON object in a file of its own in run/emacs/in/, written
# as .NAME first and renamed to NAME.json once whole, so mugen only ever
# reads whole ones; NAME is the time it was asked (zero-padded), so mu.ls's
# order is the asks' order. mugen (Hub.bend hb.em.watch) looks there five
# times a second, reads each ask, deletes its file, and does it: a message
# as if typed and sent, the others as mugen's own keys do (C-g, C-s,
# Shift-Tab). On the full screen an Emacs may also write the input itself
# (emacs mode, Screen.bend: its text shown as the input, mugen's own text
# kept aside till it ends), and while it does the screen keeps
# run/emacs/driven ("pid N"), which the Emacs reads to know. That mugen
# reads Emacs at all it says in run/state.json ("emacs": 1, this way's
# version).
#
# Every def is prefixed `em.`.

# the way's version, in run/state.json
def em.version() -> U32:
  1

# Asks ------------------------------------------------------------------------------
#
# What the field "do" names, with the other fields it reads:
#   hello  {pid}          an Emacs came (its process), to drive the input later
#   bye    {pid}          it went (its buffer killed, Emacs left)
#   drive  {on, pid}      emacs mode on (that Emacs writes the input) or off
#   draft  {text, at}     the text written in Emacs so far, the cursor `at`
#                         code points into it
#   send   {text}         a message (a /command too), as if typed and sent
#   stop, now             C-g (the turn stopped), C-s (the waiting messages
#                         sent now)
#   velocity {to}         Shift-Tab: the other speed, or the one `to` names
# Any other is Bad, kept for the hint: what it asked.
type em.Ask is Data:
  em.Hello{pid: U32}
  em.Bye{pid: U32}
  em.Drive{on: Bool, pid: U32}
  em.Draft{text: String, at: Nat}
  em.Send{text: String}
  em.Stop{}
  em.Now{}
  em.Velocity{to: String}
  em.Bad{what: String}

def em.str(+j: J.Json, +k: String) -> String:
  Maybe.default(&2, String, J.js.str(j, k), "")

def em.pid(+j: J.Json) -> U32:
  U32.from_nat(Maybe.default(&2, Nat, J.js.num(j, "pid"), 0n))

# what "do" names: 1 hello, 2 bye, 3 drive, 4 draft, 5 send, 6 stop, 7 now,
# 8 velocity, 0 none of them
def em.code(+d: String) -> Nat:
  Bool.pick(Nat, String.eq(d, "hello"), 1n, Bool.pick(Nat, String.eq(d, "bye"), 2n, Bool.pick(Nat, String.eq(d, "drive"), 3n,
    Bool.pick(Nat, String.eq(d, "draft"), 4n, Bool.pick(Nat, String.eq(d, "send"), 5n, Bool.pick(Nat, String.eq(d, "stop"), 6n,
      Bool.pick(Nat, String.eq(d, "now"), 7n, Bool.pick(Nat, String.eq(d, "velocity"), 8n, 0n))))))))

def em.of(k: Nat, +j: J.Json, +d: String) -> em.Ask:
  match k:
    case 1n:
      em.Hello{em.pid(j)}
    case 2n:
      em.Bye{em.pid(j)}
    case 3n:
      em.Drive{Maybe.default(&2, Bool, J.js.bool(j, "on"), False{}), em.pid(j)}
    case 4n:
      em.Draft{em.str(j, "text"), Maybe.default(&2, Nat, J.js.num(j, "at"), String.length(em.str(j, "text")))}
    case 5n:
      em.Send{em.str(j, "text")}
    case 6n:
      em.Stop{}
    case 7n:
      em.Now{}
    case 8n:
      em.Velocity{em.str(j, "to")}
    case _:
      em.Bad{Bool.pick(String, String.is_empty(d), "an ask with no \"do\"", d)}

def em.read.of(m: Maybe<&2, J.Json>, +raw: String) -> em.Ask:
  match m:
    case Some{+j}:
      +d = em.str(j, "do")
      em.of(em.code(d), j, d)
    case None{}:
      em.Bad{"no JSON: " ++ String.take(raw, 40n)}

# an ask's file's text, read
def em.read(+raw: String) -> em.Ask:
  em.read.of(J.js.read(raw), raw)

# The files ---------------------------------------------------------------------------

def em.dir(+dir: String) -> String:
  dir ++ "/run/emacs"

def em.in(+dir: String) -> String:
  em.dir(dir) ++ "/in"

def em.driven(+dir: String) -> String:
  em.dir(dir) ++ "/driven"

# whether a name in run/emacs/in is a whole ask's (NAME.json; .NAME is one
# still being written)
def em.whole(+n: String) -> Bool:
  Bool.and(String.ends_with(n, ".json"), Bool.not(String.starts_with(n, ".")))

# its text read, the file deleted: the ask it holds (none if it can't be read)
def em.got(r: Result<&1, &1, U32 & String, String>, +acc: List<&2, em.Ask>) -> List<&2, em.Ask>:
  match r:
    case Done{+t}:
      List.append(&2, em.Ask, acc, [em.read(t)])
    case Fail{e}:
      acc

def em.one(whole: Bool, +path: String, +acc: List<&2, em.Ask>) -> IO(List<&2, em.Ask>):
  match whole:
    case True{}:
      do IO<List<&2, em.Ask>>:
        r : Result<&1, &1, U32 & String, String> <- S.mu.read_file(path)
        u : Result<&1, &1, U32 & String, Unit> <- S.mu.unlink(path)
        return em.got(r, acc)
    case False{}:
      IO.pure(List<&2, em.Ask>, acc)

def em.take.go(ns: List<&2, String>, +d: String, +acc: List<&2, em.Ask>) -> IO(List<&2, em.Ask>):
  match ns:
    case []:
      IO.pure(List<&2, em.Ask>, acc)
    case +n <> rest:
      IO.bind(List<&2, em.Ask>, List<&2, em.Ask>, em.one(em.whole(n), d ++ "/" ++ n, acc), +acc2 => em.take.go(rest, d, acc2))

def em.take.ls(r: Result<&1, &1, U32 & String, List<&2, String>>, +d: String) -> IO(List<&2, em.Ask>):
  match r:
    case Done{ns}:
      em.take.go(ns, d, [])
    case Fail{e}:
      IO.pure(List<&2, em.Ask>, [])

# the asks waiting, oldest first, their files deleted
def em.take(+dir: String) -> IO(List<&2, em.Ask>):
  +d = em.in(dir)
  IO.bind(Result<&1, &1, U32 & String, List<&2, String>>, List<&2, em.Ask>, S.mu.ls(d), r => em.take.ls(r, d))

# Velocity ----------------------------------------------------------------------------
#
# The chat's velocity is its effort and its speed ("xhigh slow"). The effort
# is how long Claude thinks before it answers (Claude Code's --effort, the
# API's output_config), low to max; /effort sets it, /effort next goes
# round. The speed is how fast the answer's tokens come: slow (the usual)
# or fast (the API's fast mode, Claude Code's --fast-mode; more per token).
# Shift-Tab goes round the speed (the user, 11-22: "Shift-Tab to change
# speeds, not effort level"), so at xhigh it goes xhigh slow, xhigh fast,
# xhigh slow; the effort stays.

def em.efforts() -> List<&2, String>:
  ["low", "medium", "high", "xhigh", "max"]

def em.next.go(es: List<&2, String>, +e: String, +first: String) -> String:
  match es:
    case []:
      first
    case +x <> +rest:
      Bool.pick(String, String.eq(x, e), Maybe.default(&2, String, List.get(&2, String, rest, 0n), first), em.next.go(rest, e, first))

# the effort after e, round; after one that isn't one of them, the first
def em.next(+e: String) -> String:
  em.next.go(em.efforts(), e, "low")

def em.known(xs: List<&2, String>, +x: String) -> Bool:
  match xs:
    case []:
      False{}
    case +y <> t:
      Bool.or(String.eq(x, y), em.known(t, x))

# what an effort means for the answers, a few words
def em.feel(+e: String) -> String:
  Bool.pick(String, String.eq(e, "low"), "fastest answers, the least thinking",
    Bool.pick(String, String.eq(e, "medium"), "quick answers, some thinking",
      Bool.pick(String, String.eq(e, "high"), "thinks more, answers slower",
        Bool.pick(String, String.eq(e, "xhigh"), "thinks much more, slower still",
          Bool.pick(String, String.eq(e, "max"), "thinks the most, the slowest answers", "")))))

def em.speeds() -> List<&2, String>:
  ["slow", "fast"]

# the speed after sp, round (Shift-Tab); after one that isn't one, slow
def em.speed.next(+sp: String) -> String:
  em.next.go(em.speeds(), sp, "slow")

# what a speed means for the answers, a few words
def em.speed.feel(+sp: String) -> String:
  Bool.pick(String, String.eq(sp, "slow"), "the usual pace and price",
    Bool.pick(String, String.eq(sp, "fast"), "fast mode: the answer comes faster, each token costs more", ""))

# Models ------------------------------------------------------------------------------
#
# The models /model offers in its list: Claude's (on Claude Code or --api),
# Gemini's (on Google's Antigravity CLI, agy, with agy's own sign-in:
# Agy.bend) and OpenAI's (on OpenAI's Codex CLI, codex, with its own
# sign-in: Codex.bend; after the others, whose numbers stay); /model NAME
# still takes any other model id as it is.

type em.Md is Data:
  em.Md{id: String, desc: String}

def em.md.id(m: em.Md) -> String:
  match m:
    case em.Md{i, d}:
      i

def em.md.desc(m: em.Md) -> String:
  match m:
    case em.Md{i, d}:
      d

def em.gemini(+model: String) -> Bool:
  Bool.or(String.starts_with(model, "gemini-"), String.starts_with(model, "gemini-api:"))

def em.models() -> List<&2, em.Md>:
  [em.Md{"opus-5.5", "Claude Opus 5.5 \u{b7} deepest reasoning (low..max)"},
   em.Md{"sonnet-5.5", "Claude Sonnet 5.5 \u{b7} fast & capable (low..max)"},
   em.Md{"haiku-5.5", "Claude Haiku 5.5 \u{b7} lightest Claude (low..max)"},
   em.Md{"gemini-4-carbon", "Gemini 4 Carbon \u{b7} flagship agentic \u{b7} agy sign-in (low..high)"},
   em.Md{"gemini-4-neon", "Gemini 4 Neon \u{b7} deep reasoning \u{b7} agy sign-in (low..xhigh)"},
   em.Md{"gemini-4-hydrogen", "Gemini 4 Hydrogen \u{b7} fast & sharp \u{b7} agy sign-in (low..xhigh)"},
   em.Md{"gemini-4-argon", "Gemini 4 Argon \u{b7} orchestrator \u{b7} agy sign-in (low..high)"},
   em.Md{"gemini-3.8-flash", "Gemini 3.8 Flash \u{b7} fast 3.8 \u{b7} agy sign-in (low..high)"},
   em.Md{"gemini-3.1-pro", "Gemini 3.1 Pro \u{b7} 3.1 pro \u{b7} agy sign-in (low, high)"},
   em.Md{"fable-5.2", "Claude Fable 5.2 \u{b7} toughest challenges \u{b7} usage credits (low..max)"},
   em.Md{"gpt-6.3-astra", "GPT-6.3 Astra \u{b7} OpenAI's most capable \u{b7} codex sign-in (low..max)"},
   em.Md{"gpt-6.2-sol", "GPT-6.2 Sol \u{b7} OpenAI's fast go-to \u{b7} codex sign-in (low..max)"},
   em.Md{"gpt-6-luna", "GPT-6 Luna \u{b7} OpenAI's light one \u{b7} codex sign-in (low..max)"}]

# the efforts a model has: Claude's low..max, and OpenAI's the same (codex
# has them all for each); Gemini's as agy models lists them (Agy.bend
# ay.efforts)
def em.efforts.gem(+model: String) -> List<&2, String>:
  Bool.pick(List<&2, String>, Bool.or(String.starts_with(model, "gemini-4-neon"), String.starts_with(model, "gemini-4-hydrogen")), ["low", "medium", "high", "xhigh"],
    Bool.pick(List<&2, String>, String.starts_with(model, "gemini-3.1-pro"), ["low", "high"], ["low", "medium", "high"]))

def em.efforts.for(+model: String) -> List<&2, String>:
  Bool.pick(List<&2, String>, em.gemini(model), em.efforts.gem(model), em.efforts())

def em.next.for(+model: String, +e: String) -> String:
  +es = em.efforts.for(model)
  em.next.go(es, e, Maybe.default(&2, String, List.get(&2, String, es, 0n), "low"))

def em.rank(+e: String) -> Nat:
  Bool.pick(Nat, String.eq(e, "low"), 1n, Bool.pick(Nat, String.eq(e, "medium"), 2n, Bool.pick(Nat, String.eq(e, "high"), 3n,
    Bool.pick(Nat, String.eq(e, "xhigh"), 4n, Bool.pick(Nat, String.eq(e, "max"), 5n, 0n)))))

def em.under(es: List<&2, String>, +r: Nat, +best: String, +first: String) -> String:
  match es:
    case []:
      Bool.pick(String, String.is_empty(best), first, best)
    case +e <> t:
      em.under(t, r, Bool.pick(String, Bool.not(Nat.is_lt(r, em.rank(e))), e, best), Bool.pick(String, String.is_empty(first), e, first))

# the effort kept when switching to `model`: one `model` actually has
def em.effort.fit(+model: String, +e: String) -> String:
  +r = em.rank(e)
  Bool.pick(String, Nat.is_eq(r, 0n), e, em.under(em.efforts.for(model), r, "", ""))

def em.ids.of(ms: List<&2, em.Md>) -> List<&2, String>:
  match ms:
    case []:
      []
    case m <> rest:
      em.md.id(m) <> em.ids.of(rest)

# the labels of /model's list (spawn's `model` takes one of them)
def em.ids() -> List<&2, String>:
  em.ids.of(em.models())

def em.md.id.of(m: Maybe<&2, em.Md>) -> Maybe<&2, String>:
  match m:
    case Some{x}:
      Some{em.md.id(x)}
    case None{}:
      None{}

def em.model.num(n: Maybe<&2, Nat>) -> Maybe<&2, String>:
  match n:
    case Some{0n}:
      None{}
    case Some{1n+k}:
      em.md.id.of(List.get(&2, em.Md, em.models(), k))
    case None{}:
      None{}

# "1".."9" -> the model at that 1-based place in em.models()
def em.model.at(+s: String) -> Maybe<&2, String>:
  em.model.num(Nat.read(s))

def em.model.index.go(ms: List<&2, em.Md>, hit: Bool, +id: String, +i: Nat) -> Nat:
  match ms hit:
    case _ True{}:
      i
    case Nil{} False{}:
      0n
    case +m <> rest False{}:
      +same = String.eq(em.md.id(m), id)
      em.model.index.go(rest, same, id, Bool.pick(Nat, same, i, Nat.add(i, 1n)))

def em.model.index(+id: String) -> Nat:
  em.model.index.go(em.models(), False{}, id, 0n)

# Summary models /compactor offers (cross-platform: Claude, OpenAI, paid
# Gemini Developer REST API, and agy). `/compactor NAME[:EFFORT]` also takes
# any model id directly.
def em.compactors() -> List<&2, em.Md>:
  [em.Md{"auto", "Follow chat vendor (haiku-5.5 on Claude & Gemini, gpt-6-luna on OpenAI)"},
   em.Md{"haiku-5.5", "Claude Haiku 5.5 \u{b7} Claude sign-in or --api"},
   em.Md{"gpt-6-luna", "GPT-6 Luna \u{b7} codex sign-in"},
   em.Md{"gemini-2.5-flash-lite", "Gemini 2.5 Flash-Lite \u{b7} Paid Gemini API key"},
   em.Md{"gemini-3.1-flash-lite", "Gemini 3.1 Flash-Lite \u{b7} Paid Gemini API key"},
   em.Md{"gemini-3.5-flash-lite", "Gemini 3.5 Flash-Lite \u{b7} Paid Gemini API key"},
   em.Md{"gemini-4-hydrogen", "Gemini 4 Hydrogen \u{b7} agy sign-in (shared quota)"},
   em.Md{"sonnet-5.5", "Claude Sonnet 5.5 \u{b7} Claude sign-in or --api"}]

def em.compactor.num(n: Maybe<&2, Nat>) -> Maybe<&2, String>:
  match n:
    case Some{0n}:
      None{}
    case Some{1n+k}:
      em.md.id.of(List.get(&2, em.Md, em.compactors(), k))
    case None{}:
      None{}

def em.compactor.at(+s: String) -> Maybe<&2, String>:
  em.compactor.num(Nat.read(s))

def em.compactor.index(+id: String) -> Nat:
  em.model.index.go(em.compactors(), False{}, id, 0n)
