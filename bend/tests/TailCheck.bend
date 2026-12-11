
import Base
import ../Sys.bend as S
import ../Json.bend as J
import ../Ev.bend as E
import ../Edit.bend as D
import ../Spell.bend as Sp
import ../Store.bend as St
import ../Tail.bend as Ta
import ../Screen.bend as Sc

# An agent's tab read from its log's end (Tail.bend, Store.bend
# st.agent.tail and st.agent.rest, Screen.bend's The agent's tab), on logs
# written here (wide characters among their lines, so a tail starts inside
# one too): the tail read at every byte of a small log, its whole lines and
# the rest's, one after the other, the whole log's entries, never more than
# asked read; a tab on a log longer than a switch reads, its tail at once,
# the rest read in the background and put before it (with a call the tab
# took meanwhile), the whole log's blocks, the tail's keeping their ids; a
# second switch while the rest is read, an answer of no load under way, a
# tab left before its rest came; a log no longer than a switch reads, whole
# at once with no rest. The laws (LAWS.bend) prove the lines' part; this
# runs the files, the parse and the screen. Prints a FAIL line a case that
# fails, then PASS: n / m. Its argument: a dir to write in (made).

type T is Data:
  T{name: String, got: String, want: String}

def yes(b: Bool) -> String:
  match b:
    case True{}:
      "yes"
    case False{}:
      "no"

# The logs ---------------------------------------------------------------------

def root(+i: Nat, +kind: String, +text: String) -> St.st.Root:
  St.st.Root{U32.from_nat(i), kind, text, 0, "2026-12-11T00:00:00.000Z", None{}, False{}}

def answer(every: Bool, +i: Nat) -> List<&2, St.st.Root>:
  match every:
    case True{}:
      [root(i, "mugen", "answer " ++ Nat.show(i) ++ ": ok ✓")]
    case False{}:
      []

# n rounds: a call, what it said (wide), an answer every fifth
def rounds(n: Nat, +i: Nat, +pad: Nat) -> List<&2, St.st.Root>:
  match n:
    case 0n:
      []
    case 1n+p:
      +s = Nat.show(i)
      +r = {[root(i, "tool", "{\"name\":\"shell\",\"n\":" ++ s ++ "}"), root(i, "echo", "out " ++ s ++ " " ++ String.repeat("ë日🎉 ", pad))] : List<&2, St.st.Root>}
      List.concat(&2, St.st.Root, [r, answer(Nat.is_eq(Nat.mod(i, 5n), 0n), i), rounds(p, Nat.add(i, 1n), pad)])

def entries(+n: Nat, +pad: Nat) -> List<&2, St.st.Root>:
  List.concat(&2, St.st.Root, [[root(0n, "note", "fresh subagent"), root(0n, "user", "the task: ünï 日本 🎉")], rounds(n, 1n, pad), [root(0n, "tool", "a call still running")]])

def text(rs: List<&2, St.st.Root>) -> String:
  match rs:
    case []:
      ""
    case r <> rest:
      J.js.write(St.st.root.json(r)) ++ "\n" ++ text(rest)

def put(+path: String, +t: String) -> IO(Unit):
  IO.bind(Result<&1, &1, U32 & String, Unit>, Unit, S.mu.save(path, t, 0), r => IO.pure(Unit, Unit{}))

# Store: the tail at every byte ------------------------------------------------

def tail.size(m: Maybe<&2, St.st.Tail>) -> Nat:
  match m:
    case Some{+t}:
      Nat.sub(St.st.tail.size(t), St.st.tail.from(t))
    case None{}:
      0n

def tail.got(m: Maybe<&2, St.st.Tail>, +rest: List<&2, St.st.Root>) -> String:
  match m:
    case Some{+t}:
      text(List.append(&2, St.st.Root, rest, St.st.tail.rs(t)))
    case None{}:
      "none"

def tail.size0(m: Maybe<&2, St.st.Tail>) -> Nat:
  match m:
    case Some{+t}:
      St.st.tail.size(t)
    case None{}:
      0n

def tail.m(m: Maybe<&2, St.st.Tail>) -> Nat:
  match m:
    case Some{+t}:
      St.st.tail.m(t)
    case None{}:
      0n

# at every `most` from k down to 0: the rest's entries then the tail's,
# and the bytes read
def at(k: Nat, +dir: String, +name: String, +whole: String, +acc: List<&2, T>) -> IO(List<&2, T>):
  match k:
    case 0n:
      IO.pure(List<&2, T>, acc)
    case 1n+(+most):
      do IO<List<&2, T>>:
        +m : Maybe<&2, St.st.Tail> <- St.st.agent.tail(dir, name, most)
        rest : List<&2, St.st.Root> <- St.st.agent.rest(dir, name, tail.size0(m), tail.m(m))
        +t1 : T = T{"tail at most " ++ Nat.show(most) ++ ": the rest's, then its, the whole's", tail.got(m, rest), whole}
        +t2 : T = T{"tail at most " ++ Nat.show(most) ++ ": never more read", yes(Nat.is_le(tail.size(m), most)), "yes"}
        at(most, dir, name, whole, t1 <> t2 <> acc)

# The screen -------------------------------------------------------------------

def state(+hub: Chan(E.ev.Ev), +me: Chan(Sc.sc.In), +dir: String, +focus: String) -> Sc.sc.S:
  Sc.sc.S{Sc.sc.Cf{hub, me, "/home/u", dir ++ "/history", dir}, D.ed.new([]), Sc.sc.Tr{[], 16777216, 0, [], Sc.sc.An{0, 0, 0}, [], [], 0},
    Sc.sc.Tm{80, 24, 2, True{}, 0}, Sc.sc.idle(), Sc.sc.U{0n, 0n, "", False{}, False{}, focus, Sc.sc.fd.none(), 0n}, Sc.sc.sel.none([]), Sp.sp.new(), Sc.sc.em.none(), Sc.sc.cp.none()}

def blk.show(b: Sc.sc.Blk) -> String:
  match b:
    case Sc.sc.Blk{i, who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      who ++ "|" ++ k ++ "|" ++ t ++ "|" ++ r ++ "|" ++ tn ++ "\n"

def blks.show(bs: List<&2, Sc.sc.Blk>) -> String:
  match bs:
    case []:
      ""
    case b <> rest:
      blk.show(b) ++ blks.show(rest)

def ids(bs: List<&2, Sc.sc.Blk>) -> String:
  match bs:
    case []:
      ""
    case b <> rest:
      Nat.show(U32.to_nat(Sc.sc.blk.id(b))) ++ " " ++ ids(rest)

def waits(p: Poll<&1, &1, Maybe<&1, Sc.sc.In>, Unit>) -> String:
  match p:
    case Wait{u}:
      "nothing"
    case Ready{m}:
      "something"

# A screen's state is near the most words a def or a continuation takes
# (247), so each step below holds one: what is checked of it is taken
# (from its sc.Tr) before the next step consumes it.

# the whole log's blocks, as a switch read them whole
def whole.of(big: List<&2, St.st.Root>) -> List<&2, Sc.sc.Blk>:
  Sc.sc.ag.blks(big, "Big", Sc.sc.blind.sgr(), 0, [])

def blk.show0(b: Sc.sc.Blk) -> String:
  match b:
    case Sc.sc.Blk{i, who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      who ++ "|" ++ k ++ "|" ++ t ++ "|" ++ r ++ "\n"

# the blocks but their colours
def blks.show0(bs: List<&2, Sc.sc.Blk>) -> String:
  match bs:
    case []:
      ""
    case b <> rest:
      blk.show0(b) ++ blks.show0(rest)

def blk.tn(b: Sc.sc.Blk) -> String:
  match b:
    case Sc.sc.Blk{i, who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      tn

# their colours
def tns(bs: List<&2, Sc.sc.Blk>) -> String:
  match bs:
    case []:
      ""
    case b <> rest:
      blk.tn(b) ++ "," ++ tns(rest)

def tr.pend(+t: Sc.sc.Tr) -> String:
  yes(Sc.sc.ld.pend(Sc.sc.tr.ld(t)))

# the next message to the screen, taken
def recv.on(+s: Sc.sc.S) -> IO(Sc.sc.S):
  do IO<Sc.sc.S>:
    m : Maybe<&1, Sc.sc.In> <- Chan.recv(Sc.sc.In, Sc.sc.cf.me(Sc.sc.cf(s)))
    Sc.sc.on(s, m)

# the tab left before its rest came
def scr.left(+s: Sc.sc.S, +acc: List<&2, T>) -> IO(List<&2, T>):
  +t = Sc.sc.tr(s)
  IO.pure(List<&2, T>, T{"the tab left before its rest came: the rest dropped", Sc.sc.tr.ag(t) ++ "|" ++ Nat.show(List.length(&2, Sc.sc.Blk, Sc.sc.tr.abs(t))) ++ "|" ++ tr.pend(t), "|0|no"} <> acc)

# two switches, two rests; then a switch, the tab left, its rest
def scr.twice(+s: Sc.sc.S, +big: List<&2, St.st.Root>, +acc: List<&2, T>) -> IO(List<&2, T>):
  +t = Sc.sc.tr(s)
  +ts = {[T{"two switches, two rests: the whole log's blocks once", blks.show(Sc.sc.tr.abs(t)), blks.show(whole.of(big))},
    T{"two switches, two rests: nothing more to come", tr.pend(t), "no"}] : List<&2, T>}
  do IO<List<&2, T>>:
    +s1 : Sc.sc.S <- Sc.sc.ag.load(1n, s)
    +s2 : Sc.sc.S <- Sc.sc.ag.load(2n, s1)
    +s3 : Sc.sc.S <- recv.on(s2)
    scr.left(s3, List.append(&2, T, ts, acc))

# the rest in; then the tab left, two switches, two rests
def scr.merged(+s: Sc.sc.S, +big: List<&2, St.st.Root>, +id20: String, +acc: List<&2, T>) -> IO(List<&2, T>):
  +t = Sc.sc.tr(s)
  +bs = Sc.sc.tr.abs(t)
  +live = Sc.sc.ag.step(2n, whole.of(big), 0, "Big", "tool", "a call while the rest is read", 0n, "")
  +ts = {[T{"the rest in: the whole log's blocks, the call taken meanwhile on them", blks.show(bs), blks.show(live)},
    T{"the rest in: nothing more to come", tr.pend(t), "no"},
    T{"the rest in: the tail's newest blocks keep their ids", ids(List.take(&2, Sc.sc.Blk, bs, 20n)), id20}] : List<&2, T>}
  do IO<List<&2, T>>:
    +s1 : Sc.sc.S <- Sc.sc.ag.load(2n, s)
    +s2 : Sc.sc.S <- Sc.sc.ag.load(1n, s1)
    +s3 : Sc.sc.S <- Sc.sc.ag.load(1n, s2)
    +s4 : Sc.sc.S <- recv.on(s3)
    +s5 : Sc.sc.S <- recv.on(s4)
    scr.twice(s5, big, List.append(&2, T, ts, acc))

# an answer of no load under way taken (before: the tab and its pend
# before it); then the rest
def scr.rest(+s: Sc.sc.S, +big: List<&2, St.st.Root>, +before: String, +id20: String, +acc: List<&2, T>) -> IO(List<&2, T>):
  +t = Sc.sc.tr(s)
  +t1 = {T{"an answer of no load under way: dropped", blks.show(Sc.sc.tr.abs(t)) ++ tr.pend(t), before} : T}
  do IO<List<&2, T>>:
    +s1 : Sc.sc.S <- recv.on(s)
    scr.merged(s1, big, id20, t1 <> acc)

# a call taken while the rest is read; then an answer of no load under way
def scr.stale(+s: Sc.sc.S, +big: List<&2, St.st.Root>, +acc: List<&2, T>) -> IO(List<&2, T>):
  +bs = Sc.sc.tr.abs(Sc.sc.tr(s))
  +before = blks.show(bs) ++ "yes"
  +id20 = ids(List.take(&2, Sc.sc.Blk, bs, 20n))
  do IO<List<&2, T>>:
    +s1 : Sc.sc.S <- Sc.sc.on(s, Some{Sc.sc.AgRest{"Big", 99, []}})
    scr.rest(s1, big, before, id20, acc)

# the switch: the tail at once, the rest to come; then a call
def scr.tail(+s: Sc.sc.S, +big: List<&2, St.st.Root>, +acc: List<&2, T>) -> IO(List<&2, T>):
  +t = Sc.sc.tr(s)
  +bs = Sc.sc.tr.abs(t)
  +n = List.length(&2, Sc.sc.Blk, bs)
  +whole = whole.of(big)
  +ts = {[T{"switch: the tail at once, the rest to come", tr.pend(t), "yes"},
    T{"switch: fewer blocks than the whole log's", yes(Nat.is_lt(n, List.length(&2, Sc.sc.Blk, whole))), "yes"},
    T{"switch: the tail is the whole log's newest", blks.show0(bs), blks.show0(List.take(&2, Sc.sc.Blk, whole, n))},
    T{"switch: before its rest the tail's colour is the hub's word", tns(bs), String.repeat(Sc.sc.tint(s, "Big", "", "") ++ ",", n)}] : List<&2, T>}
  do IO<List<&2, T>>:
    +s1 : Sc.sc.S <- Sc.sc.on(s, Some{Sc.sc.Put{"Big", "tool", "a call while the rest is read"}})
    scr.stale(s1, big, List.append(&2, T, ts, acc))

def scr.switch(+s: Sc.sc.S, +big: List<&2, St.st.Root>, +acc: List<&2, T>) -> IO(List<&2, T>):
  do IO<List<&2, T>>:
    +s1 : Sc.sc.S <- Sc.sc.ag.load(1n, s)
    scr.tail(s1, big, acc)

# a log no longer than a switch reads
def scr.short(+s: Sc.sc.S, +small: List<&2, St.st.Root>, +acc: List<&2, T>) -> IO(List<&2, T>):
  +t = Sc.sc.tr(s)
  +ts = {[T{"a short log: whole at once", blks.show(Sc.sc.tr.abs(t)), blks.show(Sc.sc.ag.blks(small, "Small", Sc.sc.blind.sgr(), 0, []))},
    T{"a short log: no rest to come", tr.pend(t), "no"}] : List<&2, T>}
  do IO<List<&2, T>>:
    p : Poll<&1, &1, Maybe<&1, Sc.sc.In>, Unit> <- Chan.try_recv(Sc.sc.In, Sc.sc.cf.me(Sc.sc.cf(s)), 500)
    IO.pure(List<&2, T>, T{"a short log: no rest read", waits(p), "nothing"} <> List.append(&2, T, ts, acc))

def scr.small(+s: Sc.sc.S, +small: List<&2, St.st.Root>, +acc: List<&2, T>) -> IO(List<&2, T>):
  do IO<List<&2, T>>:
    +s1 : Sc.sc.S <- Sc.sc.ag.load(1n, s)
    scr.short(s1, small, acc)

def screen(+dir: String, +big: List<&2, St.st.Root>, +small: List<&2, St.st.Root>) -> IO(List<&2, T>):
  do IO<List<&2, T>>:
    hub : Chan(E.ev.Ev) <- Chan.new(E.ev.Ev, 64)
    me : Chan(Sc.sc.In) <- Chan.new(Sc.sc.In, 64)
    us : List<&2, T> <- scr.switch(state(hub, me, dir, "Big"), big, [])
    hub2 : Chan(E.ev.Ev) <- Chan.new(E.ev.Ev, 64)
    me2 : Chan(Sc.sc.In) <- Chan.new(Sc.sc.In, 64)
    scr.small(state(hub2, me2, dir, "Small"), small, us)

def run(ts: List<&2, T>, +pass: Nat, +n: Nat) -> IO(Unit):
  match ts:
    case []:
      IO.print("PASS: " ++ Nat.show(pass) ++ " / " ++ Nat.show(n))
    case T{+name, +got, +want} <> rest:
      +ok = String.eq(got, want)
      do IO<Unit>:
        Unit <- Bool.pick(IO(Unit), ok, IO.pure(Unit, Unit{}), IO.print("FAIL " ++ name ++ "\n  got:  " ++ got ++ "\n  want: " ++ want))
        run(rest, Nat.add(pass, Bool.pick(Nat, ok, 1n, 0n)), Nat.add(n, 1n))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +dir : String = Maybe.default(&1, String, List.get(&1, String, args, 1n), "/tmp/tailcheck")
    +small : List<&2, St.st.Root> = entries(6n, 1n)
    +big : List<&2, St.st.Root> = entries(400n, 40n)
    +smalls : String = text(small)
    r : Result<&1, &1, U32 & String, Unit> <- S.mu.mkdirs(St.st.agents(dir))
    Unit <- put(St.st.agent.file(dir, "Small"), smalls)
    Unit <- put(St.st.agent.file(dir, "Big"), text(big))
    ts : List<&2, T> <- at(Nat.add(String.length(smalls), 400n), dir, "Small", smalls, [])
    us : List<&2, T> <- screen(dir, big, small)
    run(List.append(&2, T, us, ts), 0n, 0n)
