
import Base

# Move: a log's lines after its replies' kind is renamed (`mugen move OLD`,
# MoveRun.bend): a data dir written before 0.36.0 keeps mugen's replies
# under another kind than "mugen", and this is what each of its lines must
# read as. Pure, on Base alone; a line is a record as Store.bend writes it
# (JSON.stringify's key order), never read as JSON here, so nothing of it
# but the kind and the size is written anew:
#
#   main/ and docs/agent/   {"kind":"OLD","text":...,"i":N,"size":S,"date":"..."}
#                           the kind made NEW, S (the bytes of "kind: text")
#                           by the kinds' difference
#   tree/                   {"l":0,"i":N,"text":"OLD: ...","size":S}
#                           a message's own line (level 0) that starts with
#                           its kind: made "NEW: ...", S (the text's bytes)
#                           likewise
#
# Every other line is left as it is: a summary's words are the model's (it
# may quote the user on the old name), and no rule tells its tags from them.
# A kind is ASCII letters (MoveRun checks), so its bytes are its length.
#
# Every def is prefixed `mv.` (a program's defs share one namespace).

# Texts ---------------------------------------------------------------------

def mv.digit(+s: String) -> Bool:
  match s:
    case SNil{}:
      False{}
    case SCon{Chr{+c}, t}:
      Bool.and(U32.is_ge(c, 48), U32.is_le(c, 57))

# the digits a text starts with, and the rest
type mv.Num is Data:
  mv.Num{digits: String, rest: String}

def mv.num.go(s: String, digit: Bool, acc: String) -> mv.Num:
  match s digit:
    case SNil{} _:
      mv.Num{String.reverse(acc), SNil{}}
    case SCon{h, +t} True{}:
      mv.num.go(t, mv.digit(t), SCon{h, acc})
    case SCon{h, t} False{}:
      mv.Num{String.reverse(acc), SCon{h, t}}

def mv.num(+s: String) -> mv.Num:
  mv.num.go(s, mv.digit(s), "")

# a text cut at its first p: whether p is there, what comes before it
# (backwards: the last character first), and the text from p on
type mv.Cut is Data:
  mv.Cut{found: Bool, before: String, from: String}

def mv.cut.go(s: String, here: Bool, +p: String, acc: String) -> mv.Cut:
  match s here:
    case SNil{} _:
      mv.Cut{False{}, acc, SNil{}}
    case SCon{h, t} True{}:
      mv.Cut{True{}, acc, SCon{h, t}}
    case SCon{h, +t} False{}:
      mv.cut.go(t, String.starts_with(t, p), p, SCon{h, acc})

def mv.cut(+s: String, +p: String) -> mv.Cut:
  mv.cut.go(s, String.starts_with(s, p), p, "")

# The size ------------------------------------------------------------------

# a size's digits after `up` bytes more and `down` less
def mv.sized(digits: String, up: Nat, down: Nat) -> String:
  Nat.show(Nat.sub(Nat.add(Maybe.default(&2, Nat, Nat.read(digits), 0n), up), down))

def mv.bump.ok(none: Bool, digits: String, rest: String, head: String, up: Nat, down: Nat) -> Maybe<&2, String>:
  match none:
    case True{}:
      None{}
    case False{}:
      Some{String.append(head, String.append(mv.sized(digits, up, down), rest))}

def mv.bump.num(n: mv.Num, head: String, up: Nat, down: Nat) -> Maybe<&2, String>:
  match n:
    case mv.Num{+d, rest}:
      mv.bump.ok(String.is_empty(d), d, rest, head, up, down)

# (the line was cut backwards: `before` is what follows the key, in order,
# and `from` the line up to the key, backwards)
def mv.bump.fin(c: mv.Cut, up: Nat, down: Nat) -> Maybe<&2, String>:
  match c:
    case mv.Cut{False{}, b, f}:
      None{}
    case mv.Cut{True{}, b, f}:
      mv.bump.num(mv.num(b), String.reverse(f), up, down)

# a line with its last "size" `up` more and `down` less (a record's size
# comes after its texts, so the last one is its own); None: it has none
def mv.bump(line: String, up: Nat, down: Nat) -> Maybe<&2, String>:
  mv.bump.fin(mv.cut(String.reverse(line), ":\"ezis\","), up, down)

# Lines ---------------------------------------------------------------------

# a line after the move, and what was done: 0 left as it is, 1 moved, 2 a
# line of the old kind that has no size to change (left as it is: the move
# must not go on)
type mv.Line is Data:
  mv.Line{text: String, verdict: U32}

def mv.line.text(l: mv.Line) -> String:
  match l:
    case mv.Line{t, v}:
      t

def mv.line.verdict(l: mv.Line) -> U32:
  match l:
    case mv.Line{t, v}:
      v

def mv.line.of(old: String, m: Maybe<&2, String>) -> mv.Line:
  match m:
    case Some{x}:
      mv.Line{x, 1}
    case None{}:
      mv.Line{old, 2}

def mv.root.on(yes: Bool, +line: String, n: Nat, +from: String, +to: String) -> mv.Line:
  match yes:
    case False{}:
      mv.Line{line, 0}
    case True{}:
      mv.line.of(line, mv.bump("{\"kind\":\"" ++ to ++ "\"," ++ String.drop(line, n), String.length(to), String.length(from)))

# a message's line (main/, an agent's log): kind `from` made `to`
def mv.root(+line: String, +from: String, +to: String) -> mv.Line:
  +pre = "{\"kind\":\"" ++ from ++ "\","
  mv.root.on(String.starts_with(line, pre), line, String.length(pre), from, to)

def mv.node.fin(yes: Bool, digits: String, tail: String, +line: String, +from: String, +to: String) -> mv.Line:
  match yes:
    case False{}:
      mv.Line{line, 0}
    case True{}:
      mv.line.of(line, mv.bump("{\"l\":0,\"i\":" ++ digits ++ ",\"text\":\"" ++ to ++ ": " ++ tail, String.length(to), String.length(from)))

def mv.node.at(n: mv.Num, +line: String, +from: String, +to: String) -> mv.Line:
  match n:
    case mv.Num{d, +rest}:
      +mid = ",\"text\":\"" ++ from ++ ": "
      mv.node.fin(String.starts_with(rest, mid), d, String.drop(rest, String.length(mid)), line, from, to)

def mv.node.on(yes: Bool, +line: String, +from: String, +to: String) -> mv.Line:
  match yes:
    case False{}:
      mv.Line{line, 0}
    case True{}:
      mv.node.at(mv.num(String.drop(line, 11n)), line, from, to)

# a node's line (tree/): a message's own line, "from: ...", made "to: ..."
def mv.node(+line: String, +from: String, +to: String) -> mv.Line:
  mv.node.on(String.starts_with(line, "{\"l\":0,\"i\":"), line, from, to)
