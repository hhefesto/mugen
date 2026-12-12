
import Base
import ./Sys.bend as S
import ./Text.bend as T
import ./Json.bend as J
import ./Clock.bend as C
import ./Store.bend as St
import ./Memory.bend as M
import ./Move.bend as Mv

# MoveRun: `mugen move OLD`: a data dir's replies given the kind "mugen". A
# dir written before 0.36.0 keeps them under another kind (OLD, which no
# file here names: README.md says which); the view, a zoom, the screens and
# mugen-app know a reply by "mugen" alone. With mugen quit (the dir's lock
# is taken, as a running mugen takes it):
#
#   1. main/, tree/ and docs/agent/ are written anew under DIR/move.new,
#      each line as Move.bend makes it; main.idx and tree.idx are made anew
#      for them, a slot a line as Store.bend's own indexing gives it
#      (`st.rec.slot`, `st.rec.meta`), and idx.json says how far they go;
#   2. every line moved is read back as JSON beside the line it was: the
#      kind and the size differ, by the kinds' bytes, and nothing else;
#   3. only if no line failed that, and none of OLD's is left without a size,
#      the old logs and indexes go to DIR/before-move (never written to:
#      they are the backup) and the new ones take their place.
#
# Nothing is written when DIR/move.new or DIR/before-move is there (a move
# cut short, an earlier one's backup), or when a log's directory holds
# more than its .jsonl files. A line that is no JSON (one a crash cut
# short) is left as it is, with no slot, as Store's indexing leaves it.
#
# view.json, history, reminders.json, the images and the work dirs are left
# as they are. A dir with nothing of OLD's is written the same but for
# nothing, so a second run harms nothing.
#
# Side by side: the files are read sixteen at a time and each one's lines
# turned, read and measured at once (a parallel call a half, across the
# files and within one); the reads, the writes and the slots put are the
# event loop's, one after another, in the files' order (a later line of a
# slot must win, as in Store's indexing).
#
# Every def is prefixed `mr.` (a program's defs share one namespace).

# a file to move: where it is, where it goes, its day (0: an agent's log)
type mr.F is Data:
  mr.F{src: String, dst: String, day: U32}

# a line after the move: its text; what was done (Move.bend's verdict, and 3:
# moved, but not the same record read back); its bytes; whether it has a
# slot, the slot and its meta word
type mr.L is Data:
  mr.L{text: String, verdict: U32, len: U32, has: Bool, slot: U32, meta: U32}

type mr.Slot is Data:
  mr.Slot{slot: U32, at: U32, len: U32, meta: U32}

# a file after the move: its text, the lines moved, the lines that stop the
# move, its slots, where its last whole line ends
type mr.Out is Data:
  mr.Out{text: String, moved: U32, odd: U32, slots: List<&2, mr.Slot>, end: U32}

# a log's sum: its files, the lines moved, the lines that stop the move,
# its last file's day and end
type mr.Tot is Data:
  mr.Tot{files: U32, moved: U32, odd: U32, day: U32, end: U32}

def mr.tot.odd(t: mr.Tot) -> U32:
  match t:
    case mr.Tot{f, m, o, d, e}:
      o

def mr.tot.end(t: mr.Tot) -> St.st.End:
  match t:
    case mr.Tot{f, m, o, d, e}:
      St.st.End{d, e}

def mr.tot.add(t: mr.Tot, +moved: U32, +odd: U32, +day: U32, +end: U32) -> mr.Tot:
  match t:
    case mr.Tot{f, m, o, d, e}:
      mr.Tot{(f + 1 : U32), (m + moved : U32), (o + odd : U32), day, end}

# The check -------------------------------------------------------------------

def mr.same.line(a: Maybe<&2, String>, b: Maybe<&2, String>) -> Bool:
  match a b:
    case None{} None{}:
      True{}
    case Some{x} Some{y}:
      String.eq(x, y)
    case _ _:
      False{}

# a message read back: the kinds as asked, the size by their bytes, the rest
# the same
def mr.same.root(a: St.st.Root, b: St.st.Root, +from: String, +to: String) -> Bool:
  match a b:
    case St.st.Root{i1, k1, t1, +s1, d1, l1, m1} St.st.Root{i2, k2, t2, +s2, d2, l2, m2}:
      Bool.and(Bool.and(String.eq(k1, from), String.eq(k2, to)),
        Bool.and(Bool.and(U32.is_eq(i1, i2), String.eq(t1, t2)),
          Bool.and(Bool.and(String.eq(d1, d2), Bool.not(Bool.xor(m1, m2))),
            Bool.and(mr.same.line(l1, l2), Nat.is_eq(Nat.add(U32.to_nat(s2), String.length(from)), Nat.add(U32.to_nat(s1), String.length(to)))))))

def mr.num(+j: J.Json, +k: String) -> Nat:
  Maybe.default(&2, Nat, J.js.num(j, k), 0n)

def mr.str(+j: J.Json, +k: String) -> String:
  Maybe.default(&2, String, J.js.str(j, k), "")

# a node read back: its text's kind as asked, its size the text's bytes,
# the rest the same
def mr.same.node(+a: J.Json, +b: J.Json, +from: String, +to: String) -> Bool:
  +ta = mr.str(a, "text")
  +tb = mr.str(b, "text")
  Bool.and(Bool.and(Nat.is_eq(mr.num(a, "l"), mr.num(b, "l")), Nat.is_eq(mr.num(a, "i"), mr.num(b, "i"))),
    Bool.and(Bool.and(String.starts_with(ta, from ++ ": "), String.eq(tb, to ++ ": " ++ String.drop(ta, Nat.add(String.length(from), 2n)))),
      Bool.and(Nat.is_eq(Nat.add(mr.num(b, "size"), String.length(from)), Nat.add(mr.num(a, "size"), String.length(to))),
        Nat.is_eq(mr.num(b, "size"), U32.to_nat(T.tx.bytes(tb))))))

def mr.same.on(node: Bool, +a: J.Json, +b: J.Json, +from: String, +to: String) -> Bool:
  match node:
    case True{}:
      mr.same.node(a, b, from, to)
    case False{}:
      mr.same.root(St.st.root.of(a), St.st.root.of(b), from, to)

def mr.same(node: Bool, a: Maybe<&2, J.Json>, b: Maybe<&2, J.Json>, +from: String, +to: String) -> Bool:
  match a b:
    case Some{+x} Some{+y}:
      mr.same.on(node, x, y, from, to)
    case _ _:
      False{}

# Lines -----------------------------------------------------------------------

def mr.moved(node: Bool, +line: String, +from: String, +to: String) -> Mv.mv.Line:
  match node:
    case True{}:
      Mv.mv.node(line, from, to)
    case False{}:
      Mv.mv.root(line, from, to)

def mr.stream(node: Bool) -> String:
  match node:
    case True{}:
      "tree"
    case False{}:
      "main"

# a line's slot and meta, as Store's indexing reads them off its record
def mr.l.of(+text: String, +v: U32, +node: Bool, slots: Bool, m: Maybe<&2, J.Json>) -> mr.L:
  match slots m:
    case True{} Some{+j}:
      mr.L{text, v, T.tx.bytes(text), True{}, St.st.rec.slot(mr.stream(node), j), St.st.rec.meta(mr.stream(node), j)}
    case _ _:
      mr.L{text, v, T.tx.bytes(text), False{}, 0, 0}

# a line Move.bend changed (v: 1 moved, 2 of the old kind with no size),
# beside what it was read as: 4 when it was no JSON at all; 1 when the new
# line reads back as the same record but for the kind and the size, 3 when
# it does not; 2 as it is
def mr.verdict.json(old: Maybe<&2, J.Json>, +v: U32, +node: Bool, new: String, +from: String, +to: String) -> U32:
  match old:
    case None{}:
      4
    case Some{j}:
      Bool.pick(U32, U32.is_eq(v, 2), 2, Bool.pick(U32, mr.same(node, Some{j}, J.js.read(new), from, to), 1, 3))

def mr.verdict.on(left: Bool, +v: U32, +node: Bool, old: String, new: String, +from: String, +to: String) -> U32:
  match left:
    case True{}:
      0
    case False{}:
      mr.verdict.json(J.js.read(old), v, node, new, from, to)

# what was done, after the check
def mr.verdict(+v: U32, +node: Bool, old: String, new: String, +from: String, +to: String) -> U32:
  mr.verdict.on(U32.is_eq(v, 0), v, node, old, new, from, to)

# The fast prefix matcher assumes Store's layout. If a valid old record
# arrived with other spacing or key order, refuse instead of skipping it.
def mr.left.json(node: Bool, +j: J.Json, +from: String) -> Bool:
  match node:
    case True{}:
      Bool.and(Nat.is_eq(mr.num(j, "l"), 0n), String.starts_with(mr.str(j, "text"), from ++ ": "))
    case False{}:
      String.eq(mr.str(j, "kind"), from)

# One older writer stored the five fields sorted. Accept that shape only
# if it serializes to the same bytes before changing the two fields.
# Reuse the same postcondition as the ordinary layout, including the
# size delta, and never rewrite the message body or a nested key.
def mr.sorted(+j: J.Json, +from: String, +to: String) -> Maybe<&2, String>:
  match j:
    case J.JObj{[J.JKv{+a, d}, J.JKv{+b, i}, J.JKv{+c, J.JStr{k}}, J.JKv{+e, J.JNum{raw}}, J.JKv{+f, t}]}:
      +keys = Bool.and(Bool.and(String.eq(a, "date"), String.eq(b, "i")), Bool.and(String.eq(c, "kind"), Bool.and(String.eq(e, "size"), String.eq(f, "text"))))
      +n = Mv.mv.sized(raw, String.length(to), String.length(from))
      Bool.pick(Maybe<&2, String>, Bool.and(keys, String.eq(k, from)),
        Some{J.js.write(J.JObj{[J.JKv{a, d}, J.JKv{b, i}, J.JKv{c, J.JStr{to}}, J.JKv{e, J.JNum{n}}, J.JKv{f, t}]})}, None{})
    case _:
      None{}

def mr.other.on(+old: String, +j: J.Json, +slots: Bool, +from: String, +to: String, m: Maybe<&2, String>) -> mr.L:
  match m:
    case None{}:
      mr.l.of(old, 3, False{}, slots, Some{j})
    case Some{+new}:
      +ok = Bool.and(String.eq(old, J.js.write(j)), mr.same(False{}, Some{j}, J.js.read(new), from, to))
      mr.l.of(new, Bool.pick(U32, ok, 1, 3), False{}, slots, J.js.read(new))

def mr.other(left: Bool, +node: Bool, +text: String, +j: J.Json, +slots: Bool, +from: String, +to: String) -> mr.L:
  match left node:
    case True{} False{}:
      mr.other.on(text, j, slots, from, to, mr.sorted(j, from, to))
    case True{} True{}:
      mr.l.of(text, 3, True{}, slots, Some{j})
    case False{} n:
      mr.l.of(text, 0, n, slots, Some{j})

def mr.left(+text: String, +node: Bool, +slots: Bool, +from: String, +to: String, m: Maybe<&2, J.Json>) -> mr.L:
  match m:
    case None{}:
      mr.L{text, 0, T.tx.bytes(text), False{}, 0, 0}
    case Some{+j}:
      mr.other(mr.left.json(node, j, from), node, text, j, slots, from, to)

# the line kept: as it was, with no slot, when it was no JSON (a line a
# crash cut short, ended since, that begins as one of the old kind does:
# nothing reads it, and Store's indexing skips it too); else as made
def mr.l.pick(gone: Bool, +old: String, +new: String, +v: U32, +node: Bool, +slots: Bool) -> mr.L:
  match gone:
    case True{}:
      mr.L{old, 0, T.tx.bytes(old), False{}, 0, 0}
    case False{}:
      mr.l.of(new, v, node, slots, J.js.read(new))

def mr.line.at(+old: String, l: Mv.mv.Line, +node: Bool, +slots: Bool, +from: String, +to: String) -> mr.L:
  match l:
    case Mv.mv.Line{t, 0}:
      mr.left(t, node, slots, from, to, J.js.read(t))
    case Mv.mv.Line{+t, +v}:
      +w = mr.verdict(v, node, old, t, from, to)
      mr.l.pick(U32.is_eq(w, 4), old, t, w, node, slots)

# a line of a log after the move (mode: 0 a message of main/, 1 a node, 2 a
# message of an agent's log, which has no index)
def mr.line(+mode: U32, +line: String, +from: String, +to: String) -> mr.L:
  mr.line.at(line, mr.moved(U32.is_eq(mode, 1), line, from, to), U32.is_eq(mode, 1), U32.is_ne(mode, 2), from, to)

def mr.lines.seq(ls: List<&2, String>, +mode: U32, +from: String, +to: String) -> List<&2, mr.L>:
  match ls:
    case []:
      []
    case l <> t:
      mr.line(mode, l, from, to) <> mr.lines.seq(t, mode, from, to)

# the lines in halves at once, p times over
def mr.lines.par(p: Nat, +ls: List<&2, String>, +mode: U32, +from: String, +to: String) -> List<&2, mr.L>:
  match p:
    case 0n:
      mr.lines.seq(ls, mode, from, to)
    case 1n+(+q):
      +k = Nat.div(List.length(&2, String, ls), 2n)
      a b = mr.lines.par(q, List.take(&2, String, ls, k), mode, from, to) mr.lines.par(q, List.drop(&2, String, ls, k), mode, from, to)
      List.append(&2, mr.L, a, b)

# Files -----------------------------------------------------------------------

def mr.slots.put(has: Bool, s: mr.Slot, ss: List<&2, mr.Slot>) -> List<&2, mr.Slot>:
  match has:
    case True{}:
      s <> ss
    case False{}:
      ss

def mr.fold.put(text: String, +v: U32, has: Bool, s: mr.Slot, o: mr.Out) -> mr.Out:
  match o:
    case mr.Out{rest, moved, odd, slots, end}:
      mr.Out{String.append(text, SCon{Chr{10}, rest}), (moved + Bool.pick(U32, U32.is_eq(v, 1), 1, 0) : U32), (odd + Bool.pick(U32, U32.is_ge(v, 2), 1, 0) : U32), mr.slots.put(has, s, slots), end}

# the lines one under another, each at the byte the one before ends at;
# `tail` is what the file has past its last newline (none, or a line a
# crash cut short: kept as it is, with no slot, as Store's indexing leaves it)
def mr.fold(ls: List<&2, mr.L>, +at: U32, tail: String) -> mr.Out:
  match ls:
    case []:
      mr.Out{tail, 0, 0, [], at}
    case mr.L{text, v, +len, has, slot, meta} <> t:
      mr.fold.put(text, v, has, mr.Slot{slot, at, len, meta}, mr.fold(t, ((at + len : U32) + 1 : U32), tail))

# a file's whole lines, and what comes past its last newline
type mr.Ps is Data:
  mr.Ps{lines: List<&2, String>, tail: String}

def mr.pieces.put(x: String, p: mr.Ps) -> mr.Ps:
  match p:
    case mr.Ps{ls, tail}:
      mr.Ps{x <> ls, tail}

def mr.pieces(ps: List<&2, String>) -> mr.Ps:
  match ps:
    case []:
      mr.Ps{[], ""}
    case [x]:
      mr.Ps{[], x}
    case x <> t:
      mr.pieces.put(x, mr.pieces(t))

def mr.file.of(p: mr.Ps, +mode: U32, +from: String, +to: String) -> mr.Out:
  match p:
    case mr.Ps{ls, tail}:
      mr.fold(mr.lines.par(2n, ls, mode, from, to), 0, tail)

# a file's text after the move
def mr.file(text: String, +mode: U32, +from: String, +to: String) -> mr.Out:
  mr.file.of(mr.pieces(String.split(text, '\n')), mode, from, to)

def mr.seq(xs: List<&2, String>, +mode: U32, +from: String, +to: String) -> List<&2, mr.Out>:
  match xs:
    case []:
      []
    case x <> t:
      mr.file(x, mode, from, to) <> mr.seq(t, mode, from, to)

# the files side by side: a half a parallel call, d levels deep
def mr.par(d: Nat, +xs: List<&2, String>, +n: Nat, +mode: U32, +from: String, +to: String) -> List<&2, mr.Out>:
  match d:
    case 0n:
      mr.seq(xs, mode, from, to)
    case 1n+k:
      +e = k
      +h = Nat.div(n, 2n)
      a b = mr.par(e, List.take(&2, String, xs, h), h, mode, from, to) mr.par(e, List.drop(&2, String, xs, h), Nat.sub(n, h), mode, from, to)
      List.append(&2, mr.Out, a, b)

# Reading and writing ---------------------------------------------------------

def mr.read(fs: List<&2, mr.F>, acc: List<&2, String>) -> IO(List<&2, String>):
  match fs:
    case []:
      IO.pure(List<&2, String>, List.reverse(&2, String, acc))
    case mr.F{+src, dst, day} <> rest:
      do IO<List<&2, String>>:
        t : String <- S.mu.must(String, "read " ++ src, S.mu.read_file(src))
        mr.read(rest, t <> acc)

def mr.put(ss: List<&2, mr.Slot>, +idx: String, +day: U32) -> IO(Unit):
  match ss:
    case []:
      IO.pure(Unit, Unit{})
    case mr.Slot{slot, at, len, meta} <> t:
      do IO<Unit>:
        Unit <- S.mu.must(Unit, "write " ++ idx, S.mu.slot_put(idx, U32.to_nat(slot), at, day, len, meta, 0))
        mr.put(t, idx, day)

# each file written whole (fsynced, then moved in place), its slots put
def mr.write(fs: List<&2, mr.F>, os: List<&2, mr.Out>, +idx: String, t: mr.Tot) -> IO(mr.Tot):
  match fs os:
    case Con{mr.F{src, +dst, +day}, frest} Con{mr.Out{text, +moved, +odd, slots, +end}, orest}:
      do IO<mr.Tot>:
        Unit <- S.mu.must(Unit, "write " ++ dst, S.mu.save(dst, text, 1))
        Unit <- mr.put(slots, idx, day)
        mr.write(frest, orest, idx, mr.tot.add(t, moved, odd, day, end))
    case _ _:
      IO.pure(mr.Tot, t)

# the files, sixteen at a time
def mr.groups(fuel: Nat, fs: List<&2, mr.F>, +mode: U32, +from: String, +to: String, +idx: String, t: mr.Tot) -> IO(mr.Tot):
  match fuel fs:
    case 0n rest:
      IO.pure(mr.Tot, t)
    case 1n+k Nil{}:
      IO.pure(mr.Tot, t)
    case 1n+k Con{+f, +rest}:
      +all = {f <> rest : List<&2, mr.F>}
      +now = List.take(&2, mr.F, all, 16n)
      do IO<mr.Tot>:
        +xs : List<&2, String> <- mr.read(now, [])
        t2 : mr.Tot <- mr.write(now, mr.par(4n, xs, List.length(&2, String, xs), mode, from, to), idx, t)
        mr.groups(k, List.drop(&2, mr.F, all, 16n), mode, from, to, idx, t2)

def mr.day(days: Bool, +name: String) -> U32:
  match days:
    case True{}:
      C.ck.day_of(name)
    case False{}:
      0

def mr.files(names: List<&2, String>, +src: String, +dst: String, +days: Bool) -> List<&2, mr.F>:
  match names:
    case []:
      []
    case +n <> t:
      mr.F{src ++ "/" ++ n, dst ++ "/" ++ n, mr.day(days, n)} <> mr.files(t, src, dst, days)

# an index made, empty, for a log that has one
def mr.idx.new(has: Bool, +idx: String) -> IO(Unit):
  match has:
    case True{}:
      IO.bind(Nat, Unit, S.mu.must(Nat, "make " ++ idx, S.mu.append(idx, "", 0)), n => IO.pure(Unit, Unit{}))
    case False{}:
      IO.pure(Unit, Unit{})

# A missing subdirectory is normal (e.g. there may be no agents).
# Anything else is NOT an empty log. Never swap one over unreadable data.
def mr.list.got(+path: String, r: Result<&1, &1, U32 & String, List<&2, String>>) -> IO(List<&2, String>):
  match r:
    case Done{xs}:
      IO.pure(List<&2, String>, xs)
    case Fail{(code, why)}:
      Bool.pick(IO(List<&2, String>), U32.is_eq(code, 2), IO.pure(List<&2, String>, []),
        IO.die(List<&2, String>, 1, "mugen: cannot list " ++ path ++ ": " ++ why))

def mr.list(+path: String) -> IO(List<&2, String>):
  IO.bind(Result<&1, &1, U32 & String, List<&2, String>>, List<&2, String>, S.mu.ls(path), mr.list.got(path))

# a log (DIR/sub's .jsonl files) written anew as NEW/out, its index NEW/out.idx
def mr.log(+dir: String, +new: String, +sub: String, +out: String, +mode: U32, +from: String, +to: String) -> IO(mr.Tot):
  do IO<mr.Tot>:
    ls : List<&2, String> <- mr.list(dir ++ "/" ++ sub)
    +names : List<&2, String> = St.st.jsonl(ls)
    Unit <- S.mu.must(Unit, "mkdir " ++ out, S.mu.mkdirs(new ++ "/" ++ out))
    Unit <- mr.idx.new(U32.is_ne(mode, 2), new ++ "/" ++ out ++ ".idx")
    mr.groups(Nat.add(List.length(&2, String, names), 1n), mr.files(names, dir ++ "/" ++ sub, new ++ "/" ++ out, U32.is_ne(mode, 2)), mode, from, to, new ++ "/" ++ out ++ ".idx", mr.Tot{0, 0, 0, 0, 0})

# The swap --------------------------------------------------------------------

def mr.ran(+what: String, o: S.mu.Out) -> IO(Unit):
  match o:
    case S.mu.Out{+status, out, err}:
      Bool.pick(IO(Unit), U32.is_eq(status, 0), IO.pure(Unit, Unit{}), IO.die(Unit, 1, "mugen: " ++ what ++ ": " ++ T.tx.trim(err)))

# a file or a directory renamed (mv -T: never into a directory that is there)
def mr.mv(+a: String, +b: String) -> IO(Unit):
  IO.bind(S.mu.Out, Unit, S.mu.run("mv", ["-T", "--", a, b], "", 65536, 600000), o => mr.ran("move " ++ a ++ " to " ++ b, o))

def mr.there(r: Result<&1, &1, U32 & String, Nat>) -> Bool:
  match r:
    case Done{n}:
      True{}
    case Fail{e}:
      False{}

def mr.mv.on(there: Bool, +a: String, +b: String) -> IO(Unit):
  match there:
    case True{}:
      mr.mv(a, b)
    case False{}:
      IO.pure(Unit, Unit{})

# renamed, if it is there
def mr.mv.if(+a: String, +b: String) -> IO(Unit):
  IO.bind(Result<&1, &1, U32 & String, Nat>, Unit, S.mu.size(a), r => mr.mv.on(mr.there(r), a, b))

def mr.absent.on(there: Bool, +path: String, +why: String) -> IO(Unit):
  match there:
    case True{}:
      IO.die(Unit, 1, "mugen: " ++ path ++ " is there already: " ++ why)
    case False{}:
      IO.pure(Unit, Unit{})

def mr.absent(+path: String, +why: String) -> IO(Unit):
  IO.bind(Result<&1, &1, U32 & String, Nat>, Unit, S.mu.size(path), r => mr.absent.on(mr.there(r), path, why))

# the old logs and indexes to OLD (the backup), the new ones in their place
def mr.swap(+dir: String, +new: String, +old: String) -> IO(Unit):
  do IO<Unit>:
    Unit <- S.mu.must(Unit, "mkdir " ++ old, S.mu.mkdirs(old))
    Unit <- S.mu.must(Unit, "mkdir docs", S.mu.mkdirs(dir ++ "/docs"))
    o : S.mu.Out <- S.mu.run("sync", [new ++ "/main.idx", new ++ "/tree.idx"], "", 65536, 600000)
    Unit <- mr.ran("sync the new indexes", o)
    Unit <- mr.mv.if(dir ++ "/main", old ++ "/main")
    Unit <- mr.mv.if(dir ++ "/tree", old ++ "/tree")
    Unit <- mr.mv.if(dir ++ "/docs/agent", old ++ "/agent")
    Unit <- mr.mv.if(dir ++ "/main.idx", old ++ "/main.idx")
    Unit <- mr.mv.if(dir ++ "/tree.idx", old ++ "/tree.idx")
    Unit <- mr.mv.if(dir ++ "/idx.json", old ++ "/idx.json")
    Unit <- mr.mv(new ++ "/main", dir ++ "/main")
    Unit <- mr.mv(new ++ "/tree", dir ++ "/tree")
    Unit <- mr.mv(new ++ "/agent", dir ++ "/docs/agent")
    Unit <- mr.mv(new ++ "/main.idx", dir ++ "/main.idx")
    Unit <- mr.mv(new ++ "/tree.idx", dir ++ "/tree.idx")
    Unit <- mr.mv(new ++ "/idx.json", dir ++ "/idx.json")
    o2 : S.mu.Out <- S.mu.run("rmdir", ["--", new], "", 65536, 600000)
    mr.ran("remove " ++ new, o2)

# The move --------------------------------------------------------------------

def mr.letters(s: String) -> Bool:
  match s:
    case SNil{}:
      True{}
    case SCon{Chr{+c}, t}:
      Bool.and(Bool.and(U32.is_ge(c, 97), U32.is_le(c, 122)), mr.letters(t))

# Never relabel the user, another AI, or other non-reply records.
def mr.reserved(+k: String) -> Bool:
  Bool.or(Bool.or(String.eq(k, "user"), String.eq(k, "ai")),
    Bool.or(Bool.or(String.eq(k, "note"), String.eq(k, "work")),
      Bool.or(String.eq(k, "tool"), String.eq(k, "echo"))))

def mr.kind.ok(+k: String) -> Bool:
  Bool.and(Bool.not(Bool.or(String.is_empty(k), mr.reserved(k))), mr.letters(k))

def mr.locked(+dir: String, r: Result<&1, &1, U32 & String, Unit>) -> IO(Unit):
  match r:
    case Done{u}:
      IO.pure(Unit, Unit{})
    case Fail{e}:
      IO.die(Unit, 1, "mugen: " ++ dir ++ " is open: a mugen runs on it. Quit it first (/quit), then move.")

def mr.n(+n: U32, +one: String, +many: String) -> String:
  U32.show(n) ++ " " ++ Bool.pick(String, U32.is_eq(n, 1), one, many)

def mr.said(+what: String, t: mr.Tot) -> String:
  match t:
    case mr.Tot{+f, +m, o, d, e}:
      "  " ++ what ++ ": " ++ mr.n(m, "line", "lines") ++ " moved, in " ++ mr.n(f, "file", "files")

def mr.report(+dir: String, +from: String, +to: String, a: mr.Tot, b: mr.Tot, c: mr.Tot) -> String:
  "mugen: " ++ dir ++ ": the replies of kind \"" ++ from ++ "\" are \"" ++ to ++ "\" now.\n"
    ++ mr.said("main/ (the messages)", a) ++ "\n"
    ++ mr.said("tree/ (the messages' own lines)", b) ++ "\n"
    ++ mr.said("docs/agent/ (the agents' logs)", c) ++ "\n"
    ++ "The logs and indexes as they were: " ++ dir ++ "/before-move (keep this backup)."

def mr.stop(+new: String, +odd: U32) -> IO(Unit):
  IO.die(Unit, 1, "mugen: nothing moved: " ++ mr.n(odd, "line", "lines") ++ " of the old kind could not be moved (unsupported layout, no size, or not the same record read back). The dir is as it was; what was written is in " ++ new ++ " (remove it before another try).")

def mr.end(sound: Bool, +dir: String, +new: String, +old: String, +from: String, +to: String, +a: mr.Tot, +b: mr.Tot, +c: mr.Tot) -> IO(Unit):
  match sound:
    case False{}:
      mr.stop(new, ((mr.tot.odd(a) + mr.tot.odd(b) : U32) + mr.tot.odd(c) : U32))
    case True{}:
      do IO<Unit>:
        Unit <- S.mu.must(Unit, "save idx.json", S.mu.save(new ++ "/idx.json", M.me.idx.json(M.me.Ends{mr.tot.end(a), mr.tot.end(b)}), 1))
        Unit <- mr.swap(dir, new, old)
        IO.print(mr.report(dir, from, to, a, b, c))

def mr.plain.on(ok: Bool, +path: String) -> IO(Unit):
  match ok:
    case True{}:
      IO.pure(Unit, Unit{})
    case False{}:
      IO.die(Unit, 1, "mugen: nothing moved: " ++ path ++ " holds more than logs (.jsonl files), and the move would leave the rest behind in the backup. Move it away, then move again.")

# a log's directory holds its .jsonl files alone (it goes to the backup
# whole, and only the logs are written anew)
def mr.plain(+dir: String, +sub: String) -> IO(Unit):
  do IO<Unit>:
    +all : List<&2, String> <- mr.list(dir ++ "/" ++ sub)
    mr.plain.on(Nat.is_eq(List.length(&2, String, all), List.length(&2, String, St.st.jsonl(all))), dir ++ "/" ++ sub)

def mr.go(+dir: String, +from: String, +to: String) -> IO(Unit):
  +new = dir ++ "/move.new"
  +old = dir ++ "/before-move"
  do IO<Unit>:
    Unit <- S.mu.must(Unit, "mkdir " ++ dir, S.mu.mkdirs(dir))
    lk : Result<&1, &1, U32 & String, Unit> <- S.mu.lock(dir ++ "/lock")
    Unit <- mr.locked(dir, lk)
    Unit <- mr.absent(new, "a move that did not finish left it. Look at it, remove it, then move again.")
    Unit <- mr.absent(old, "an earlier move's backup. Move it away (or delete it), then move again.")
    Unit <- mr.plain(dir, "main")
    Unit <- mr.plain(dir, "tree")
    Unit <- mr.plain(dir, "docs/agent")
    +a : mr.Tot <- mr.log(dir, new, "main", "main", 0, from, to)
    +b : mr.Tot <- mr.log(dir, new, "tree", "tree", 1, from, to)
    +c : mr.Tot <- mr.log(dir, new, "docs/agent", "agent", 2, from, to)
    mr.end(U32.is_eq(((mr.tot.odd(a) + mr.tot.odd(b) : U32) + mr.tot.odd(c) : U32), 0), dir, new, old, from, to, a, b, c)

def mr.run.on(ok: Bool, +dir: String, +from: String, +to: String) -> IO(Unit):
  match ok:
    case True{}:
      mr.go(dir, from, to)
    case False{}:
      IO.die(Unit, 1, "mugen: move takes the kind the replies have now, in small letters (README.md, Moving a data dir): mugen move KIND")

# `mugen move OLD`: DIR's replies of kind OLD made mugen's
def mr.run(+dir: String, +from: String, +to: String) -> IO(Unit):
  mr.run.on(Bool.and(mr.kind.ok(from), Bool.not(String.eq(from, to))), dir, from, to)
