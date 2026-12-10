
import Base
import ../Keys.bend as K
import ../Screen.bend as Sc
import ../Ask.bend as A

# Copy mode (Screen.bend, Copy mode): the point's moves (C-f C-b at a row's
# ends, C-n C-p keeping the column, C-a C-e, M-f M-b over words and rows,
# C-v M-v by pages, M-< M->), the mark and the region (its text as a copy
# takes it, empty with no mark or the mark at the point), the view following
# the point, the edges' scroll while the button is held, the wheel, and
# the keys it takes. Prints a FAIL line a case that fails, then PASS: n / m.

type T is Data:
  T{name: String, got: String, want: String}

def rows() -> List<&2, String>:
  ["  Line one here", "  Line two", "", "  three", "  four", "  five", "  six", "  seven"]

def c0() -> Sc.sc.Cp:
  Sc.sc.Cp{True{}, rows(), 8, 0, 0, 0, 0, False{}, 0, 0, False{}, 0, []}

def at(+y: U32, +x: U32) -> Sc.sc.Cp:
  Sc.sc.cp.to(c0(), y, x, x)

def pt(+c: Sc.sc.Cp) -> String:
  U32.show(Sc.sc.cp.py(c)) ++ "," ++ U32.show(Sc.sc.cp.px(c))

def mv(k: Nat, +c: Sc.sc.Cp) -> Sc.sc.Cp:
  Sc.sc.cp.move(k, c, 4)

# a chat of two blocks: an answer of mugen's that asks (its question wrapped
# onto a second row), and a message of the user's that ends in "?"
def qrows() -> List<&2, String>:
  ["", "\u{25cf} Which name do", "  \u{1B}[22myou want?", "  1. encaje", "  2. plomada", "", "  \u{1B}[22mgoes on", "\u{276f} why not?"]

def qids() -> List<&2, U32>:
  [5, 5, 5, 5, 5, 5, 6, 6]

def qblks() -> List<&2, Sc.sc.Blk>:
  [Sc.sc.Blk{6, "", "user", "goes on\nwhy not?", "", True{}, False{}, 0n, 0, [], 0, 0n, False{}, ""},
   Sc.sc.Blk{5, "", "mugen", "Which name do you want?\n1. encaje\n2. plomada\n", "", True{}, False{}, 0n, 0, [], 0, 0n, False{}, ""}]

def hit.of(m: Maybe<&2, A.ak.Hit>) -> String:
  match m:
    case None{}:
      "none"
    case Some{+h}:
      A.ak.hit.quote(h) ++ " " ++ Nat.show(A.ak.hit.k(h))

def hit(+r: Nat) -> String:
  hit.of(Sc.sc.ak.hit(Sc.sc.ak.line(qrows(), qids(), r), qblks()))

def cases() -> List<&2, T>:
  +m = Sc.sc.cp.with.mark(at(1, 6), True{}, 0, 2)
  +held = Sc.sc.cp.with.held(Sc.sc.cp.with.top(at(4, 2), 4), True{}, 1)
  +low = Sc.sc.cp.with.held(at(0, 2), True{}, 9)
  [T{"C-f", pt(mv(1n, at(0, 0))), "0,1"},
   T{"C-f at a row's end: the next row", pt(mv(1n, at(0, 15))), "1,0"},
   T{"C-f at the last row's end: there", pt(mv(1n, at(7, 7))), "7,7"},
   T{"C-b at a row's start: the row before's end", pt(mv(2n, at(1, 0))), "0,15"},
   T{"C-b at the start: there", pt(mv(2n, at(0, 0))), "0,0"},
   T{"C-n keeps the column, short rows take less", pt(mv(3n, at(0, 12))), "1,10"},
   T{"C-n C-n: the column comes back", pt(mv(3n, mv(3n, mv(3n, at(0, 12))))), "3,7"},
   T{"C-p at the top: there", pt(mv(4n, at(0, 3))), "0,3"},
   T{"C-a", pt(mv(5n, at(1, 6))), "1,0"},
   T{"C-e", pt(mv(6n, at(1, 0))), "1,10"},
   T{"M-f: the end of the next word", pt(mv(7n, at(0, 0))), "0,6"},
   T{"M-f M-f", pt(mv(7n, mv(7n, at(0, 0)))), "0,10"},
   T{"M-f at a row's end: on the next row", pt(mv(7n, at(0, 15))), "1,6"},
   T{"M-b: the start of the word before", pt(mv(8n, at(0, 15))), "0,11"},
   T{"M-b M-b M-b", pt(mv(8n, mv(8n, mv(8n, at(0, 15))))), "0,2"},
   T{"M-b at a row's start: the row before", pt(mv(8n, at(1, 0))), "0,11"},
   T{"C-v: a page down (4 shown: 2)", pt(mv(9n, at(0, 0))), "2,0"},
   T{"C-v moves the view too", U32.show(Sc.sc.cp.top(mv(9n, at(0, 0)))), "2"},
   T{"M-v: a page up", pt(mv(10n, at(5, 1))), "3,1"},
   T{"M-<", pt(mv(11n, at(5, 1))), "0,0"},
   T{"M->", pt(mv(12n, at(1, 1))), "7,7"},
   T{"the region's text", Sc.sc.cp.text(m), "Line one here\n  Line"},
   T{"the region's text, the mark after the point", Sc.sc.cp.text(Sc.sc.cp.with.mark(at(0, 2), True{}, 1, 6)), "Line one here\n  Line"},
   T{"no mark: no region", Bool.pick(String, Sc.sc.cp.empty(at(1, 6)), "empty", "some"), "empty"},
   T{"the mark at the point: no region", Bool.pick(String, Sc.sc.cp.empty(Sc.sc.cp.mark(at(1, 6))), "empty", "some"), "empty"},
   T{"C-SPC twice: the mark off", Bool.pick(String, Sc.sc.cp.mk(Sc.sc.cp.mark(Sc.sc.cp.mark(at(1, 6)))), "on", "off"), "off"},
   T{"the view follows the point down", U32.show(Sc.sc.cp.top(Sc.sc.cp.view(at(6, 0), 4))), "3"},
   T{"the view follows the point up", U32.show(Sc.sc.cp.top(Sc.sc.cp.view(Sc.sc.cp.with.top(at(1, 0), 4), 4))), "1"},
   T{"held on the top row: 3 rows up, the point at the first's start", pt(Sc.sc.cp.edge.of(held, 4)) ++ " top " ++ U32.show(Sc.sc.cp.top(Sc.sc.cp.edge.of(held, 4))), "1,0 top 1"},
   T{"held under the last row: down, the point at the last shown's end", pt(Sc.sc.cp.edge.of(low, 4)) ++ " top " ++ U32.show(Sc.sc.cp.top(Sc.sc.cp.edge.of(low, 4))), "6,5 top 3"},
   T{"held at the top already: nothing", pt(Sc.sc.cp.edge.of(Sc.sc.cp.with.held(at(2, 1), True{}, 1), 4)), "2,1"},
   T{"the wheel down: the point kept shown", pt(Sc.sc.cp.wheel.of(at(0, 0), False{}, 4)), "3,0"},
   T{"the keys: C-f, M-w, q, C-SPC, a drag", Nat.show(Sc.sc.cp.key.k(K.ky.Ctrl{102})) ++ " " ++ Nat.show(Sc.sc.cp.key.k(K.ky.Meta{119})) ++ " " ++ Nat.show(Sc.sc.cp.key.k(K.ky.Char{113})) ++ " " ++ Nat.show(Sc.sc.cp.key.k(K.ky.Ctrl{64})) ++ " " ++ Nat.show(Sc.sc.cp.key.k(K.ky.Mouse{32, 3, 4, False{}})), "1 14 16 13 20"},
   T{"into it: C-SPC on an empty input, C-x o", Nat.show(Sc.sc.key.k(K.ky.Ctrl{64}, False{}, True{}, False{}, False{}, False{})) ++ " " ++ Nat.show(Sc.sc.key.cx.k(K.ky.Char{111})), "39 39"},
   T{"C-SPC on a text: the input's mark", Nat.show(Sc.sc.key.k(K.ky.Ctrl{64}, False{}, False{}, False{}, False{}, False{})), "0"},
   T{"the questions' keys: Enter, >, 3, M-p, M-n, M-Up, M-Down, y", Nat.show(Sc.sc.cp.key.k(K.ky.Enter{})) ++ " " ++ Nat.show(Sc.sc.cp.key.k(K.ky.Char{62})) ++ " " ++ Nat.show(Sc.sc.cp.key.k(K.ky.Char{51})) ++ " " ++ Nat.show(Sc.sc.cp.key.k(K.ky.Meta{112})) ++ " " ++ Nat.show(Sc.sc.cp.key.k(K.ky.Meta{110})) ++ " " ++ Nat.show(Sc.sc.cp.key.k(K.ky.Nav{1, 2})) ++ " " ++ Nat.show(Sc.sc.cp.key.k(K.ky.Nav{2, 2})) ++ " " ++ Nat.show(Sc.sc.cp.key.k(K.ky.Char{121})), "23 24 25 26 27 26 27 14"},
   T{"Up alone still moves the point", Nat.show(Sc.sc.cp.key.k(K.ky.Nav{1, 1})), "4"},
   T{"M-q: copy mode on the nearest question", Nat.show(Sc.sc.key.k(K.ky.Meta{113}, False{}, False{}, False{}, False{}, False{})), "40"},
   T{"a question's line, its wrapped rows joined", Sc.sc.ak.line.text(Sc.sc.ak.line(qrows(), qids(), 2n)), " \u{25cf} Which name do you want?"},
   T{"from its first row too", Sc.sc.ak.line.text(Sc.sc.ak.line(qrows(), qids(), 1n)), " \u{25cf} Which name do you want?"},
   T{"a row of its own", Sc.sc.ak.line.text(Sc.sc.ak.line(qrows(), qids(), 3n)), "   1. encaje"},
   T{"another block's row wraps onto nothing of this one", Sc.sc.ak.line.text(Sc.sc.ak.line(qrows(), qids(), 6n)), " goes on"},
   T{"clicked on the question: its quote", hit(2n), "> Which name do you want? 0"},
   T{"on an answer it offers: that one", hit(4n), "> Which name do you want? 2"},
   T{"on the user's message: none", hit(6n), "none"},
   T{"M-p from the end: the question's first row", U32.show(Sc.sc.ak.near(qrows(), qids(), qblks(), True{}, 6)), "1"},
   T{"M-p from past the last row (M-q)", U32.show(Sc.sc.ak.near(qrows(), qids(), qblks(), True{}, 8)), "1"},
   T{"M-p from inside it: its first row", U32.show(Sc.sc.ak.near(qrows(), qids(), qblks(), True{}, 2)), "1"},
   T{"M-p from it: none above", U32.show(Sc.sc.ak.near(qrows(), qids(), qblks(), True{}, 1)), "4294967295"},
   T{"M-n from the top: the question", U32.show(Sc.sc.ak.near(qrows(), qids(), qblks(), False{}, 0)), "1"},
   T{"M-n from inside it: none below", U32.show(Sc.sc.ak.near(qrows(), qids(), qblks(), False{}, 2)), "4294967295"}]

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
  run(cases(), 0n, 0n)
