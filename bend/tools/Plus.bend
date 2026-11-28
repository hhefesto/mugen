import Base
import ../Sys.bend as S

# Plus: Bend's checker refuses a variable used twice unless it is marked
# `+`. `plus FILE` checks FILE over and over (`bend FILE --check-only`,
# with the `bend` on PATH, or $BEND), each time marking the variable an
# error names "consumed more than once", where the error points (a
# parameter in a def's signature, or a binder in a pattern or a let), and
# stops at the first error of any other kind, which it prints (`nix build
# .#plus`, or `bend bend/tools/Plus.bend -o run/plus`).
#
# It was tools/plus.py, and does what that did: the name is the error's
# `observed : NAME (consumed more than once)`, the place its first source
# line `N>|` with a caret line under it (the caret's column, less the space
# after the bar); the `+` goes before the occurrence of NAME on that line
# that covers the caret (else the line's first), an occurrence being NAME
# not after a word character, `.` or `+` and not before a word character or
# `.` (word characters: ASCII letters, digits, `_`, and any scalar past
# 127); 200 rounds at most. plus.py ran a bend at a fixed store path.
#
# Every def is prefixed `pl.` (a program's defs share one namespace).

# Characters ----------------------------------------------------------------

def pl.code(c: Char) -> U32:
  match c:
    case Chr{n}:
      n

def pl.is.digit(+c: U32) -> Bool:
  Bool.and(U32.is_ge(c, 48), U32.is_le(c, 57))

# \w, for Python's re on a str: ASCII letters, digits and _, and (here) any
# scalar past 127
def pl.is.word(+c: U32) -> Bool:
  Bool.or(Bool.or(Bool.and(U32.is_ge(c, 97), U32.is_le(c, 122)), Bool.and(U32.is_ge(c, 65), U32.is_le(c, 90))),
    Bool.or(Bool.or(pl.is.digit(c), U32.is_eq(c, 95)), U32.is_gt(c, 127)))

def pl.is.space(+c: U32) -> Bool:
  Bool.or(Bool.and(U32.is_ge(c, 9), U32.is_le(c, 13)), Bool.or(U32.is_eq(c, 32), Bool.or(U32.is_eq(c, 133), U32.is_eq(c, 160))))

# the first scalar's code, or 0 for ""
def pl.head(+s: String) -> U32:
  match s:
    case SNil{}:
      0
    case SCon{Chr{c}, t}:
      c

def pl.head.is(+s: String, +x: U32) -> Bool:
  match s:
    case SNil{}:
      False{}
    case SCon{Chr{c}, t}:
      U32.is_eq(c, x)

# The error -----------------------------------------------------------------

# the scalars at s's start up to a whitespace (\S+)
def pl.nonspace.go(s: String, ok: Bool, acc: String) -> String:
  match s ok:
    case SNil{} _:
      String.reverse(acc)
    case SCon{h, +t} True{}:
      pl.nonspace.go(t, Bool.and(Bool.not(String.is_empty(t)), Bool.not(pl.is.space(pl.head(t)))), SCon{h, acc})
    case SCon{h, t} False{}:
      String.reverse(acc)

def pl.nonspace(+s: String) -> String:
  pl.nonspace.go(s, Bool.and(Bool.not(String.is_empty(s)), Bool.not(pl.is.space(pl.head(s)))), SNil{})

def pl.obs.pre() -> String:
  "observed : "

def pl.obs.post() -> String:
  " (consumed more than once)"

# `observed : NAME (consumed more than once)` starts s
def pl.obs.here(+s: String) -> Bool:
  Bool.and(String.starts_with(s, pl.obs.pre()),
    Bool.and(Bool.not(String.is_empty(pl.nonspace(String.drop(s, 11n)))),
      String.starts_with(String.drop(String.drop(s, 11n), String.length(pl.nonspace(String.drop(s, 11n)))), pl.obs.post())))

# its first NAME in the text
def pl.obs.go(s: String, hit: Bool) -> Maybe<&2, String>:
  match s hit:
    case SNil{} _:
      None{}
    case SCon{h, t} True{}:
      Some{pl.nonspace(String.drop(SCon{h, t}, 11n))}
    case SCon{h, +t} False{}:
      pl.obs.go(t, pl.obs.here(t))

def pl.obs(+s: String) -> Maybe<&2, String>:
  pl.obs.go(s, pl.obs.here(s))

# spaces at the start dropped (` *`)
def pl.spaces.go(s: String, sp: Bool) -> String:
  match s sp:
    case SNil{} _:
      SNil{}
    case SCon{h, +t} True{}:
      pl.spaces.go(t, pl.head.is(t, 32))
    case SCon{h, t} False{}:
      SCon{h, t}

def pl.spaces(+s: String) -> String:
  pl.spaces.go(s, pl.head.is(s, 32))

# the digits at s's start
def pl.digits.go(s: String, ok: Bool, acc: String) -> String:
  match s ok:
    case SNil{} _:
      String.reverse(acc)
    case SCon{h, +t} True{}:
      pl.digits.go(t, Bool.and(Bool.not(String.is_empty(t)), pl.is.digit(pl.head(t))), SCon{h, acc})
    case SCon{h, t} False{}:
      String.reverse(acc)

def pl.digits(+s: String) -> String:
  pl.digits.go(s, Bool.and(Bool.not(String.is_empty(s)), pl.is.digit(pl.head(s))), SNil{})

def pl.nat.go(s: String, acc: Nat) -> Nat:
  match s:
    case SNil{}:
      acc
    case SCon{Chr{c}, t}:
      pl.nat.go(t, Nat.add(Nat.mul(acc, 10n), U32.to_nat(U32.sub(c, 48))))

# a source line of the error, ` *N>|...`: N, or 0
def pl.at.line.of(+rest: String, +ds: String) -> Nat:
  Bool.pick(Nat, Bool.and(Bool.not(String.is_empty(ds)), String.starts_with(String.drop(rest, String.length(ds)), ">|")),
    pl.nat.go(ds, 0n), 0n)

def pl.at.line(+l: String) -> Nat:
  pl.at.line.of(pl.spaces(l), pl.digits(pl.spaces(l)))

# a caret line, ` *|( *)^`: how many spaces before the caret, plus 1 (0:
# no caret line)
def pl.caret.of(+rest: String) -> Nat:
  Bool.pick(Nat, pl.head.is(pl.spaces(rest), 94), Nat.add(Nat.sub(String.length(rest), String.length(pl.spaces(rest))), 1n), 0n)

def pl.caret(+l: String) -> Nat:
  Bool.pick(Nat, String.starts_with(pl.spaces(l), "|"), pl.caret.of(String.drop(pl.spaces(l), 1n)), 0n)

# where the error points: its line (from 1) and the caret's column
type pl.L is Data:
  pl.L{line: Nat, col: Nat}

def pl.loc.hit(+ls: List<&2, String>) -> Bool:
  match ls:
    case []:
      False{}
    case +l <> t:
      Bool.and(Bool.not(Nat.is_eq(pl.at.line(l), 0n)), Bool.not(Nat.is_eq(pl.caret(Maybe.default(&2, String, List.head(&2, String, t), "")), 0n)))

def pl.loc.go(ls: List<&2, String>, hit: Bool) -> Maybe<&2, pl.L>:
  match ls hit:
    case Nil{} _:
      None{}
    case Con{+l, +t} True{}:
      Some{pl.L{pl.at.line(l), Nat.sub(pl.caret(Maybe.default(&2, String, List.head(&2, String, t), "")), 1n)}}
    case Con{l, +t} False{}:
      pl.loc.go(t, pl.loc.hit(t))

def pl.loc(+ls: List<&2, String>) -> Maybe<&2, pl.L>:
  pl.loc.go(ls, pl.loc.hit(ls))

# The mark ------------------------------------------------------------------

# where NAME stands on a line: each start, left to right, not overlapping
def pl.spans.here(+s: String, +name: String, +prev: U32) -> Bool:
  Bool.and(String.starts_with(s, name),
    Bool.and(Bool.not(Bool.or(pl.is.word(prev), Bool.or(U32.is_eq(prev, 46), U32.is_eq(prev, 43)))),
      Bool.not(Bool.and(Bool.not(String.is_empty(String.drop(s, String.length(name)))),
        Bool.or(pl.is.word(pl.head(String.drop(s, String.length(name)))), U32.is_eq(pl.head(String.drop(s, String.length(name))), 46))))))

# skip: scalars of a match still to pass; prev: the scalar before (0 at the
# start)
def pl.spans.go(s: String, +name: String, +prev: U32, +skip: Nat, +pos: Nat, +acc: List<&2, Nat>) -> List<&2, Nat>:
  match s:
    case SNil{}:
      List.reverse(&2, Nat, acc)
    case SCon{Chr{+c}, +t}:
      pl.spans.go(t, name, c,
        Bool.pick(Nat, Nat.is_eq(skip, 0n),
          Bool.pick(Nat, pl.spans.here(SCon{Chr{c}, t}, name, prev), Nat.sub(String.length(name), 1n), 0n),
          Nat.sub(skip, 1n)),
        1n+pos,
        Bool.pick(List<&2, Nat>, Bool.and(Nat.is_eq(skip, 0n), pl.spans.here(SCon{Chr{c}, t}, name, prev)), pos <> acc, acc))

def pl.spans(+line: String, +name: String) -> List<&2, Nat>:
  pl.spans.go(line, name, 0, 0n, 0n, [])

# the span that covers at, else the first
def pl.pick.go(ss: List<&2, Nat>, +n: Nat, +at: Nat, +first: Maybe<&2, Nat>) -> Maybe<&2, Nat>:
  match ss:
    case []:
      first
    case +p <> t:
      pl.pick.go(t, n, at, Bool.pick(Maybe<&2, Nat>, Bool.and(Nat.is_le(p, at), Nat.is_lt(at, Nat.add(p, n))), Some{p}, first))

# (the last covering span wins above, as spans never overlap only one can)
def pl.pick(+ss: List<&2, Nat>, +n: Nat, +at: Nat) -> Maybe<&2, Nat>:
  pl.pick.go(ss, n, at, List.head(&2, Nat, ss))

def pl.at(+col: Nat) -> Nat:
  Bool.pick(Nat, Nat.is_gt(col, 0n), Nat.sub(col, 1n), 0n)

# The rounds ----------------------------------------------------------------

def pl.shown(+text: String) -> String:
  String.join(List.filter(String, l => Bool.not(String.starts_with(l, "defs that depend")), String.lines(text)), "\n") ++ "\n"

# one round's mark: the file again, with the name and its line; or the end
# (what to print); or the start
type pl.M is Data:
  pl.Put{src: String, name: String, line: Nat}
  pl.Stop{msg: String}
  pl.Start{}

def pl.mark.at(+lines: List<&2, String>, +ln: Nat, +name: String, +line: String, m: Maybe<&2, Nat>, +text: String) -> pl.M:
  match m:
    case None{}:
      pl.Stop{"cannot place + " ++ name ++ " at line " ++ Nat.show(ln) ++ "\n" ++ text ++ "\n"}
    case Some{+p}:
      pl.Put{String.join(List.set(&2, String, lines, Nat.sub(ln, 1n), String.take(line, p) ++ "+" ++ String.drop(line, p)), "\n"), name, ln}

def pl.mark.line(+lines: List<&2, String>, +ln: Nat, +col: Nat, +name: String, +line: String, +text: String) -> pl.M:
  pl.mark.at(lines, ln, name, line, pl.pick(pl.spans(line, name), String.length(name), pl.at(col)), text)

def pl.mark.loc(+src: String, +name: String, l: Maybe<&2, pl.L>, +text: String) -> pl.M:
  match l:
    case None{}:
      pl.Stop{pl.shown(text)}
    case Some{pl.L{+ln, col}}:
      pl.mark.line(String.split(src, '\n'), ln, col, name,
        Maybe.default(&2, String, List.get(&2, String, String.split(src, '\n'), Nat.sub(ln, 1n)), ""), text)

def pl.mark.of(+src: String, m: Maybe<&2, String>, +text: String) -> pl.M:
  match m:
    case None{}:
      pl.Stop{pl.shown(text)}
    case Some{name}:
      pl.mark.loc(src, name, pl.loc(String.lines(text)), text)

# what a check said (its stdout, then its stderr): where to put a +, or stop
def pl.mark(+src: String, +text: String) -> pl.M:
  pl.mark.of(src, pl.obs(text), text)

def pl.said(o: S.mu.Out) -> String:
  match o:
    case S.mu.Out{st, out, err}:
      out ++ err

# a round: the last mark made (the file written, the name told), then, while
# rounds are left, a check and its mark
def pl.round(fuel: Nat, +bend: String, +path: String, m: pl.M) -> IO(Unit):
  match fuel m:
    case _ pl.Stop{msg}:
      IO.write(msg)
    case 0n pl.Put{src, name, ln}:
      do IO<Unit>:
        S.mu.must(Unit, "write " ++ path, S.mu.put(path, src))
        IO.print("+" ++ name ++ " at line " ++ Nat.show(ln))
    case 0n pl.Start{}:
      IO.pure(Unit, Unit{})
    case 1n+p pl.Put{src, name, ln}:
      do IO<Unit>:
        S.mu.must(Unit, "write " ++ path, S.mu.put(path, src))
        IO.print("+" ++ name ++ " at line " ++ Nat.show(ln))
        o : S.mu.Out <- S.mu.run(bend, [path, "--check-only"], "", 67108864, 1800000)
        now : String <- S.mu.must(String, "read " ++ path, S.mu.read_file(path))
        pl.round(p, bend, path, pl.mark(now, pl.said(o)))
    case 1n+p pl.Start{}:
      do IO<Unit>:
        o : S.mu.Out <- S.mu.run(bend, [path, "--check-only"], "", 67108864, 1800000)
        now : String <- S.mu.must(String, "read " ++ path, S.mu.read_file(path))
        pl.round(p, bend, path, pl.mark(now, pl.said(o)))

def main() -> IO(Unit):
  do IO<Unit>:
    argv : List<String> <- IO.args()
    +path : String = Maybe.default(&1, String, List.get(&1, String, argv, 1n), "")
    bend : String <- S.mu.env("BEND", "bend")
    pl.round(200n, bend, path, pl.Start{})
