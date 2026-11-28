import Base
import ../Sys.bend as S

# Order: Bend binds a def only after it is written. `order FILE` lists the
# calls in FILE to defs written below them; `order --fix FILE` moves each
# such def (with the comment above it) up, just before its first caller
# (`nix build .#order`, or `bend bend/tools/Order.bend -o run/order`).
#
# It was tools/order.py, and does what that did: the file is cut into
# blocks, each a top-level `def NAME(` (`@unsafe def`, `def NAME?(`), `type`,
# `law` or `import` line with the `#` lines right above it, and what follows
# up to the next; a call is a name of a def in the file, not after a name's
# character or a dot, followed by `(`, in a block's text past its first
# line. --fix writes the blocks out in order, each after the blocks below it
# that it calls (theirs first, depth first, in the order its calls come).
# One change: order.py put an empty line at the top of a file that starts
# with such a line (its empty text before the first block, joined with a
# newline); here that empty text is no block.
#
# Every def is prefixed `od.` (a program's defs share one namespace).

# a block: its def's name ("" for a type, law or import), its lines
type od.C is Data:
  od.C{name: String, text: String}

# Lines ---------------------------------------------------------------------

def od.code(c: Char) -> U32:
  match c:
    case Chr{n}:
      n

# a name's character: [A-Za-z0-9_.]
def od.is.name(+c: U32) -> Bool:
  Bool.or(Bool.or(Bool.and(U32.is_ge(c, 97), U32.is_le(c, 122)), Bool.and(U32.is_ge(c, 65), U32.is_le(c, 90))),
    Bool.or(Bool.and(U32.is_ge(c, 48), U32.is_le(c, 57)), Bool.or(U32.is_eq(c, 95), U32.is_eq(c, 46))))

# a name's first: [A-Za-z_]
def od.is.first(+c: U32) -> Bool:
  Bool.or(Bool.or(Bool.and(U32.is_ge(c, 97), U32.is_le(c, 122)), Bool.and(U32.is_ge(c, 65), U32.is_le(c, 90))), U32.is_eq(c, 95))

def od.name.head(+s: String) -> Bool:
  match s:
    case SNil{}:
      False{}
    case SCon{Chr{+c}, t}:
      od.is.name(c)

# the name's characters at the start of s
def od.name.go(s: String, ok: Bool, acc: String) -> String:
  match s ok:
    case SNil{} _:
      String.reverse(acc)
    case SCon{h, +t} True{}:
      od.name.go(t, od.name.head(t), SCon{h, acc})
    case SCon{h, t} False{}:
      String.reverse(acc)

def od.name(+s: String) -> String:
  od.name.go(s, od.name.head(s), SNil{})

# a def's head past `def `: its name, an optional `?`, then `(`
def od.def.of(+rest: String, +name: String) -> Maybe<&2, String>:
  Bool.pick(Maybe<&2, String>,
    Bool.and(Bool.not(String.is_empty(name)),
      Bool.or(String.starts_with(String.drop(rest, String.length(name)), "("), String.starts_with(String.drop(rest, String.length(name)), "?("))),
    Some{name}, None{})

def od.def(+l: String) -> Maybe<&2, String>:
  od.def.of(String.drop(l, 4n), od.name(String.drop(l, 4n)))

# what a line starts: 0 nothing, 1 a def (its name), 2 a type, law or import
type od.H is Data:
  od.H{kind: Nat, name: String}

def od.head.def(m: Maybe<&2, String>, other: Bool) -> od.H:
  match m:
    case Some{n}:
      od.H{1n, n}
    case None{}:
      od.H{Bool.pick(Nat, other, 2n, 0n), ""}

def od.head(+l: String) -> od.H:
  od.head.def(
    Bool.pick(Maybe<&2, String>, String.starts_with(l, "@unsafe def "), od.def(String.drop(l, 8n)),
      Bool.pick(Maybe<&2, String>, String.starts_with(l, "def "), od.def(l), None{})),
    Bool.or(String.starts_with(l, "type "), Bool.or(String.starts_with(l, "law "), String.starts_with(l, "import "))))

# Blocks --------------------------------------------------------------------

# The cut, a line at a time. cur: the block's lines so far (reversed), run:
# the `#` lines since its last other line (reversed; a block below takes
# them), name: the block's name ("pre" before the first head), first: no
# head seen yet, acc: the blocks closed (reversed)
type od.P is Data:
  od.P{name: String, cur: List<&2, String>, run: List<&2, String>, first: Bool, acc: List<&2, od.C>}

def od.text(ls: List<&2, String>) -> String:
  String.join(List.reverse(&2, String, ls), "\n")

# the block closed (the text before the first head only if it has lines)
def od.close(+name: String, +ls: List<&2, String>, +acc: List<&2, od.C>, first: Bool) -> List<&2, od.C>:
  match first:
    case True{}:
      Bool.pick(List<&2, od.C>, List.is_empty(&2, String, ls), acc, od.C{name, od.text(ls)} <> acc)
    case False{}:
      od.C{name, od.text(ls)} <> acc

def od.line.go(+l: String, h: od.H, p: od.P) -> od.P:
  match h p:
    case od.H{0n, n} od.P{+name, +cur, +run, +first, +acc}:
      Bool.pick(od.P, String.starts_with(l, "#"),
        od.P{name, cur, l <> run, first, acc},
        od.P{name, l <> List.append(&2, String, run, cur), [], first, acc})
    case od.H{_, n} od.P{name, cur, run, first, acc}:
      od.P{n, l <> run, [], False{}, od.close(name, cur, acc, first)}

def od.line(+l: String, p: od.P) -> od.P:
  od.line.go(l, od.head(l), p)

def od.cut.go(ls: List<&2, String>, p: od.P) -> od.P:
  match ls:
    case []:
      p
    case l <> t:
      od.cut.go(t, od.line(l, p))

def od.cut.fin(p: od.P) -> List<&2, od.C>:
  match p:
    case od.P{name, cur, run, first, acc}:
      List.reverse(&2, od.C, od.close(name, List.append(&2, String, run, cur), acc, first))

# the blocks of a file, or none when no line heads one (order.py's empty)
def od.blocks.of(+p: od.P) -> List<&2, od.C>:
  match p:
    case od.P{name, cur, run, first, acc}:
      Bool.pick(List<&2, od.C>, first, [], od.cut.fin(od.P{name, cur, run, first, acc}))

def od.blocks(src: String) -> List<&2, od.C>:
  od.blocks.of(od.cut.go(String.split(src, '\n'), od.P{"pre", [], [], True{}, []}))

def od.c.name(c: od.C) -> String:
  match c:
    case od.C{n, t}:
      n

def od.c.text(c: od.C) -> String:
  match c:
    case od.C{n, t}:
      t

# a def's block: not a type's, law's or import's, not the text before
def od.named(+n: String) -> Bool:
  Bool.and(Bool.not(String.is_empty(n)), Bool.not(String.eq(n, "pre")))

# Calls ---------------------------------------------------------------------

# the last block a name names, or none
def od.index.go(cs: List<&2, od.C>, +n: String, +k: Nat, got: Maybe<&2, Nat>) -> Maybe<&2, Nat>:
  match cs:
    case []:
      got
    case +c <> t:
      od.index.go(t, n, 1n+k, Bool.pick(Maybe<&2, Nat>, Bool.and(od.named(od.c.name(c)), String.eq(od.c.name(c), n)), Some{k}, got))

def od.index(+cs: List<&2, od.C>, +n: String) -> Maybe<&2, Nat>:
  od.index.go(cs, n, 0n, None{})

def od.head.is(+s: String, +x: U32) -> Bool:
  match s:
    case SNil{}:
      False{}
    case SCon{Chr{c}, t}:
      U32.is_eq(c, x)

# a block's text past its first line
def od.body.go(s: String, nl: Bool) -> String:
  match s nl:
    case SNil{} _:
      SNil{}
    case SCon{h, t} True{}:
      t
    case SCon{h, +t} False{}:
      od.body.go(t, od.head.is(t, 10))

def od.body(+s: String) -> String:
  od.body.go(s, od.head.is(s, 10))

def od.has(xs: List<&2, String>, +n: String) -> Bool:
  match xs:
    case []:
      False{}
    case x <> t:
      Bool.or(String.eq(x, n), od.has(t, n))

# a name found: kept if it names a block, isn't self and isn't kept yet
def od.found(+cs: List<&2, od.C>, +self: String, +n: String, +acc: List<&2, String>) -> List<&2, String>:
  Bool.pick(List<&2, String>,
    Bool.and(Maybe.is_some(&2, Nat, od.index(cs, n)), Bool.and(Bool.not(String.eq(n, self)), Bool.not(od.has(acc, n)))),
    n <> acc, acc)

# a run of name characters ended by `(`: a call, if it names a block
# (matched, so the lookup is made only then)
def od.calls.put(call: Bool, +cs: List<&2, od.C>, +self: String, +run: String, +acc: List<&2, String>) -> List<&2, String>:
  match call:
    case True{}:
      od.found(cs, self, String.reverse(run), acc)
    case False{}:
      acc

# the names called in s (reversed run of name characters, its first one's
# code), each once, in order of their first call
def od.calls.go(s: String, +cs: List<&2, od.C>, +self: String, +run: String, +first: U32, +acc: List<&2, String>) -> List<&2, String>:
  match s:
    case SNil{}:
      List.reverse(&2, String, acc)
    case SCon{Chr{+c}, t}:
      od.calls.go(t, cs, self,
        Bool.pick(String, od.is.name(c), SCon{Chr{c}, run}, SNil{}),
        Bool.pick(U32, od.is.name(c), Bool.pick(U32, String.is_empty(run), c, first), 0),
        od.calls.put(Bool.and(U32.is_eq(c, 40), Bool.and(Bool.not(String.is_empty(run)), od.is.first(first))), cs, self, run, acc))

def od.calls(+cs: List<&2, od.C>, c: od.C) -> List<&2, String>:
  match c:
    case od.C{+n, t}:
      od.calls.go(od.body(t), cs, n, SNil{}, 0, [])

# The list ------------------------------------------------------------------

# "NAME calls D (below it)" for each call to a block below
def od.below.go(ds: List<&2, String>, +cs: List<&2, od.C>, +name: String, +k: Nat, +acc: String) -> String:
  match ds:
    case []:
      acc
    case +d <> t:
      od.below.go(t, cs, name, k,
        Bool.pick(String, Nat.is_gt(Maybe.default(&2, Nat, od.index(cs, d), 0n), k),
          acc ++ name ++ " calls " ++ d ++ " (below it)\n", acc))

def od.list.go(xs: List<&2, od.C>, +cs: List<&2, od.C>, +k: Nat, +acc: String) -> String:
  match xs:
    case []:
      acc
    case +c <> t:
      od.list.go(t, cs, 1n+k,
        Bool.pick(String, od.named(od.c.name(c)), od.below.go(od.calls(cs, c), cs, od.c.name(c), k, acc), acc))

# The fix -------------------------------------------------------------------

def od.deps.put(+i: Nat, +k: Nat, +rest: List<&2, Nat>) -> List<&2, Nat>:
  Bool.pick(List<&2, Nat>, Nat.is_gt(i, k), i <> rest, rest)

# a block's calls to blocks below it, as their places
def od.deps.go(ds: List<&2, String>, +cs: List<&2, od.C>, +k: Nat) -> List<&2, Nat>:
  match ds:
    case []:
      []
    case d <> t:
      od.deps.put(Maybe.default(&2, Nat, od.index(cs, d), 0n), k, od.deps.go(t, cs, k))

def od.deps(xs: List<&2, od.C>, +cs: List<&2, od.C>, +k: Nat) -> List<&2, List<&2, Nat>>:
  match xs:
    case []:
      []
    case +c <> t:
      Bool.pick(List<&2, Nat>, od.named(od.c.name(c)), od.deps.go(od.calls(cs, c), cs, k), []) <> od.deps(t, cs, 1n+k)

# The walk (order.py's emit, depth first): the roots left (every block, in
# order), the frames (a block, its calls below not yet walked), the blocks
# put out, those (reversed), and whether it is over
type od.F is Data:
  od.F{k: Nat, ds: List<&2, Nat>}

type od.W is Data:
  od.W{roots: List<&2, Nat>, frames: List<&2, od.F>, done: List<&2, Bool>, out: List<&2, Nat>, fin: Bool}

def od.got(+xs: List<&2, Bool>, +k: Nat) -> Bool:
  Maybe.default(&2, Bool, List.get(&2, Bool, xs, k), False{})

def od.on.stack.at(f: od.F, +k: Nat) -> Bool:
  match f:
    case od.F{i, d}:
      Nat.is_eq(i, k)

def od.on.stack(fs: List<&2, od.F>, +k: Nat) -> Bool:
  match fs:
    case []:
      False{}
    case f <> t:
      Bool.or(od.on.stack.at(f, k), od.on.stack(t, k))

# a root: walked from, unless put out already
def od.root(+deps: List<&2, List<&2, Nat>>, +r: Nat, rt: List<&2, Nat>, +done: List<&2, Bool>, out: List<&2, Nat>, skip: Bool) -> od.W:
  match skip:
    case True{}:
      od.W{rt, [], done, out, False{}}
    case False{}:
      od.W{rt, [od.F{r, Maybe.default(&2, List<&2, Nat>, List.get(&2, List<&2, Nat>, deps, r), [])}], done, out, False{}}

# a call below: walked into, unless put out already or on the way there
def od.call(+deps: List<&2, List<&2, Nat>>, +d: Nat, roots: List<&2, Nat>, fs: List<&2, od.F>, done: List<&2, Bool>, out: List<&2, Nat>, skip: Bool) -> od.W:
  match skip:
    case True{}:
      od.W{roots, fs, done, out, False{}}
    case False{}:
      od.W{roots, od.F{d, Maybe.default(&2, List<&2, Nat>, List.get(&2, List<&2, Nat>, deps, d), [])} <> fs, done, out, False{}}

def od.frame(+deps: List<&2, List<&2, Nat>>, +k: Nat, ds: List<&2, Nat>, +fs: List<&2, od.F>, roots: List<&2, Nat>, +done: List<&2, Bool>, out: List<&2, Nat>) -> od.W:
  match ds:
    case []:
      od.W{roots, fs, List.set(&2, Bool, done, k, True{}), k <> out, False{}}
    case +d <> +dt:
      od.call(deps, d, roots, od.F{k, dt} <> fs, done, out, Bool.or(od.got(done, d), od.on.stack(od.F{k, dt} <> fs, d)))

def od.step(+deps: List<&2, List<&2, Nat>>, fs: List<&2, od.F>, roots: List<&2, Nat>, +done: List<&2, Bool>, out: List<&2, Nat>) -> od.W:
  match fs roots:
    case Nil{} Nil{}:
      od.W{[], [], done, out, True{}}
    case Nil{} +r <> rt:
      od.root(deps, r, rt, done, out, od.got(done, r))
    case od.F{k, ds} <> ft _:
      od.frame(deps, k, ds, ft, roots, done, out)

# the walk, a step at a time. It takes at most a step per root, per call
# below and per block put out, and one to see it is over: its fuel is that
# bound, counted before (od.fuel), so it never runs out
def od.walk(fuel: Nat, +deps: List<&2, List<&2, Nat>>, w: od.W) -> od.W:
  match fuel w:
    case 0n x:
      x
    case 1n+p od.W{roots, fs, done, out, True{}}:
      od.W{roots, fs, done, out, True{}}
    case 1n+p od.W{roots, fs, done, out, False{}}:
      od.walk(p, deps, od.step(deps, fs, roots, done, out))

def od.sum(xs: List<&2, List<&2, Nat>>, acc: Nat) -> Nat:
  match xs:
    case []:
      acc
    case x <> t:
      od.sum(t, Nat.add(acc, List.length(&2, Nat, x)))

def od.fuel(+n: Nat, +deps: List<&2, List<&2, Nat>>) -> Nat:
  Nat.add(Nat.add(Nat.add(n, n), od.sum(deps, 0n)), 2n)

def od.texts(ks: List<&2, Nat>, +cs: List<&2, od.C>) -> List<&2, String>:
  match ks:
    case []:
      []
    case i <> t:
      od.c.text(Maybe.default(&2, od.C, List.get(&2, od.C, cs, i), od.C{"", ""})) <> od.texts(t, cs)

def od.fixed.of(+cs: List<&2, od.C>, w: od.W) -> Maybe<&2, String>:
  match w:
    case od.W{roots, fs, done, out, True{}}:
      Some{String.join(od.texts(List.reverse(&2, Nat, out), cs), "\n")}
    case od.W{roots, fs, done, out, False{}}:
      None{}

def od.fixed.go(+cs: List<&2, od.C>, +n: Nat, +deps: List<&2, List<&2, Nat>>) -> Maybe<&2, String>:
  od.fixed.of(cs, od.walk(od.fuel(n, deps), deps, od.W{List.range(n), [], List.replicate(Bool, n, False{}), [], False{}}))

# the file's blocks, each after the blocks below it that it calls
def od.fixed(+cs: List<&2, od.C>) -> Maybe<&2, String>:
  od.fixed.go(cs, List.length(&2, od.C, cs), od.deps(cs, cs, 0n))

def od.write(+path: String, +cs: List<&2, od.C>, m: Maybe<&2, String>) -> IO(Unit):
  match m:
    case Some{text}:
      Bool.pick(IO(Unit), List.is_empty(&2, od.C, cs), IO.pure(Unit, Unit{}), S.mu.must(Unit, "write " ++ path, S.mu.put(path, text)))
    case None{}:
      IO.die(Unit, 1, "order: the walk ran out (a bug)")

def od.run(fix: Bool, +path: String, +cs: List<&2, od.C>) -> IO(Unit):
  match fix:
    case True{}:
      od.write(path, cs, od.fixed(cs))
    case False{}:
      IO.write(od.list.go(cs, cs, 0n, ""))

# the command line: --fix (the first argument), the file (the last)
type od.A is Data:
  od.A{fix: Bool, path: String}

def od.args.put(+first: Bool, +x: String, a: od.A) -> od.A:
  match a:
    case od.A{fix, path}:
      od.A{Bool.pick(Bool, first, String.eq(x, "--fix"), fix), x}

def od.args.go(xs: List<String>, +first: Bool, a: od.A) -> od.A:
  match xs:
    case []:
      a
    case x <> t:
      od.args.go(t, False{}, od.args.put(first, x, a))

def od.args(xs: List<String>) -> od.A:
  match xs:
    case []:
      od.A{False{}, ""}
    case p <> t:
      od.args.go(t, True{}, od.A{False{}, ""})

def od.main(a: od.A) -> IO(Unit):
  match a:
    case od.A{fix, +path}:
      do IO<Unit>:
        src : String <- S.mu.must(String, "read " ++ path, S.mu.read_file(path))
        od.run(fix, path, od.blocks(src))

def main() -> IO(Unit):
  do IO<Unit>:
    argv : List<String> <- IO.args()
    od.main(od.args(argv))
