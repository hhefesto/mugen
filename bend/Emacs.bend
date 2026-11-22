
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
