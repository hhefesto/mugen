
import Base
import ../Sys.bend as S
import ../Clock.bend as K
import ../Cache.bend as Ca
import ../Usage.bend as U

# UsageImport: the requests of mugen's calls made before mugen kept them
# (Usage.bend, from 0.35.0), read from Claude Code's own transcripts, which
# keep every request's tokens (Claude Code deletes a transcript after 30
# days, so that far back). `nix run .#usage-import` (tools/usage-import.sh)
# runs it: jq first takes from each transcript line the few fields below
# (tools/usage-import.jq: a transcript holds the whole view at every turn,
# 5 GB a month here, and jq reads that in seconds), a tab between them:
#
#   a  DATE  SESSION  WHO  MESSAGE  MODEL  IN  READ  MADE    an output
#   u  DATE  SESSION  WHO  PROMPT  COMPACTION                a user line
#   s  ""    SESSION  WHO  TOOLS  GOAL                       the request's shape
#
# (WHO: the work dir's name, main or an agent's; PROMPT 1: a message, not
# tool results; COMPACTION 1: it asks for a summary; GOAL 1: the system
# prompt is a goal check's.) All that it means is here: a message's lines
# (a content block each) are one request; the one after a prompt is its
# turn's first; a session is a summary's, a goal check's, an agent's or a
# turn's. Each request becomes Usage.bend's line, in the day file of its
# local day, DIR/DAY.cc.jsonl. An import done again writes each day anew,
# but leaves a day whose file an earlier import left larger (ui.place).
#
#   usageimport DIR FILE...    the fields' files, the oldest transcripts first
#
# The files are read sixteen at a time and turned into lines side by side
# (a parallel call a half), then written in order.
#
# Every def is prefixed `ui.` (a program's defs share one namespace).

# a request's line and the day file it goes to
type ui.Out is Data:
  ui.Out{day: U32, line: String}

# The session being read: its id; whether it asked for a summary; whether
# it checks a goal; whether a prompt came since its last request; the
# message of its last request; the lines so far (the newest first)
type ui.St is Data:
  ui.St{sid: String, comp: Bool, goal: Bool, pend: Bool, last: String, out: List<&2, ui.Out>}

def ui.st.out(s: ui.St) -> List<&2, ui.Out>:
  match s:
    case ui.St{i, c, g, p, l, o}:
      o

def ui.f(+fs: List<&2, String>, +i: Nat) -> String:
  Maybe.default(&2, String, List.get(&2, String, fs, i), "")

def ui.num(+fs: List<&2, String>, +i: Nat) -> Nat:
  Maybe.default(&2, Nat, Nat.read(ui.f(fs, i)), 0n)

def ui.one(+fs: List<&2, String>, +i: Nat) -> Bool:
  String.eq(ui.f(fs, i), "1")

# another session's line: the state begins anew
def ui.enter.on(same: Bool, s: ui.St, +sid: String) -> ui.St:
  match same s:
    case True{} x:
      x
    case False{} ui.St{i, c, g, p, l, o}:
      ui.St{sid, False{}, False{}, False{}, "", o}

def ui.st.sid(s: ui.St) -> String:
  match s:
    case ui.St{i, c, g, p, l, o}:
      i

def ui.enter(+s: ui.St, +sid: String) -> ui.St:
  ui.enter.on(String.eq(ui.st.sid(s), sid), s, sid)

# whose the session is: an agent's (its work dir is not main), a summary's,
# a goal check's, else a turn's
def ui.kind(+who: String, comp: Bool, goal: Bool) -> String:
  match comp goal:
    case True{} g:
      Bool.pick(String, String.eq(who, "main"), "sum", "agent")
    case False{} True{}:
      Bool.pick(String, String.eq(who, "main"), "check", "agent")
    case False{} False{}:
      Bool.pick(String, String.eq(who, "main"), "turn", "agent")

# the request's line onto the lines, unless it says no tokens (Claude
# Code's own outputs: a limit's notice) or no date
def ui.outs(none: Bool, o: List<&2, ui.Out>, +fs: List<&2, String>, +tz: U32, +kind: String, first: Bool) -> List<&2, ui.Out>:
  match none:
    case True{}:
      o
    case False{}:
      +at = K.ck.parse(ui.f(fs, 1n))
      ui.Out{K.ck.local_day(at, tz), U.us.line(at, ui.f(fs, 3n), kind, String.take(ui.f(fs, 2n), 8n), ui.f(fs, 5n), first, Ca.ca.U{ui.num(fs, 6n), ui.num(fs, 7n), ui.num(fs, 8n)})} <> o

# an output's line: a request, if its message is another than the last
def ui.a(dup: Bool, s: ui.St, +fs: List<&2, String>, +tz: U32) -> ui.St:
  match dup s:
    case True{} x:
      x
    case False{} ui.St{i, +c, +g, +p, l, o}:
      +none = Bool.or(Bool.not(U.us.date.ok(ui.f(fs, 1n))), Nat.is_eq(Nat.add(ui.num(fs, 6n), Nat.add(ui.num(fs, 7n), ui.num(fs, 8n))), 0n))
      ui.St{i, c, g, False{}, ui.f(fs, 4n), ui.outs(none, o, fs, tz, ui.kind(ui.f(fs, 3n), c, g), p)}

def ui.st.last(s: ui.St) -> String:
  match s:
    case ui.St{i, c, g, p, l, o}:
      l

def ui.u(s: ui.St, +fs: List<&2, String>) -> ui.St:
  match s:
    case ui.St{i, c, g, p, l, o}:
      ui.St{i, Bool.or(c, ui.one(fs, 5n)), g, Bool.or(p, ui.one(fs, 4n)), l, o}

def ui.s(s: ui.St, +fs: List<&2, String>) -> ui.St:
  match s:
    case ui.St{i, c, g, p, l, o}:
      ui.St{i, c, Bool.or(g, ui.one(fs, 5n)), p, l, o}

# 0 an output, 1 a user line, 2 the shape, 3 any other
def ui.tag(+t: String) -> Nat:
  Bool.pick(Nat, String.eq(t, "a"), 0n, Bool.pick(Nat, String.eq(t, "u"), 1n, Bool.pick(Nat, String.eq(t, "s"), 2n, 3n)))

def ui.line.k(k: Nat, +s: ui.St, +fs: List<&2, String>, +tz: U32) -> ui.St:
  match k:
    case 0n:
      ui.a(String.eq(ui.f(fs, 4n), ui.st.last(s)), s, fs, tz)
    case 1n:
      ui.u(s, fs)
    case 2n:
      ui.s(s, fs)
    case _:
      s

def ui.line(+fs: List<&2, String>, +s: ui.St, +tz: U32) -> ui.St:
  +k = ui.tag(ui.f(fs, 0n))
  ui.line.k(k, Bool.pick(ui.St, Nat.is_eq(k, 3n), s, ui.enter(s, ui.f(fs, 2n))), fs, tz)

def ui.go(ls: List<&2, String>, +s: ui.St, +tz: U32) -> ui.St:
  match ls:
    case []:
      s
    case l <> t:
      ui.go(t, ui.line(String.split(l, Chr{9}), s, tz), tz)

# A file of fields and the zone its dates are read in
type ui.In is Data:
  ui.In{text: String, tz: U32}

# its requests' lines, in order
def ui.file(x: ui.In) -> List<&2, ui.Out>:
  match x:
    case ui.In{text, +tz}:
      List.reverse(&2, ui.Out, ui.st.out(ui.go(String.lines(text), ui.St{"", False{}, False{}, False{}, "", []}, tz)))

def ui.seq(xs: List<&2, ui.In>) -> List<&2, ui.Out>:
  match xs:
    case []:
      []
    case x <> t:
      List.append(&2, ui.Out, ui.file(x), ui.seq(t))

# the files side by side: a half a parallel call, d levels deep
def ui.par(d: Nat, +xs: List<&2, ui.In>, +n: Nat) -> List<&2, ui.Out>:
  match d:
    case 0n:
      ui.seq(xs)
    case 1n+k:
      +e = k
      +h = Nat.div(n, 2n)
      a b = ui.par(e, List.take(&2, ui.In, xs, h), h) ui.par(e, List.drop(&2, ui.In, xs, h), Nat.sub(n, h))
      List.append(&2, ui.Out, a, b)

# Files ------------------------------------------------------------------------

def ui.path(+dir: String, +day: U32) -> String:
  dir ++ "/" ++ K.ck.civil(day) ++ ".cc.jsonl.tmp"

# the lines written, each at the end of its day's file: how many
def ui.write(os: List<&2, ui.Out>, +dir: String, +n: Nat) -> IO(Nat):
  match os:
    case []:
      IO.pure(Nat, n)
    case ui.Out{day, line} <> rest:
      do IO<Nat>:
        r : Result<&1, &1, U32 & String, Nat> <- S.mu.append(ui.path(dir, day), line, 0)
        ui.write(rest, dir, Nat.add(n, 1n))

# the date of a file's first line that has one (its second field)
def ui.date(ls: List<&2, String>) -> String:
  match ls:
    case []:
      ""
    case l <> t:
      +d = ui.f(String.split(l, Chr{9}), 1n)
      Bool.pick(String, U.us.date.ok(d), d, ui.date(t))

def ui.at.on(ok: Bool, +d: String) -> Nat:
  match ok:
    case True{}:
      K.ck.parse(d)
    case False{}:
      0n

# when that date is (none: 0, the zone of 1970)
def ui.at(+d: String) -> Nat:
  ui.at.on(U.us.date.ok(d), d)

def ui.text.got(r: Result<&1, &1, U32 & String, String>) -> String:
  match r:
    case Done{t}:
      t
    case Fail{e}:
      ""

# the files read, each with the zone of its first date
def ui.read(fs: List<&2, String>, acc: List<&2, ui.In>) -> IO(List<&2, ui.In>):
  match fs:
    case []:
      IO.pure(List<&2, ui.In>, List.reverse(&2, ui.In, acc))
    case f <> rest:
      do IO<List<&2, ui.In>>:
        r : Result<&1, &1, U32 & String, String> <- S.mu.read_file(f)
        +text : String = ui.text.got(r)
        tz : U32 <- S.mu.tzoff(ui.at(ui.date(List.take(&2, String, String.lines(String.take(text, 4000n)), 8n))))
        ui.read(rest, ui.In{text, tz} <> acc)

# the files, sixteen at a time: how many lines were written
def ui.groups(fuel: Nat, fs: List<&2, String>, +dir: String, +n: Nat) -> IO(Nat):
  match fuel fs:
    case 0n rest:
      IO.pure(Nat, n)
    case 1n+k Nil{}:
      IO.pure(Nat, n)
    case 1n+k Con{+f, +rest}:
      +all = {f <> rest : List<&2, String>}
      do IO<Nat>:
        +xs : List<&2, ui.In> <- ui.read(List.take(&2, String, all, 16n), [])
        m : Nat <- ui.write(ui.par(4n, xs, List.length(&2, ui.In, xs)), dir, n)
        ui.groups(k, List.drop(&2, String, all, 16n), dir, m)

def ui.names.got(r: Result<&1, &1, U32 & String, List<&2, String>>) -> List<&2, String>:
  match r:
    case Done{ns}:
      ns
    case Fail{e}:
      []

def ui.names(+dir: String) -> IO(List<&2, String>):
  IO.bind(Result<&1, &1, U32 & String, List<&2, String>>, List<&2, String>, S.mu.ls(dir), r => IO.pure(List<&2, String>, ui.names.got(r)))

def ui.size.got(r: Result<&1, &1, U32 & String, Nat>) -> Nat:
  match r:
    case Done{n}:
      n
    case Fail{e}:
      0n

def ui.unlink(+path: String) -> IO(Unit):
  IO.bind(Result<&1, &1, U32 & String, Unit>, Unit, S.mu.unlink(path), r => IO.pure(Unit, Unit{}))

# the day files being written (DAY.cc.jsonl.tmp) that a stopped import left
def ui.clean(ns: List<&2, String>, +dir: String) -> IO(Unit):
  match ns:
    case []:
      IO.pure(Unit, Unit{})
    case +n <> rest:
      do IO<Unit>:
        Unit <- Bool.pick(IO(Unit), String.ends_with(n, ".cc.jsonl.tmp"), ui.unlink(dir ++ "/" ++ n), IO.pure(Unit, Unit{}))
        ui.clean(rest, dir)

# a day's file as written now takes the place of the one an earlier import
# left, unless that one is the larger: Claude Code deletes a transcript
# after 30 days, so an import done later has less of the oldest days, and
# none of the ones before; those stay as they were
def ui.place.on(new: Bool, +tmp: String, +path: String) -> IO(Nat):
  match new:
    case True{}:
      do IO<Nat>:
        r : Result<&1, &1, U32 & String, String> <- S.mu.read_file(tmp)
        w : Result<&1, &1, U32 & String, Unit> <- S.mu.save(path, ui.text.got(r), 0)
        Unit <- ui.unlink(tmp)
        return 1n
    case False{}:
      IO.bind(Unit, Nat, ui.unlink(tmp), u => IO.pure(Nat, 0n))

def ui.place(+dir: String, +n: String) -> IO(Nat):
  +tmp = dir ++ "/" ++ n
  +path = String.take(tmp, Nat.sub(String.length(tmp), 4n))
  do IO<Nat>:
    a : Result<&1, &1, U32 & String, Nat> <- S.mu.size(tmp)
    b : Result<&1, &1, U32 & String, Nat> <- S.mu.size(path)
    ui.place.on(Nat.is_ge(ui.size.got(a), ui.size.got(b)), tmp, path)

# What an import left: the days written, the days left as they were
type ui.Done is Data:
  ui.Done{put: Nat, left: Nat}

def ui.places(ns: List<&2, String>, +dir: String, +put: Nat, +left: Nat) -> IO(ui.Done):
  match ns:
    case []:
      IO.pure(ui.Done, ui.Done{put, left})
    case +n <> rest:
      do IO<ui.Done>:
        +k : Nat <- Bool.pick(IO(Nat), String.ends_with(n, ".cc.jsonl.tmp"), ui.place(dir, n), IO.pure(Nat, 2n))
        ui.places(rest, dir, Nat.add(put, Bool.pick(Nat, Nat.is_eq(k, 1n), 1n, 0n)), Nat.add(left, Bool.pick(Nat, Nat.is_eq(k, 0n), 1n, 0n)))

def ui.said(+n: Nat, +dir: String, d: ui.Done) -> String:
  match d:
    case ui.Done{put, +left}:
      "usage-import: " ++ Nat.show(n) ++ " requests read; " ++ Nat.show(put) ++ " days written in " ++ dir ++ " (DAY.cc.jsonl)"
        ++ Bool.pick(String, Nat.is_eq(left, 0n), "", "; " ++ Nat.show(left) ++ " days left as an earlier import had them, with more requests (Claude Code has deleted some of their transcripts since)")

def ui.data(xs: List<String>) -> List<&2, String>:
  match xs:
    case []:
      []
    case x <> t:
      x <> ui.data(t)

def ui.run(args: List<String>) -> IO(Unit):
  match args:
    case Con{prog, Con{+dir, files}}:
      do IO<Unit>:
        m : Result<&1, &1, U32 & String, Unit> <- S.mu.mkdirs(dir)
        old : List<&2, String> <- ui.names(dir)
        Unit <- ui.clean(old, dir)
        +n : Nat <- ui.groups(U32.to_nat(4294967295), ui.data(files), dir, 0n)
        new : List<&2, String> <- ui.names(dir)
        d : ui.Done <- ui.places(new, dir, 0n, 0n)
        IO.print(ui.said(n, dir, d))
    case _:
      IO.print("usage: usageimport DIR FILE...")

def main() -> IO(Unit):
  IO.bind(List<String>, Unit, IO.args(), ui.run)
