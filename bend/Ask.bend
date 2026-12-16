
import Base
import ./Pretty.bend as P

# Ask: mugen's questions in its answers, quoted into the input to be
# answered under (the user, 12-05: "In mugen (terminal version) I want to be
# able to navigate to a question (either with point or a mouse click) and
# have that question be quoted in the edit text box for an easy copy-paste
# substitute. Similar to what mugen-app already does."). Pure: the screen
# (Screen.bend, Questions) finds the line a click or the point is on and
# puts what this answers in the input.
#
# A question is found as mugen-app finds it (its server/Render.bend rd.asks,
# from mugen's rules: each question a paragraph of its own, ending in "?"):
# a paragraph (or a list's item) of an answer, outside code, whose text ends
# in "?" but for white space, a closing parenthesis or an emphasis mark; it
# offers the items of the list right under it (2 to 9 of them), else "Yes"
# and "No" when it asks leave ("Should I ...", "May I ..."). Its quote is
# mugen-app's (web/Asks.bend quote): "> " and its text, its white space
# squashed, cut to 200 characters; an answer goes under it past a blank line
# (which closes the quote: an answer right under it is drawn in it; the
# user, 12-15: "All those 'Yes' shouldn't be part of the quote"; one right
# under it, as before, still read), and the same answer again takes the
# quote and the answer back out.
#
# Every def is prefixed `ak.` (a program's defs share one namespace).

# Text
# ----

# White space as JavaScript's \s has it.
def ak.space(+c: U32) -> Bool:
  U32.is_le(c, 32) || U32.is_eq(c, 160) || U32.is_eq(c, 5760) || (U32.is_ge(c, 8192) && U32.is_le(c, 8202))
    || U32.is_eq(c, 8232) || U32.is_eq(c, 8233) || U32.is_eq(c, 8239) || U32.is_eq(c, 8287) || U32.is_eq(c, 12288) || U32.is_eq(c, 65279)

def ak.rev(s: String, acc: String) -> String:
  match s:
    case SNil{}:
      acc
    case SCon{h, t}:
      ak.rev(t, SCon{h, acc})

# runs of white space made one space, and none at either end (a loop: sp,
# whether a space waits to be put before the next character)
def ak.squash.go(s: String, +sp: Bool, +acc: String) -> String:
  match s:
    case SNil{}:
      ak.rev(acc, "")
    case SCon{Chr{+c}, t}:
      ak.squash.go(t, Bool.pick(Bool, ak.space(c), Bool.not(String.is_empty(acc)), False{}),
        Bool.pick(String, ak.space(c), acc, SCon{Chr{c}, Bool.pick(String, sp, SCon{Chr{32}, acc}, acc)}))

def ak.squash(s: String) -> String:
  ak.squash.go(s, False{}, "")

# whether a line is only white space (a loop: && takes both sides)
def ak.blank.go(s: String, +ok: Bool) -> Bool:
  match s:
    case SNil{}:
      ok
    case SCon{Chr{+c}, t}:
      ak.blank.go(t, ok && ak.space(c))

def ak.blank(s: String) -> Bool:
  ak.blank.go(s, True{})

# the text less its "`" and "**" (what the screen draws as code and bold)
def ak.unmark.go(s: String, +acc: String) -> String:
  match s:
    case SNil{}:
      ak.rev(acc, "")
    case SCon{Chr{96}, t}:
      ak.unmark.go(t, acc)
    case SCon{Chr{42}, SCon{Chr{42}, t}}:
      ak.unmark.go(t, acc)
    case SCon{c, t}:
      ak.unmark.go(t, SCon{c, acc})

def ak.unmark(s: String) -> String:
  ak.unmark.go(s, "")

# A line's key: its letters and digits, lowercased, and what is past ASCII
# but white space and the punctuation, arrows, box lines and shapes the
# screen draws (U+2000 to U+2BFF: its bullet, its bar, its dot). A line as
# the screen shows it (its prefix, its bullet, its marks gone, wrapped or
# not) and as mugen wrote it have one key.
def ak.keep(+c: U32) -> Bool:
  (U32.is_ge(c, 48) && U32.is_le(c, 57)) || (U32.is_ge(c, 65) && U32.is_le(c, 90)) || (U32.is_ge(c, 97) && U32.is_le(c, 122))
    || (U32.is_gt(c, 127) && Bool.not(ak.space(c)) && Bool.not(U32.is_ge(c, 8192) && U32.is_le(c, 11263)))

def ak.lower(+c: U32) -> U32:
  Bool.pick(U32, U32.is_ge(c, 65) && U32.is_le(c, 90), (c + 32 : U32), c)

def ak.key.go(s: String, +acc: String) -> String:
  match s:
    case SNil{}:
      ak.rev(acc, "")
    case SCon{Chr{+c}, t}:
      ak.key.go(t, Bool.pick(String, ak.keep(c), SCon{Chr{ak.lower(c)}, acc}, acc))

def ak.key(s: String) -> String:
  ak.key.go(s, "")

# what may follow a question's "?": white space, a closing parenthesis, an
# emphasis mark (* or _); b, the answer before c
def ak.trail(+c: U32) -> Bool:
  ak.space(c) || U32.is_eq(c, 41) || U32.is_eq(c, 42) || U32.is_eq(c, 95)

def ak.asks.end(s: String, +b: Bool) -> Bool:
  match s:
    case SNil{}:
      b
    case SCon{Chr{+c}, t}:
      ak.asks.end(t, Bool.pick(Bool, ak.trail(c), b, U32.is_eq(c, 63)))

# whether a text asks: it ends in "?", but for its trail
def ak.asks(s: String) -> Bool:
  ak.asks.end(s, False{})

# The question's line in the box: quoted, cut to 200 characters.
def ak.quote(+t: String) -> String:
  "> " ++ Bool.pick(String, Nat.is_gt(String.length(t), 200n), String.take(t, 199n) ++ "\u{2026}", t)

# Lines
# -----

# the digits a text starts with (a loop: on, still in them)
def ak.digits(s: String, +on: Bool, +n: Nat) -> Nat:
  match s:
    case SNil{}:
      n
    case SCon{Chr{+c}, t}:
      +in = on && U32.is_ge(c, 48) && U32.is_le(c, 57)
      ak.digits(t, in, Bool.pick(Nat, in, 1n+n, n))

def ak.ordered.at(+n: Nat, +rest: String) -> Bool:
  Nat.is_gt(n, 0n) && Nat.is_le(n, 3n) && (String.starts_with(rest, ". ") || String.starts_with(rest, ") "))

# "1. x", "12) x"
def ak.ordered(+tl: String) -> Bool:
  +n = ak.digits(tl, True{}, 0n)
  ak.ordered.at(n, String.drop(tl, n))

# "- x", "* x", "+ x"
def ak.bullet(+tl: String) -> Bool:
  String.starts_with(tl, "- ") || String.starts_with(tl, "* ") || String.starts_with(tl, "+ ")

# a line (less its indent): 0 blank, 1 a code fence, 2 prose, 3 a list's
# item, 4 any other (a heading, a table's row)
def ak.line.k(+tl: String) -> Nat:
  Bool.pick(Nat, ak.blank(tl), 0n, Bool.pick(Nat, String.starts_with(tl, "```"), 1n,
    Bool.pick(Nat, ak.bullet(tl) || ak.ordered(tl), 3n, Bool.pick(Nat, String.starts_with(tl, "#") || String.starts_with(tl, "|"), 4n, 2n))))

# an item's text, past its marker
def ak.item.text(+tl: String) -> String:
  +n = ak.digits(tl, True{}, 0n)
  P.pp.ltrim(String.drop(tl, Bool.pick(Nat, Nat.is_gt(n, 0n), Nat.add(n, 1n), 1n)))

# Units
# -----

# A unit of an answer: k 0 a blank line, 1 a paragraph, 2 a list's item, 3
# anything else (code, a heading, a table); its text (its lines joined by
# spaces, an item's marker left out); its lines' keys.
type ak.U is Data:
  ak.U{k: Nat, text: String, keys: List<&2, String>}

def ak.u.k(u: ak.U) -> Nat:
  match u:
    case ak.U{k, t, ks}:
      k

def ak.u.text(u: ak.U) -> String:
  match u:
    case ak.U{k, t, ks}:
      t

def ak.u.keys(u: ak.U) -> List<&2, String>:
  match u:
    case ak.U{k, t, ks}:
      ks

def ak.none() -> ak.U:
  ak.U{0n, "", []}

def ak.other() -> ak.U:
  ak.U{3n, "", []}

# a line more of the paragraph or item being read
def ak.u.more(u: ak.U, +l: String) -> ak.U:
  match u:
    case ak.U{k, t, ks}:
      ak.U{k, t ++ " " ++ String.trim(l), List.append(&2, String, ks, [ak.key(l)])}

# the reading: in a code fence, the unit being read (k 0: none), the units
# read (the last first)
type ak.R is Data:
  ak.R{code: Bool, cur: ak.U, acc: List<&2, ak.U>}

def ak.r.acc(r: ak.R) -> List<&2, ak.U>:
  match r:
    case ak.R{c, u, a}:
      a

def ak.flush(+u: ak.U, +acc: List<&2, ak.U>) -> List<&2, ak.U>:
  Bool.pick(List<&2, ak.U>, Nat.is_eq(ak.u.k(u), 0n), acc, u <> acc)

# a line read: in code, only a fence counts (it ends the code); out of it,
# a blank line or anything else ends the unit, an item starts one, prose
# starts a paragraph or goes on with the one or the item read (as
# Markdown's lazy lines do)
def ak.step.k(code: Bool, k: Nat, +cur: ak.U, +acc: List<&2, ak.U>, +l: String, +tl: String) -> ak.R:
  match code k:
    case True{} 1n:
      ak.R{False{}, ak.none(), acc}
    case True{} _:
      ak.R{True{}, cur, acc}
    case False{} 0n:
      ak.R{False{}, ak.none(), ak.none() <> ak.flush(cur, acc)}
    case False{} 1n:
      ak.R{True{}, ak.none(), ak.other() <> ak.flush(cur, acc)}
    case False{} 3n:
      ak.R{False{}, ak.U{2n, String.trim(ak.item.text(tl)), [ak.key(l)]}, ak.flush(cur, acc)}
    case False{} 2n:
      ak.R{False{}, Bool.pick(ak.U, Nat.is_eq(ak.u.k(cur), 0n), ak.U{1n, String.trim(tl), [ak.key(l)]}, ak.u.more(cur, tl)), acc}
    case False{} _:
      ak.R{False{}, ak.none(), ak.other() <> ak.flush(cur, acc)}

def ak.step(r: ak.R, +l: String) -> ak.R:
  match r:
    case ak.R{code, cur, acc}:
      +tl = P.pp.ltrim(l)
      ak.step.k(code, ak.line.k(tl), cur, acc, l, tl)

def ak.read.go(ls: List<&2, String>, +r: ak.R) -> ak.R:
  match ls:
    case Nil{}:
      r
    case Con{+l, t}:
      ak.read.go(t, ak.step(r, l))

def ak.read.end(r: ak.R) -> List<&2, ak.U>:
  match r:
    case ak.R{c, cur, acc}:
      List.reverse(&2, ak.U, ak.flush(cur, acc))

# an answer's units, in order (its text as the screen cleans it)
def ak.units(+text: String) -> List<&2, ak.U>:
  ak.read.end(ak.read.go(P.pp.lines(P.pp.clean(text)), ak.R{False{}, ak.none(), []}))

# Questions
# ---------

# What a line of an answer is to the questions: its key; the question's
# quote and the answers it offers; k 0 a line of the question, else the
# line of the k-th answer offered.
type ak.T is Data:
  ak.T{key: String, quote: String, opts: List<&2, String>, k: Nat}

# a question's line (or an answer's) found: its quote, its answers, k as ak.T's
type ak.Hit is Data:
  ak.Hit{quote: String, opts: List<&2, String>, k: Nat}

def ak.hit.quote(h: ak.Hit) -> String:
  match h:
    case ak.Hit{q, o, k}:
      q

def ak.hit.opts(h: ak.Hit) -> List<&2, String>:
  match h:
    case ak.Hit{q, o, k}:
      o

def ak.hit.k(h: ak.Hit) -> Nat:
  match h:
    case ak.Hit{q, o, k}:
      k

# The items of the list under a unit: past blank lines, the items, blank
# lines between them too (a loop: on, still in the list)
def ak.items.go(us: List<&2, ak.U>, +on: Bool, +acc: List<&2, ak.U>) -> List<&2, ak.U>:
  match us:
    case Nil{}:
      List.reverse(&2, ak.U, acc)
    case Con{+u, t}:
      +k = ak.u.k(u)
      +item = on && Nat.is_eq(k, 2n)
      ak.items.go(t, item || (on && Nat.is_eq(k, 0n)), Bool.pick(List<&2, ak.U>, item, u <> acc, acc))

def ak.items(us: List<&2, ak.U>) -> List<&2, ak.U>:
  ak.items.go(us, True{}, [])

def ak.texts(us: List<&2, ak.U>) -> List<&2, String>:
  match us:
    case Nil{}:
      []
    case Con{u, t}:
      String.take(ak.squash(ak.unmark(ak.u.text(u))), 300n) <> ak.texts(t)

# a question with no list under it: "Yes" and "No" when it asks leave, as
# mugen-app offers them (rd.yes.no: its last sentence's start)
def ak.leaves() -> List<&2, String>:
  ["should i", "should we", "shall i", "shall we", "may i", "can i", "could i", "do you want", "want me", "is it ok", "is that ok", "ok to",
   "would you like", "go ahead", "do i", "should mugen", "should that", "should it", "is this right", "is that right", "is it right"]

def ak.any.prefix(ps: List<&2, String>, +s: String) -> Bool:
  match ps:
    case Nil{}:
      False{}
    case Con{+p, t}:
      String.starts_with(s, p) || ak.any.prefix(t, s)

# the text after its last ". " (the whole of it, if none; a blank rest
# keeps the one before)
def ak.last.go(s: String, +best: String) -> String:
  match s:
    case SNil{}:
      best
    case SCon{Chr{46}, SCon{Chr{32}, +t}}:
      ak.last.go(t, Bool.pick(String, ak.blank(t), best, t))
    case SCon{c, t}:
      ak.last.go(t, best)

def ak.yes.no(+q: String) -> List<&2, String>:
  Bool.pick(List<&2, String>, ak.any.prefix(ak.leaves(), String.to_lower(String.trim(ak.last.go(q, q)))), ["Yes", "No"], [])

# what a question offers: the list's items under it (2 to 9), else yes and no
def ak.offers(+q: String, +its: List<&2, ak.U>) -> List<&2, String>:
  +n = List.length(&2, ak.U, its)
  Bool.pick(List<&2, String>, Nat.is_ge(n, 2n) && Nat.is_le(n, 9n), ak.texts(its), ak.yes.no(q))

def ak.line.ts(ks: List<&2, String>, +q: String, +os: List<&2, String>, +k: Nat) -> List<&2, ak.T>:
  match ks:
    case Nil{}:
      []
    case Con{key, t}:
      ak.T{key, q, os, k} <> ak.line.ts(t, q, os, k)

# the lines of the k-th answer offered, and those after it
def ak.opt.ts(us: List<&2, ak.U>, +q: String, +os: List<&2, String>, +k: Nat) -> List<&2, ak.T>:
  match us:
    case Nil{}:
      []
    case Con{u, t}:
      List.append(&2, ak.T, ak.line.ts(ak.u.keys(u), q, os, k), ak.opt.ts(t, q, os, Nat.add(k, 1n)))

# a question's lines: its answers' first (an item that asks is the answer
# it is first), then its own
def ak.ask.ts(+u: ak.U, +rest: List<&2, ak.U>) -> List<&2, ak.T>:
  +text = ak.squash(ak.unmark(ak.u.text(u)))
  +q = ak.quote(text)
  +its = Bool.pick(List<&2, ak.U>, Nat.is_eq(ak.u.k(u), 1n), ak.items(rest), [])
  +os = ak.offers(text, its)
  +shown = Bool.pick(List<&2, ak.U>, Nat.is_ge(List.length(&2, ak.U, its), 2n) && Nat.is_le(List.length(&2, ak.U, its), 9n), its, [])
  List.append(&2, ak.T, ak.opt.ts(shown, q, os, 1n), ak.line.ts(ak.u.keys(u), q, os, 0n))

def ak.ask.if(ask: Bool, +u: ak.U, +rest: List<&2, ak.U>) -> List<&2, ak.T>:
  match ask:
    case True{}:
      ak.ask.ts(u, rest)
    case False{}:
      []

# every question's lines, in order (a loop over the units)
def ak.ts.go(us: List<&2, ak.U>, +acc: List<&2, ak.T>) -> List<&2, ak.T>:
  match us:
    case Nil{}:
      acc
    case Con{+u, +t}:
      +k = ak.u.k(u)
      ak.ts.go(t, List.append(&2, ak.T, acc, ak.ask.if((Nat.is_eq(k, 1n) || Nat.is_eq(k, 2n)) && ak.asks(ak.unmark(ak.u.text(u))), u, t)))

def ak.ts(+text: String) -> List<&2, ak.T>:
  ak.ts.go(ak.units(text), [])

# the questions of an answer: their quotes, in order (each once per line)
def ak.quotes.of(ts: List<&2, ak.T>) -> List<&2, String>:
  match ts:
    case Nil{}:
      []
    case Con{ak.T{key, q, os, k}, t}:
      List.append(&2, String, Bool.pick(List<&2, String>, Nat.is_eq(k, 0n), [q], []), ak.quotes.of(t))

# whether line key is the line of t: the same key, or the same after who's
# name (an agent's answer's first row starts "[Name] ")
def ak.is(+key: String, +wk: String, t: ak.T) -> Bool:
  match t:
    case ak.T{+k2, q, os, k}:
      Bool.not(String.is_empty(k2)) && (String.eq(key, k2) || (Bool.not(String.is_empty(wk)) && String.eq(key, wk ++ k2)))

def ak.got(hit: Bool, t: ak.T, +got: Maybe<&2, ak.Hit>) -> Maybe<&2, ak.Hit>:
  match hit t:
    case True{} ak.T{key, q, os, k}:
      Some{ak.Hit{q, os, k}}
    case False{} _:
      got

# (a loop, the first found kept)
def ak.find.go(ts: List<&2, ak.T>, +key: String, +wk: String, +got: Maybe<&2, ak.Hit>) -> Maybe<&2, ak.Hit>:
  match ts:
    case Nil{}:
      got
    case Con{+t, r}:
      ak.find.go(r, key, wk, ak.got(Maybe.is_none(&2, ak.Hit, got) && ak.is(key, wk, t), t, got))

# The question a line of an answer is in, or offers (line: the line as the
# screen shows it, its rows joined; who: the agent's whose answer it is, ""
# mugen's), if any.
def ak.find(+text: String, +who: String, +line: String) -> Maybe<&2, ak.Hit>:
  ak.find.go(ak.ts(text), ak.key(line), ak.key(Bool.pick(String, String.is_empty(who), "", "[" ++ who ++ "] ")), None{})

# The input
# ---------

# The box's lines, as JavaScript's split("\n") gives them ([] for no text)
def ak.lines(+s: String) -> List<&2, String>:
  Bool.pick(List<&2, String>, String.is_empty(s), [], P.pp.split(s))

def ak.unlines(xs: List<&2, String>) -> String:
  String.join(xs, "\n")

def ak.quoted(+s: String) -> Bool:
  String.starts_with(s, ">")

# The box cut at a question's quote: the lines before it (in order) and the
# lines after it.
type ak.Cut is Data:
  ak.Cut{+before: List<&2, String>, +after: List<&2, String>}

def ak.cut.got(hit: Bool, +acc: List<&2, String>, +t: List<&2, String>, +got: Maybe<&2, ak.Cut>) -> Maybe<&2, ak.Cut>:
  match hit:
    case True{}:
      Some{ak.Cut{List.reverse(&2, String, acc), t}}
    case False{}:
      got

# (a loop, the first quote kept)
def ak.cut.go(xs: List<&2, String>, +q: String, +acc: List<&2, String>, +got: Maybe<&2, ak.Cut>) -> Maybe<&2, ak.Cut>:
  match xs:
    case Nil{}:
      got
    case Con{+x, +t}:
      ak.cut.go(t, q, x <> acc, ak.cut.got(Maybe.is_none(&2, ak.Cut, got) && String.eq(x, q), acc, t, got))

def ak.cut(xs: List<&2, String>, +q: String) -> Maybe<&2, ak.Cut>:
  ak.cut.go(xs, q, [], None{})

# An answer's lines under its quote, past the blank line that closes it: up
# to a blank line or another quote.
def ak.answer.line(+l: String) -> Bool:
  Bool.not(ak.blank(l)) && Bool.not(ak.quoted(l))

# the lines under a quote past the blank line that closes it, if there is one
def ak.skip.blank(xs: List<&2, String>) -> List<&2, String>:
  match xs:
    case Nil{}:
      []
    case Con{+x, +t}:
      Bool.pick(List<&2, String>, ak.blank(x), t, x <> t)

# (loops: on, still in the answer)
def ak.block.take.go(xs: List<&2, String>, +on: Bool, +acc: List<&2, String>) -> List<&2, String>:
  match xs:
    case Nil{}:
      List.reverse(&2, String, acc)
    case Con{+x, t}:
      +in = on && ak.answer.line(x)
      ak.block.take.go(t, in, Bool.pick(List<&2, String>, in, x <> acc, acc))

def ak.block.take(xs: List<&2, String>) -> List<&2, String>:
  ak.block.take.go(xs, True{}, [])

def ak.block.drop.go(xs: List<&2, String>, +on: Bool, +acc: List<&2, String>) -> List<&2, String>:
  match xs:
    case Nil{}:
      List.reverse(&2, String, acc)
    case Con{+x, t}:
      +in = on && ak.answer.line(x)
      ak.block.drop.go(t, in, Bool.pick(List<&2, String>, in, acc, x <> acc))

def ak.block.drop(xs: List<&2, String>) -> List<&2, String>:
  ak.block.drop.go(xs, True{}, [])

# (a loop over the lines reversed: on, still in the blank ones at the end)
def ak.drop.blanks.loop(xs: List<&2, String>, +on: Bool, +acc: List<&2, String>) -> List<&2, String>:
  match xs:
    case Nil{}:
      List.reverse(&2, String, acc)
    case Con{+x, t}:
      +in = on && ak.blank(x)
      ak.drop.blanks.loop(t, in, Bool.pick(List<&2, String>, in, acc, x <> acc))

def ak.drop.blanks(xs: List<&2, String>) -> List<&2, String>:
  List.reverse(&2, String, ak.drop.blanks.loop(List.reverse(&2, String, xs), True{}, []))

# What an answer does to the box: its new text, and where the cursor goes
# (the characters before it).
type ak.Ed is Data:
  ak.Ed{text: String, at: Nat}

def ak.ed.text(e: ak.Ed) -> String:
  match e:
    case ak.Ed{t, a}:
      t

def ak.ed.at(e: ak.Ed) -> Nat:
  match e:
    case ak.Ed{t, a}:
      a

def ak.ed.end(+t: String) -> ak.Ed:
  ak.Ed{t, String.length(t)}

# the text of all the lines, the cursor after those of head
def ak.ed.of(+all: List<&2, String>, +head: List<&2, String>) -> ak.Ed:
  ak.Ed{ak.unlines(all), String.length(ak.unlines(head))}

def ak.back.blank(xs: List<&2, String>) -> List<&2, String>:
  match xs:
    case Nil{}:
      []
    case Con{+x, +t}:
      List.reverse(&2, String, Bool.pick(List<&2, String>, ak.blank(x), t, x <> t))

def ak.unanswer.join(+b: List<&2, String>, +rest: List<&2, String>) -> String:
  match rest:
    case Con{+x, +t}:
      Bool.pick(String, ak.blank(x), ak.unlines(List.append(&2, String, b, t)), ak.unlines(List.append(&2, String, ak.back.blank(List.reverse(&2, String, b)), x <> t)))
    case Nil{}:
      ak.unlines(ak.back.blank(List.reverse(&2, String, b)))

# A question's quote and answer taken out of the box (b the lines before
# the quote, a those after it past the blank line that closes it), and the
# blank line that kept them apart.
def ak.unanswer(+b: List<&2, String>, +a: List<&2, String>) -> String:
  ak.unanswer.join(b, ak.block.drop(a))

# a question's quote, the blank line that closes it, and the answer
def ak.answered(+q: String, +text: String) -> List<&2, String>:
  [q, "", text]

# the quote new to the box: at its end, after a blank line (none in an
# empty box), the answer under it past a blank line, the cursor after it
def ak.answer.new(+q: String, +text: String, +ls: List<&2, String>) -> ak.Ed:
  +kept = ak.drop.blanks(ls)
  ak.ed.end(ak.unlines(List.append(&2, String, Bool.pick(List<&2, String>, List.is_empty(&2, String, kept), [], List.append(&2, String, kept, [""])), ak.answered(q, text))))

# what is under a quote there: 0 an answer replaced by this one, 1 the same
# answer again (taken back), 2 the quote alone asked for (what is written
# under it kept, the cursor at its end; a blank line under it written on);
# a, the lines under the quote past the blank line that closes it
def ak.answer.k(+text: String, +a: List<&2, String>) -> Nat:
  Bool.pick(Nat, String.is_empty(text), 2n, Bool.pick(Nat, String.eq(ak.unlines(ak.block.take(a)), text), 1n, 0n))

def ak.own.rest(+kept: List<&2, String>, +a: List<&2, String>) -> List<&2, String>:
  match a:
    case Con{+x, +t}:
      Bool.pick(List<&2, String>, List.is_empty(&2, String, kept) && ak.blank(x), t, ak.block.drop(x <> t))
    case Nil{}:
      []

def ak.answer.in(k: Nat, +b: List<&2, String>, +q: String, +text: String, +a: List<&2, String>) -> ak.Ed:
  match k:
    case 0n:
      +head = List.append(&2, String, b, ak.answered(q, text))
      ak.ed.of(List.append(&2, String, head, ak.block.drop(a)), head)
    case 1n:
      ak.ed.end(ak.unanswer(b, a))
    case _:
      +kept = ak.block.take(a)
      +head = List.append(&2, String, b, q <> "" <> Bool.pick(List<&2, String>, List.is_empty(&2, String, kept), [""], kept))
      ak.ed.of(List.append(&2, String, head, ak.own.rest(kept, a)), head)

def ak.answer.at(m: Maybe<&2, ak.Cut>, +q: String, +text: String, +ls: List<&2, String>) -> ak.Ed:
  match m:
    case None{}:
      ak.answer.new(q, text, ls)
    case Some{ak.Cut{+b, +a}}:
      +past = ak.skip.blank(a)
      ak.answer.in(ak.answer.k(text, past), b, q, text, past)

# An answer put into the box under its question's quote (q, its line) and
# the blank line that closes it: where the quote is not in the box, at its
# end, after a blank line; where it is, the answer under it replaced, and
# the same answer again taken back (the quote with it). "" (the quote
# alone) keeps what is written under it and puts the cursor at its end, or
# on the line under the blank one, out of the quote.
def ak.answer(+q: String, +text: String, +box: String) -> ak.Ed:
  +ls = ak.lines(box)
  ak.answer.at(ak.cut(ls, q), q, text, ls)

# the k-th answer a question offers (k from 1; 0 the quote alone: ""), if
# it offers one
def ak.pick(+h: ak.Hit, +k: Nat) -> Maybe<&2, String>:
  Bool.pick(Maybe<&2, String>, Nat.is_eq(k, 0n), Some{""}, List.get(&2, String, ak.hit.opts(h), Nat.sub(k, 1n)))
