import Base
import ../Sys.bend as S
import ../Text.bend as T
import ../Json.bend as J

# MemGen: the stream both sides of the differential test run (it was
# tools/memdiff/gen.ts; it writes the same bytes): `memgen SEED N OUT`
# writes OUT/stream.jsonl, one step a line, and OUT/stream.idx, each line's
# [offset, length, 0, 0] as four little-endian u32 (the Bend driver reads
# its lines one at a time, never the whole file).
#
# A step: the message to push (kind, text, its own line, more pages to
# follow), the time it comes ("now", ms), how many of the oldest jobs then
# finish ("drain"; 65535: all; 0 through an outage), whether the memory then
# loads anew ("reload"), and what to read back ("zoom": [id, n, at], "date":
# id). The draws are gen.ts's xorshift32, taken in gen.ts's order: the
# state `x` is threaded through, and each draw is the next state.
#
# Every def is prefixed `mg.` (a program's defs share one namespace).

# Draws ---------------------------------------------------------------------

def mg.xa(+x: U32) -> U32:
  U32.xor(x, U32.shln(x, 13n))

def mg.xb(+x: U32) -> U32:
  U32.xor(x, U32.shrn(x, 17n))

def mg.xc(+x: U32) -> U32:
  U32.xor(x, U32.shln(x, 5n))

# xorshift32: the next state, which is the draw
def mg.next(x: U32) -> U32:
  mg.xc(mg.xb(mg.xa(x)))

# words with what the text functions must get right: UTF-8 widths, astral
# characters (two UTF-16 units, so a page may end inside one), JSON escapes
# (quotes, backslashes, control characters, U+2028, DEL), the white space
# JS's \s holds
def mg.words() -> List<&2, String>:
  ["the", "chat", "tree", "node", "merge", "line", "view", "memory", "summary", "zoom", "x", "2026", "a",
   "h\u{E9}llo", "w\u{F6}rld", "na\u{EF}ve", "\u{65E5}\u{672C}\u{8A9E}", "\u{30C6}\u{30AD}\u{30B9}\u{30C8}", "\u{1F389}",
   "\u{3B6}\u{3AE}\u{3C4}\u{3B1}", "\u{20AC}100", "\u{2014}", "\u{2026}", "a\"quote\"", "back\\slash",
   "ctrl\u{1}x", "del\u{7F}", "sep\u{2028}x", "nbsp\u{A0}x", "ideo\u{3000}x", "bom\u{FEFF}x",
   "\u{1D518}\u{1D52B}\u{1D526}\u{1D526}", "e\u{301}"]

def mg.seps() -> List<&2, String>:
  [" ", " ", " ", " ", " ", " ", "  ", "\n", " \n ", "\n\n", "\t", " \t\n\t ", "\r\n", "\u{B}"]

def mg.kinds() -> List<&2, String>:
  ["user", "user", "mugen", "mugen", "mugen", "tool", "tool", "echo", "echo", "work", "note"]

# xs[r % len] (gen.ts's pick, given the list's length)
def mg.pick(xs: List<&2, String>, +len: U32, +r: U32) -> String:
  Maybe.default(&2, String, List.get(&2, String, xs, U32.to_nat(U32.mod(r, len))), "")

# Texts ---------------------------------------------------------------------

# a text and the state after it
type mg.T is Data:
  mg.T{x: U32, s: String}

# about `units` UTF-16 units of words and separators: while under, a word
# and a separator (drawn in that order); acc reversed. Each step adds 2
# units at least, so the fuel (units + 1) never runs out.
def mg.text.go(fuel: Nat, more: Bool, +x: U32, +k: U32, +units: U32, +acc: String) -> mg.T:
  match fuel more:
    case 0n _:
      mg.T{x, String.reverse(acc)}
    case 1n+f False{}:
      mg.T{x, String.reverse(acc)}
    case 1n+f True{}:
      +a = mg.next(x)
      +b = mg.next(a)
      +w = mg.pick(mg.words(), 33, a)
      +s = mg.pick(mg.seps(), 14, b)
      +k2 = U32.add(k, U32.add(T.tx.units(w), T.tx.units(s)))
      mg.text.go(f, U32.is_lt(k2, units), b, k2, units, String.append(String.reverse(w ++ s), acc))

def mg.text(+x: U32, +units: U32) -> mg.T:
  mg.text.go(Nat.add(U32.to_nat(units), 1n), U32.is_lt(0, units), x, 0, units, "")

# a message's size from two draws: r (of 100) picks the range
def mg.size(+r: U32, +v: U32) -> U32:
  Bool.pick(U32, U32.is_lt(r, 70), U32.add(5, U32.mod(v, 395)),
    Bool.pick(U32, U32.is_lt(r, 97), U32.add(400, U32.mod(v, 2600)), U32.add(3000, U32.mod(v, 77000))))

# Steps ---------------------------------------------------------------------

# the generator between steps: its state, the clock, an outage's end
type mg.G is Data:
  mg.G{x: U32, now: Nat, end: Nat}

# a step's line and the generator after it
type mg.L is Data:
  mg.L{g: mg.G, line: String}

def mg.num(+n: Nat) -> J.Json:
  J.JNum{Nat.show(n)}

def mg.u32(+n: U32) -> J.Json:
  J.JNum{U32.show(n)}

def mg.done(+x: U32, +now: Nat, +end: Nat, kvs: List<&2, J.JKv>) -> mg.L:
  mg.L{mg.G{x, now, end}, J.js.write(J.JObj{List.reverse(&2, J.JKv, kvs)})}

# what to read back, every 37th step: a zoom's [id, n, at] and a date
def mg.zoom(+k: Nat, +x: U32, +now: Nat, +end: Nat, +kvs: List<&2, J.JKv>) -> mg.L:
  +a = mg.next(x)
  +m = U32.shln(1, U32.to_nat(U32.mod(a, 6)))
  +b = mg.next(a)
  +id = U32.mod(b, U32.from_nat(Nat.add(k, 2n)))
  +c = mg.next(b)
  +first = Nat.sub(U32.to_nat(id), U32.to_nat(Bool.pick(U32, U32.is_eq(U32.mod(c, 5), 0), 1, U32.mod(id, m))))
  +d = mg.next(c)
  +at = Maybe.default(&2, Nat, List.get(&2, Nat, [0n, 0n, 1n, 30000n, 12345n], U32.to_nat(U32.mod(d, 5))), 0n)
  +e = mg.next(d)
  mg.done(e, now, end, J.JKv{"date", mg.u32(U32.mod(e, U32.from_nat(Nat.add(k, 2n))))} <>
    J.JKv{"zoom", J.JArr{[mg.num(first), mg.u32(m), mg.num(at)]}} <> kvs)

def mg.reload(+k: Nat, +x: U32, +now: Nat, +end: Nat, +kvs: List<&2, J.JKv>, zoom: Bool) -> mg.L:
  match zoom:
    case True{}:
      mg.zoom(k, x, now, end, kvs)
    case False{}:
      mg.done(x, now, end, kvs)

def mg.drained(+k: Nat, +x: U32, +now: Nat, +end: Nat, +kvs: List<&2, J.JKv>, +drain: U32) -> mg.L:
  mg.reload(k, x, now, end,
    J.JKv{"reload", J.JBool{Nat.is_eq(Nat.mod(k, 997n), 996n)}} <> J.JKv{"drain", mg.u32(drain)} <> kvs,
    Nat.is_eq(Nat.mod(k, 37n), 36n))

def mg.drain.r(+k: Nat, +r: U32, +now: Nat, +end: Nat, +kvs: List<&2, J.JKv>, all: Bool) -> mg.L:
  match all:
    case True{}:
      mg.drained(k, r, now, end, kvs, 65535)
    case False{}:
      mg.drained(k, mg.next(r), now, end, kvs, U32.mod(mg.next(r), 4))

# how many jobs finish: all at the last step and an outage's end (verdict
# 0), none through an outage (1), else a draw: all now and then, or 0 to 3
# (2)
def mg.drain(+k: Nat, +x: U32, +now: Nat, +end: Nat, +kvs: List<&2, J.JKv>, v: Nat) -> mg.L:
  match v:
    case 0n:
      mg.drained(k, x, now, end, kvs, 65535)
    case 1n:
      mg.drained(k, x, now, end, kvs, 0)
    case _:
      mg.drain.r(k, mg.next(x), now, end, kvs, U32.is_lt(U32.mod(mg.next(x), 100), 2))

# now and then an outage: no job finishes for a while, so the chat's view
# passes its high with parents not built and a batch stays under way; and
# one long, early (at n/10): the chat's view grows to its high mostly of
# lines whose parents no compaction built, so its batch can't reach half
def mg.outage.at(+k: Nat, +n: Nat, +x: U32, +now: Nat, +end: Nat, +kvs: List<&2, J.JKv>) -> mg.L:
  +e2 = Bool.pick(Nat, Nat.is_eq(k, Nat.div(n, 10n)), Nat.add(k, 900n), end)
  mg.drain(k, x, now, e2, kvs,
    Bool.pick(Nat, Bool.or(Nat.is_eq(k, Nat.sub(n, 1n)), Nat.is_eq(k, e2)), 0n, Bool.pick(Nat, Nat.is_lt(k, e2), 1n, 2n)))

def mg.outage.r(+k: Nat, +n: Nat, +r: U32, +now: Nat, +end: Nat, +kvs: List<&2, J.JKv>, hit: Bool) -> mg.L:
  match hit:
    case True{}:
      mg.outage.at(k, n, mg.next(r), now, Nat.add(Nat.add(k, 100n), U32.to_nat(U32.mod(mg.next(r), 400))), kvs)
    case False{}:
      mg.outage.at(k, n, r, now, end, kvs)

def mg.outage(+k: Nat, +n: Nat, +x: U32, +now: Nat, +end: Nat, +kvs: List<&2, J.JKv>, over: Bool) -> mg.L:
  match over:
    case True{}:
      mg.outage.r(k, n, mg.next(x), now, end, kvs, U32.is_lt(U32.mod(mg.next(x), 1000), 1))
    case False{}:
      mg.outage.at(k, n, x, now, end, kvs)

# more pages to follow (a draw of 33), then the time
def mg.more(+k: Nat, +n: Nat, +x: U32, +now: Nat, +end: Nat, +kvs: List<&2, J.JKv>) -> mg.L:
  +r = mg.next(x)
  +more = U32.is_eq(U32.mod(r, 33), 0)
  mg.outage(k, n, r, now, end,
    J.JKv{"now", mg.num(now)} <> Bool.pick(List<&2, J.JKv>, more, J.JKv{"more", J.JBool{True{}}} <> kvs, kvs),
    Nat.is_le(end, k))

# its own line, now and then (a draw of 33): "line k: " and a text
def mg.line.t(+k: Nat, +n: Nat, t: mg.T, +now: Nat, +end: Nat, +kvs: List<&2, J.JKv>) -> mg.L:
  match t:
    case mg.T{x, s}:
      mg.more(k, n, x, now, end, J.JKv{"line", J.JStr{"line " ++ Nat.show(k) ++ ": " ++ s}} <> kvs)

def mg.line(+k: Nat, +n: Nat, +r: U32, +now: Nat, +end: Nat, +kvs: List<&2, J.JKv>, hit: Bool) -> mg.L:
  match hit:
    case True{}:
      mg.line.t(k, n, mg.text(mg.next(r), U32.add(5, U32.mod(mg.next(r), 560))), now, end, kvs)
    case False{}:
      mg.more(k, n, r, now, end, kvs)

# the message: its kind, then its text
def mg.msg(+k: Nat, +n: Nat, +kind: String, t: mg.T, +now: Nat, +end: Nat) -> mg.L:
  match t:
    case mg.T{+x, s}:
      mg.line(k, n, mg.next(x), now, end, [J.JKv{"text", J.JStr{s}}, J.JKv{"kind", J.JStr{kind}}],
        U32.is_eq(U32.mod(mg.next(x), 33), 0))

# step k of n: the time since the last (a draw of 50 picks a gap of days),
# the message, the rest
def mg.step(+k: Nat, +n: Nat, g: mg.G) -> mg.L:
  match g:
    case mg.G{x, now, end}:
      +r = mg.next(x)
      +r2 = mg.next(r)
      +gap = Bool.pick(U32, U32.is_eq(U32.mod(r, 50), 0), U32.add(86400, U32.mod(r2, 172800)), U32.add(1, U32.mod(r2, 900)))
      +r3 = mg.next(r2)
      +now2 = Nat.add(now, Nat.add(Nat.mul(U32.to_nat(gap), 1000n), U32.to_nat(U32.mod(r3, 1000))))
      +r4 = mg.next(r3)
      +a = mg.next(r4)
      +b = mg.next(a)
      mg.msg(k, n, mg.pick(mg.kinds(), 11, r4), mg.text(b, mg.size(U32.mod(a, 100), b)), now2, end)

def mg.l.g(l: mg.L) -> mg.G:
  match l:
    case mg.L{g, s}:
      g

def mg.l.line(l: mg.L) -> String:
  match l:
    case mg.L{g, s}:
      s

# The files -----------------------------------------------------------------

# each step's line, appended, and its slot in the index
def mg.loop(fuel: Nat, +k: Nat, +n: Nat, +out: String, g: mg.G) -> IO(Unit):
  match fuel:
    case 0n:
      IO.pure(Unit, Unit{})
    case 1n+f:
      +l = mg.step(k, n, g)
      do IO<Unit>:
        at : Nat <- S.mu.must(Nat, "write " ++ out ++ "/stream.jsonl", S.mu.append(out ++ "/stream.jsonl", mg.l.line(l) ++ "\n", 0))
        S.mu.must(Unit, "write " ++ out ++ "/stream.idx", S.mu.slot_put(out ++ "/stream.idx", k, U32.from_nat(at), T.tx.bytes(mg.l.line(l)), 0, 0, 0))
        mg.loop(f, 1n+k, n, out, mg.l.g(l))

def mg.digits(s: String, +acc: Nat) -> Nat:
  match s:
    case SNil{}:
      acc
    case SCon{Chr{c}, t}:
      mg.digits(t, Nat.add(Nat.mul(acc, 10n), U32.to_nat(U32.sub(c, 48))))

# the command line: SEED N OUT (gen.ts's defaults: 1, 5000, .)
type mg.A is Data:
  mg.A{seed: Nat, n: Nat, out: String}

def mg.args(xs: List<String>) -> mg.A:
  match xs:
    case p <> s <> n <> o <> rest:
      mg.A{mg.digits(s, 0n), mg.digits(n, 0n), o}
    case p <> s <> n <> rest:
      mg.A{mg.digits(s, 0n), mg.digits(n, 0n), "."}
    case p <> s <> rest:
      mg.A{mg.digits(s, 0n), 5000n, "."}
    case rest:
      mg.A{1n, 5000n, "."}

def mg.run(a: mg.A) -> IO(Unit):
  match a:
    case mg.A{+seed, +n, +out}:
      do IO<Unit>:
        S.mu.must(Unit, "make " ++ out, S.mu.mkdirs(out))
        S.mu.must(Unit, "write " ++ out ++ "/stream.jsonl", S.mu.save(out ++ "/stream.jsonl", "", 0))
        S.mu.must(Unit, "write " ++ out ++ "/stream.idx", S.mu.save(out ++ "/stream.idx", "", 0))
        mg.loop(n, 0n, n, out, mg.G{Bool.pick(U32, Nat.is_eq(seed, 0n), 1, U32.from_nat(seed)), Nat.add(Nat.mul(1767258n, 1000000n), 0n), 0n})

def main() -> IO(Unit):
  do IO<Unit>:
    argv : List<String> <- IO.args()
    mg.run(mg.args(argv))
