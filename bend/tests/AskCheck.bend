
import Base
import ../Ask.bend as A

# Questions (Ask.bend): which lines of an answer are mugen's questions and
# which the answers they offer, found from the line as the screen shows it
# (its prefix, its bullet, its marks, an agent's name); what they quote; and
# what an answer does to the input (put in under its quote past a blank
# line, replaced, taken back, the quote alone keeping what is written, one
# right under its quote as before 12-15 still read). Prints a FAIL line a
# case that fails, then PASS: n / m.

type T is Data:
  T{name: String, got: String, want: String}

def reply() -> String:
  "I did X.\n\nWhich name do you want?\n1. encaje: the Spanish studio word (recommended)\n2. plomada\n3. trazo\n\nShould I push 3df4ba9?\n\n```bash\necho is this a question?\n```\n\n- an item that asks?\n\nDo you want A\nor B?\n\nShould I run `ns` **now**?\n\n| a | b? |\n\nWhy? Because.\n"

def hit.show(m: Maybe<&2, A.ak.Hit>) -> String:
  match m:
    case None{}:
      "none"
    case Some{+h}:
      A.ak.hit.quote(h) ++ " | " ++ Nat.show(A.ak.hit.k(h)) ++ " | " ++ String.join(A.ak.hit.opts(h), ", ")

def find(+line: String) -> String:
  hit.show(A.ak.find(reply(), "", line))

def ed.show(+e: A.ak.Ed) -> String:
  A.ak.ed.text(e) ++ "|" ++ Nat.show(A.ak.ed.at(e))

def q() -> String:
  "> Which name do you want?"

def long() -> String:
  String.repeat("a", 250n) ++ "?"

def cases() -> List<&2, T>:
  [T{"the questions, in order", String.join(A.ak.quotes.of(A.ak.ts(reply())), " ; "),
     "> Which name do you want? ; > Should I push 3df4ba9? ; > an item that asks? ; > Do you want A or B? ; > Do you want A or B? ; > Should I run ns now?"},
   T{"a question's line, as the screen shows it", find("  Which name do you want?"),
     "> Which name do you want? | 0 | encaje: the Spanish studio word (recommended), plomada, trazo"},
   T{"an answer it offers: its item", find("  1. encaje: the Spanish studio word (recommended)"),
     "> Which name do you want? | 1 | encaje: the Spanish studio word (recommended), plomada, trazo"},
   T{"the third one", find("  3. trazo"), "> Which name do you want? | 3 | encaje: the Spanish studio word (recommended), plomada, trazo"},
   T{"no question: prose", find("\u{25cf} I did X."), "none"},
   T{"no question: code", find("  \u{2502} echo is this a question?"), "none"},
   T{"no question: a table", find("  | a | b? |"), "none"},
   T{"no question: a ? inside", find("  Why? Because."), "none"},
   T{"should I: yes and no", find("  Should I push 3df4ba9?"), "> Should I push 3df4ba9? | 0 | Yes, No"},
   T{"an item that asks, its bullet drawn", find("  \u{2022} an item that asks?"), "> an item that asks? | 0 | "},
   T{"a paragraph's first line", find("  Do you want A"), "> Do you want A or B? | 0 | Yes, No"},
   T{"its last line", find("  or B?"), "> Do you want A or B? | 0 | Yes, No"},
   T{"code and bold as drawn", find("  Should I run ns now?"), "> Should I run ns now? | 0 | Yes, No"},
   T{"an agent's answer: its name first", hit.show(A.ak.find(reply(), "Leo", "\u{25cf} [Leo] Which name do you want?")),
     "> Which name do you want? | 0 | encaje: the Spanish studio word (recommended), plomada, trazo"},
   T{"an agent's name is no line of mugen's", find("\u{25cf} [Leo] Which name do you want?"), "none"},
   T{"wrapped, rows joined", find("  Which name do you   want?"), "> Which name do you want? | 0 | encaje: the Spanish studio word (recommended), plomada, trazo"},
   T{"a long question cut to 200", Nat.show(String.length(A.ak.quote(long()))), "202"},
   T{"the quote alone, an empty box: closed, the cursor past its blank line", ed.show(A.ak.answer(q(), "", "")), "> Which name do you want?\n\n|27"},
   T{"an answer under it past a blank line, after the text there", ed.show(A.ak.answer(q(), "encaje", "hello\n\n")), "hello\n\n> Which name do you want?\n\nencaje|40"},
   T{"another answer replaces it", ed.show(A.ak.answer(q(), "trazo", "hello\n\n> Which name do you want?\n\nencaje")), "hello\n\n> Which name do you want?\n\ntrazo|39"},
   T{"another answer replaces one right under its quote (before 12-15)", ed.show(A.ak.answer(q(), "trazo", "hello\n\n> Which name do you want?\nencaje")), "hello\n\n> Which name do you want?\n\ntrazo|39"},
   T{"the same answer again: taken back", ed.show(A.ak.answer(q(), "encaje", "hello\n\n> Which name do you want?\n\nencaje")), "hello|5"},
   T{"the same answer again right under its quote: taken back", ed.show(A.ak.answer(q(), "encaje", "hello\n\n> Which name do you want?\nencaje")), "hello|5"},
   T{"taken back between two", ed.show(A.ak.answer(q(), "encaje", "> Should I?\n\nYes\n\n> Which name do you want?\n\nencaje\n\n> Why?\n\nso")),
     "> Should I?\n\nYes\n\n> Why?\n\nso|28"},
   T{"each question answered: its quote, a blank line, its answer", ed.show(A.ak.answer("> Should I?", "Yes", "> Which name do you want?\n\nencaje")),
     "> Which name do you want?\n\nencaje\n\n> Should I?\n\nYes|51"},
   T{"the quote alone again: what is written kept", ed.show(A.ak.answer(q(), "", "> Which name do you want?\n\nmy own\nwords\n\nPS")),
     "> Which name do you want?\n\nmy own\nwords\n\nPS|39"},
   T{"the quote alone again, what is written right under it kept, closed", ed.show(A.ak.answer(q(), "", "> Which name do you want?\nmy own\nwords\n\nPS")),
     "> Which name do you want?\n\nmy own\nwords\n\nPS|39"},
   T{"the quote alone again on its blank line", ed.show(A.ak.answer(q(), "", "> Which name do you want?\n\n")), "> Which name do you want?\n\n|27"},
   T{"the quote alone again on an empty line (before 12-15)", ed.show(A.ak.answer(q(), "", "> Which name do you want?\n")), "> Which name do you want?\n\n|27"},
   T{"a second question after the first", ed.show(A.ak.answer("> Why?", "", "> Which name do you want?\n\nencaje")),
     "> Which name do you want?\n\nencaje\n\n> Why?\n\n|43"},
   T{"pick 2", Maybe.default(&2, String, A.ak.pick(A.ak.Hit{q(), ["a", "b"], 0n}, 2n), "none"), "b"},
   T{"pick 0: the quote alone", Maybe.default(&2, String, A.ak.pick(A.ak.Hit{q(), ["a", "b"], 0n}, 0n), "none"), ""},
   T{"pick 3 of 2: none", Maybe.default(&2, String, A.ak.pick(A.ak.Hit{q(), ["a", "b"], 0n}, 3n), "none"), "none"}]

def run(ts: List<&2, T>, +ok: Nat, +all: Nat) -> IO(Unit):
  match ts:
    case []:
      IO.print("PASS: " ++ Nat.show(ok) ++ " / " ++ Nat.show(all))
    case T{+name, +got, +want} <> rest:
      +same = String.eq(got, want)
      do IO<Unit>:
        IO.print(Bool.pick(String, same, "", "FAIL " ++ name ++ ": got [" ++ got ++ "], want [" ++ want ++ "]"))
        run(rest, Bool.pick(Nat, same, Nat.add(ok, 1n), ok), Nat.add(all, 1n))

def main() -> IO(Unit):
  run(cases(), 0n, 0n)
