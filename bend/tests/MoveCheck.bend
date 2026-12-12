
import Base
import ../Sys.bend as S
import ../Text.bend as T
import ../Json.bend as J
import ../Store.bend as St
import ../Move.bend as Mv
import ../MoveRun.bend as Mr

# `mugen move OLD` (Move.bend, MoveRun.bend), on lines and on a data dir
# written here, its replies under the kind "robo" (and, for a shorter
# size, "assistant"):
#
#   the lines   a message's and a node's as Move makes them: the kind, the
#               size by the kinds' bytes (digits gained and lost), a text
#               that names a kind and a size of its own left alone; another
#               kind, one that only starts like the old one, a summary
#               (level 1 and up) and a line with no size left as they are
#   the dir     two days of main/ and tree/ and two agents' logs, with wide
#               characters, a slot written twice (the later line wins), a
#               line a crash cut short in the middle of a file and one at
#               its end, moved; every file is the one Store's own writer
#               makes for the kind "mugen"; the indexes are slot for slot
#               the ones Store's indexing makes of those files from
#               nothing; idx.json says where each log ends; the backup
#               holds what the dir held, byte for byte; move.new is gone
#   again       a dir with nothing of the old kind: the same files after
#
# The refusals end the program (IO.die), so the scenario move runs them.
# Prints a FAIL line a case that fails, then PASS: n / m. Its argument: a
# dir to write in (made).
#
# Every def is prefixed `mc.` (a program's defs share one namespace).

type mc.T is Data:
  mc.T{name: String, got: String, want: String}

# Lines ------------------------------------------------------------------------

def mc.line(l: Mv.mv.Line) -> String:
  match l:
    case Mv.mv.Line{t, v}:
      U32.show(v) ++ " " ++ t

def mc.root(+name: String, +line: String, +from: String, +want: String) -> mc.T:
  mc.T{"a message: " ++ name, mc.line(Mv.mv.root(line, from, "mugen")), want}

def mc.node(+name: String, +line: String, +from: String, +want: String) -> mc.T:
  mc.T{"a node: " ++ name, mc.line(Mv.mv.node(line, from, "mugen")), want}

def mc.lines() -> List<&2, mc.T>:
  [mc.root("the kind and the size", "{\"kind\":\"robo\",\"text\":\"hi\",\"i\":3,\"size\":8,\"date\":\"2026-01-02T03:04:05.000Z\"}", "robo",
     "1 {\"kind\":\"mugen\",\"text\":\"hi\",\"i\":3,\"size\":9,\"date\":\"2026-01-02T03:04:05.000Z\"}"),
   mc.root("a size that gains a digit", "{\"kind\":\"robo\",\"text\":\"x\",\"more\":true,\"i\":40,\"size\":99999,\"date\":\"d\"}", "robo",
     "1 {\"kind\":\"mugen\",\"text\":\"x\",\"more\":true,\"i\":40,\"size\":100000,\"date\":\"d\"}"),
   mc.root("a longer kind: a size that loses a digit", "{\"kind\":\"assistant\",\"text\":\"\",\"i\":0,\"size\":11,\"date\":\"d\"}", "assistant",
     "1 {\"kind\":\"mugen\",\"text\":\"\",\"i\":0,\"size\":7,\"date\":\"d\"}"),
   mc.root("a text that names a kind and a size", "{\"kind\":\"robo\",\"text\":\"{\\\"kind\\\":\\\"robo\\\",\\\"size\\\":5,\\\"date\\\":1} ,size: 7\",\"i\":1,\"size\":50,\"date\":\"d\"}", "robo",
     "1 {\"kind\":\"mugen\",\"text\":\"{\\\"kind\\\":\\\"robo\\\",\\\"size\\\":5,\\\"date\\\":1} ,size: 7\",\"i\":1,\"size\":51,\"date\":\"d\"}"),
   mc.root("another kind", "{\"kind\":\"user\",\"text\":\"robo: hi\",\"i\":3,\"size\":14,\"date\":\"d\"}", "robo",
     "0 {\"kind\":\"user\",\"text\":\"robo: hi\",\"i\":3,\"size\":14,\"date\":\"d\"}"),
   mc.root("a kind that only starts like it", "{\"kind\":\"robot\",\"text\":\"hi\",\"i\":3,\"size\":9,\"date\":\"d\"}", "robo",
     "0 {\"kind\":\"robot\",\"text\":\"hi\",\"i\":3,\"size\":9,\"date\":\"d\"}"),
   mc.root("the old kind with no size", "{\"kind\":\"robo\",\"text\":\"hi\",\"i\":3}", "robo",
     "2 {\"kind\":\"robo\",\"text\":\"hi\",\"i\":3}"),
   mc.root("a size with no digits", "{\"kind\":\"robo\",\"text\":\"hi\",\"i\":3,\"size\":null}", "robo",
     "2 {\"kind\":\"robo\",\"text\":\"hi\",\"i\":3,\"size\":null}"),
   mc.root("an empty line", "", "robo", "0 "),
   mc.node("a message's own line", "{\"l\":0,\"i\":12,\"text\":\"robo: hi\",\"size\":8}", "robo",
     "1 {\"l\":0,\"i\":12,\"text\":\"mugen: hi\",\"size\":9}"),
   mc.node("a longer kind", "{\"l\":0,\"i\":0,\"text\":\"assistant: ok\",\"size\":13}", "assistant",
     "1 {\"l\":0,\"i\":0,\"text\":\"mugen: ok\",\"size\":9}"),
   mc.node("a text that names a size", "{\"l\":0,\"i\":7,\"text\":\"robo: \\\"size\\\":5} and ,\\\"size\\\":6\",\"size\":30}", "robo",
     "1 {\"l\":0,\"i\":7,\"text\":\"mugen: \\\"size\\\":5} and ,\\\"size\\\":6\",\"size\":31}"),
   mc.node("another kind's line", "{\"l\":0,\"i\":12,\"text\":\"user: robo: hi\",\"size\":14}", "robo",
     "0 {\"l\":0,\"i\":12,\"text\":\"user: robo: hi\",\"size\":14}"),
   mc.node("a kind that only starts like it", "{\"l\":0,\"i\":12,\"text\":\"robot: hi\",\"size\":9}", "robo",
     "0 {\"l\":0,\"i\":12,\"text\":\"robot: hi\",\"size\":9}"),
   mc.node("no space after the colon", "{\"l\":0,\"i\":12,\"text\":\"robo:hi\",\"size\":7}", "robo",
     "0 {\"l\":0,\"i\":12,\"text\":\"robo:hi\",\"size\":7}"),
   mc.node("a summary (level 1): the model's words", "{\"l\":1,\"i\":6,\"text\":\"robo: said hi; user: thanked\",\"size\":28}", "robo",
     "0 {\"l\":1,\"i\":6,\"text\":\"robo: said hi; user: thanked\",\"size\":28}"),
   mc.node("a summary (level 10)", "{\"l\":10,\"i\":0,\"text\":\"robo: all\",\"size\":9}", "robo",
     "0 {\"l\":10,\"i\":0,\"text\":\"robo: all\",\"size\":9}"),
   mc.node("the old kind's line with no size", "{\"l\":0,\"i\":12,\"text\":\"robo: hi\"}", "robo",
     "2 {\"l\":0,\"i\":12,\"text\":\"robo: hi\"}")]

# The dir ----------------------------------------------------------------------

# a message's line, as Store writes it
def mc.msg(+i: U32, +kind: String, +text: String) -> String:
  J.js.write(St.st.root.json(St.st.Root{i, kind, text, T.tx.bytes(kind ++ ": " ++ text), "2026-01-02T03:04:05.000Z", None{}, False{}}))

# a node's line, as Store writes it
def mc.nd(+l: U32, +i: U32, +text: String) -> String:
  J.js.write(St.st.node.json(l, i, text, T.tx.bytes(text)))

def mc.text(ls: List<&2, String>) -> String:
  match ls:
    case []:
      ""
    case l <> t:
      String.append(l, SCon{Chr{10}, mc.text(t)})

def mc.tricky() -> String:
  "say {\"kind\":\"robo\",\"size\":5,\"date\":\"x\"} \\ \"q\" ,\"size\":6 — ünï ✓"

# a line a crash cut short (it begins as a message of the old kind does)
def mc.cut() -> String:
  "{\"kind\":\"robo\",\"text\":\"cut sh"

def mc.day.a() -> U32:
  20455

def mc.day.b() -> U32:
  20456

# main/'s first day, the replies of kind k: a cut line ended since among them
def mc.main.a(+k: String) -> String:
  mc.text([mc.msg(0, "user", "hello"), mc.msg(1, k, "hi there — ünï ✓"), mc.cut(), mc.msg(2, "tool", "{\"a\":1}"), mc.msg(3, k, mc.tricky())])

# A historical writer sorted the keys. Neither a quoted size nor a quoted
# kind in the body is a field. The backup and new file must both match.
def mc.sorted(+k: String) -> String:
  +s = mc.tricky()
  "{\"date\":\"2026-01-03T03:04:05.000Z\",\"i\":8,\"kind\":\"" ++ k ++ "\",\"size\":" ++ U32.show(T.tx.bytes(k ++ ": " ++ s)) ++ ",\"text\":" ++ J.js.write(J.JStr{s}) ++ "}"

# its second day's whole lines (a cut line follows them in the file)
def mc.main.b(+k: String) -> String:
  mc.text([mc.msg(4, k, "later"), mc.msg(5, "user", "robo: not a kind"), mc.msg(6, "robot", "a kind that only starts like it"), mc.msg(7, k, ""), mc.sorted(k)])

def mc.tree.a(+k: String) -> String:
  mc.text([mc.nd(0, 0, "user: hello"), mc.nd(0, 1, k ++ ": hi there — ünï ✓"), mc.nd(0, 2, "tool: {\"a\":1}"), mc.nd(0, 3, k ++ ": said a thing, \"size\":5} it said"),
    mc.nd(1, 0, "user: hello; robo: hi there"), mc.nd(1, 1, "robo: said a thing; tool: a")])

# (node (0,1) again: the later line is the slot's)
def mc.tree.b(+k: String) -> String:
  mc.text([mc.nd(0, 4, k ++ ": later"), mc.nd(0, 5, "user: robo: not a kind"), mc.nd(0, 6, "robot: a kind that only starts like it"), mc.nd(0, 1, k ++ ": hi again"),
    mc.nd(2, 0, "robo: all of it"), mc.nd(0, 7, "robo:no space"), mc.nd(0, 8, k ++ ": ")])

def mc.ada(+k: String) -> String:
  mc.text([mc.msg(0, "user", "a task"), mc.msg(1, k, "working"), mc.msg(2, "tool", "ls"), mc.msg(3, k, "done — ✓")])

def mc.bob() -> String:
  mc.text([mc.msg(0, "user", "only a task")])

def mc.put(+path: String, text: String) -> IO(Unit):
  S.mu.must(Unit, "write " ++ path, S.mu.save(path, text, 0))

def mc.mkdir(+path: String) -> IO(Unit):
  S.mu.must(Unit, "mkdir " ++ path, S.mu.mkdirs(path))

# a data dir's logs, the replies of kind k
def mc.logs(+dir: String, +k: String) -> IO(Unit):
  do IO<Unit>:
    Unit <- mc.mkdir(dir ++ "/main")
    Unit <- mc.mkdir(dir ++ "/tree")
    Unit <- mc.mkdir(St.st.agents(dir))
    Unit <- mc.put(St.st.file(dir, "main", mc.day.a()), mc.main.a(k))
    Unit <- mc.put(St.st.file(dir, "main", mc.day.b()), String.append(mc.main.b(k), mc.cut()))
    Unit <- mc.put(St.st.file(dir, "tree", mc.day.a()), mc.tree.a(k))
    Unit <- mc.put(St.st.file(dir, "tree", mc.day.b()), mc.tree.b(k))
    Unit <- mc.put(St.st.agent.file(dir, "Ada"), mc.ada(k))
    mc.put(St.st.agent.file(dir, "Bob"), mc.bob())

# a file's text, or why it is not read
def mc.got(r: Result<&1, &1, U32 & String, String>) -> String:
  match r:
    case Done{t}:
      t
    case Fail{(c, e)}:
      "(not read: " ++ e ++ ")"

def mc.file(+name: String, +path: String, +want: String) -> IO(mc.T):
  do IO<mc.T>:
    r : Result<&1, &1, U32 & String, String> <- S.mu.read_file(path)
    return mc.T{name, mc.got(r), want}

def mc.words(ws: List<&2, U32>) -> String:
  match ws:
    case []:
      ""
    case w <> t:
      U32.show(w) ++ " " ++ mc.words(t)

def mc.slots.got(r: Result<&1, &1, U32 & String, List<&2, U32>>) -> String:
  match r:
    case Done{ws}:
      mc.words(ws)
    case Fail{(c, e)}:
      "(not read: " ++ e ++ ")"

def mc.slots(+dir: String, +stream: String) -> IO(String):
  IO.bind(Result<&1, &1, U32 & String, List<&2, U32>>, String, S.mu.slots(St.st.idx(dir, stream), 0n, 24), r => IO.pure(String, mc.slots.got(r)))

def mc.there(r: Result<&1, &1, U32 & String, Nat>) -> String:
  match r:
    case Done{n}:
      "there"
    case Fail{e}:
      "gone"

def mc.is(+name: String, +path: String, +want: String) -> IO(mc.T):
  IO.bind(Result<&1, &1, U32 & String, Nat>, mc.T, S.mu.size(path), r => IO.pure(mc.T, mc.T{name, mc.there(r), want}))

def mc.end(e: St.st.End) -> String:
  match e:
    case St.st.End{d, a}:
      "[" ++ U32.show(d) ++ "," ++ U32.show(a) ++ "]"

# the moved dir beside `ref`, the same logs written with the kind "mugen"
# and indexed by Store from nothing
def mc.moved(+dir: String, +ref: String) -> IO(List<&2, mc.T>):
  +old = dir ++ "/before-move"
  do IO<List<&2, mc.T>>:
    em : St.st.End <- St.st.index(ref, "main", St.st.End{0, 0})
    et0 : St.st.End <- St.st.index(ref, "tree", St.st.End{0, 0})
    +et : String = mc.end(et0)
    +wm : String <- mc.slots(ref, "main")
    +wt : String <- mc.slots(ref, "tree")
    +gm : String <- mc.slots(dir, "main")
    +gt : String <- mc.slots(dir, "tree")
    a : mc.T <- mc.file("main/, the first day", St.st.file(dir, "main", mc.day.a()), mc.main.a("mugen"))
    b : mc.T <- mc.file("main/, the second day (its cut line kept)", St.st.file(dir, "main", mc.day.b()), String.append(mc.main.b("mugen"), mc.cut()))
    c : mc.T <- mc.file("tree/, the first day", St.st.file(dir, "tree", mc.day.a()), mc.tree.a("mugen"))
    d : mc.T <- mc.file("tree/, the second day", St.st.file(dir, "tree", mc.day.b()), mc.tree.b("mugen"))
    e : mc.T <- mc.file("an agent's log", St.st.agent.file(dir, "Ada"), mc.ada("mugen"))
    f : mc.T <- mc.file("an agent's log with nothing of the kind", St.st.agent.file(dir, "Bob"), mc.bob())
    g : mc.T <- mc.file("idx.json: where each log ends (main/ before its cut line)", dir ++ "/idx.json",
      "{\"v\":1,\"main\":[" ++ U32.show(mc.day.b()) ++ "," ++ U32.show(T.tx.bytes(mc.main.b("mugen"))) ++ "],\"tree\":" ++ et ++ "}")
    h : mc.T <- mc.file("the backup: main/, the first day", St.st.file(old, "main", mc.day.a()), mc.main.a("robo"))
    i : mc.T <- mc.file("the backup: main/, the second day", St.st.file(old, "main", mc.day.b()), String.append(mc.main.b("robo"), mc.cut()))
    j : mc.T <- mc.file("the backup: tree/, the first day", St.st.file(old, "tree", mc.day.a()), mc.tree.a("robo"))
    k : mc.T <- mc.file("the backup: tree/, the second day", St.st.file(old, "tree", mc.day.b()), mc.tree.b("robo"))
    l : mc.T <- mc.file("the backup: an agent's log", old ++ "/agent/Ada.jsonl", mc.ada("robo"))
    m : mc.T <- mc.file("the backup: main.idx", old ++ "/main.idx", "the index before")
    n : mc.T <- mc.file("the backup: tree.idx", old ++ "/tree.idx", "the tree's index before")
    o : mc.T <- mc.file("the backup: idx.json", old ++ "/idx.json", "{\"v\":1}")
    p : mc.T <- mc.is("move.new", dir ++ "/move.new", "gone")
    q : mc.T <- mc.file("view.json left as it was", dir ++ "/view.json", "{\"parts\":[]}")
    return [mc.T{"main.idx: Store's own, slot for slot", gm, wm}, mc.T{"main.idx holds slots", Bool.pick(String, String.contains(gm, " " ++ U32.show(mc.day.b()) ++ " "), "yes", "no"), "yes"},
      mc.T{"tree.idx: Store's own, slot for slot", gt, wt}, mc.T{"the tree's end: its last day, all of it", et, "[" ++ U32.show(mc.day.b()) ++ "," ++ U32.show(T.tx.bytes(mc.tree.b("mugen"))) ++ "]"},
      mc.T{"main's index from nothing ends past the cut line (Store ends it)", mc.end(em), "[" ++ U32.show(mc.day.b()) ++ "," ++ U32.show(((T.tx.bytes(mc.main.b("mugen")) + T.tx.bytes(mc.cut()) : U32) + 1 : U32)) ++ "]"},
      a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q]

# a dir with nothing of the old kind, moved: the same files
def mc.again(+dir: String) -> IO(List<&2, mc.T>):
  do IO<List<&2, mc.T>>:
    a : mc.T <- mc.file("nothing of the kind: main/", St.st.file(dir, "main", mc.day.a()), mc.main.a("mugen"))
    b : mc.T <- mc.file("nothing of the kind: tree/", St.st.file(dir, "tree", mc.day.b()), mc.tree.b("mugen"))
    c : mc.T <- mc.file("nothing of the kind: an agent's log", St.st.agent.file(dir, "Ada"), mc.ada("mugen"))
    d : mc.T <- mc.file("nothing of the kind: the backup all the same", St.st.file(dir ++ "/before-move", "main", mc.day.a()), mc.main.a("mugen"))
    return [a, b, c, d]

def mc.run(ts: List<&2, mc.T>, +pass: Nat, +n: Nat) -> IO(Unit):
  match ts:
    case []:
      IO.print("PASS: " ++ Nat.show(pass) ++ " / " ++ Nat.show(n))
    case mc.T{+name, +got, +want} <> rest:
      +ok = String.eq(got, want)
      do IO<Unit>:
        Unit <- Bool.pick(IO(Unit), ok, IO.pure(Unit, Unit{}), IO.print("FAIL " ++ name ++ "\n  got:  " ++ got ++ "\n  want: " ++ want))
        mc.run(rest, Nat.add(pass, Bool.pick(Nat, ok, 1n, 0n)), Nat.add(n, 1n))

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +w : String = Maybe.default(&1, String, List.get(&1, String, args, 1n), "/tmp/movecheck")
    Unit <- mc.logs(w ++ "/d", "robo")
    Unit <- mc.put(w ++ "/d/main.idx", "the index before")
    Unit <- mc.put(w ++ "/d/tree.idx", "the tree's index before")
    Unit <- mc.put(w ++ "/d/idx.json", "{\"v\":1}")
    Unit <- mc.put(w ++ "/d/view.json", "{\"parts\":[]}")
    Unit <- mc.logs(w ++ "/ref", "mugen")
    Unit <- mc.logs(w ++ "/same", "mugen")
    Unit <- Mr.mr.run(w ++ "/d", "robo", "mugen")
    Unit <- Mr.mr.run(w ++ "/same", "robo", "mugen")
    ts : List<&2, mc.T> <- mc.moved(w ++ "/d", w ++ "/ref")
    us : List<&2, mc.T> <- mc.again(w ++ "/same")
    mc.run(List.concat(&2, mc.T, [mc.lines(), ts, us]), 0n, 0n)
