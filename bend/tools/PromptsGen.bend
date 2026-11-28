import Base
import ../Sys.bend as S

# PromptsGen: bend/Prompts.bend from UniiChat's own sources, word for word:
# `promptsgen UNIICHAT_DIR > bend/Prompts.bend` (`nix build .#promptsgen`, or
# `bend bend/tools/PromptsGen.bend -o run/promptsgen`). Its prompt.txt (a
# turn's and a compaction's system prompt), the subagent's and the devices'
# docs (Tools.ts), the goal check's prompts (Server.ts), the agents' names
# (Names.ts). The flake's `prompts` check regenerates it and compares.
#
# It reads the sources as tools/prompts.py did, which it replaces (its
# output byte for byte the same): the files with universal newlines; a
# template is the text from `const NAME = ` and a backquote, at a line's
# start (any spaces before the `=`), to the first backquote and `;`, with no
# `${` in it and only a backslash before a backquote undone; a string
# literal, from `const NAME = "` to its closing quote, which a `;` follows,
# decoded as Python's unicode_escape decodes (\n, \t, \\, \", \', \xHH,
# \uHHHH, \UHHHHHHHH, octal, a backslash and a newline dropped, any other
# escape kept as written); a list of words, from `const NAME = ` and a
# backquote to the next backquote, split at whitespace. Every text is
# printed as a Bend literal: only \\, \" and \n escaped; any other
# character under 32 or past 126 stops it.
#
# Every def is prefixed `pg.` (a program's defs share one namespace).

type pg.R is Data:
  pg.Ok{text: String}
  pg.Err{why: String}

# Characters ----------------------------------------------------------------

def pg.code(c: Char) -> U32:
  match c:
    case Chr{n}:
      n

def pg.ch(+n: U32) -> String:
  SCon{Chr{n}, SNil{}}

# Python's str.isspace, on one scalar
def pg.is.space(+c: U32) -> Bool:
  Bool.or(Bool.or(Bool.and(U32.is_ge(c, 9), U32.is_le(c, 13)), Bool.and(U32.is_ge(c, 28), U32.is_le(c, 32))),
    Bool.or(Bool.or(U32.is_eq(c, 133), U32.is_eq(c, 160)),
      Bool.or(Bool.or(U32.is_eq(c, 5760), Bool.and(U32.is_ge(c, 8192), U32.is_le(c, 8202))),
        Bool.or(Bool.or(U32.is_eq(c, 8232), U32.is_eq(c, 8233)),
          Bool.or(Bool.or(U32.is_eq(c, 8239), U32.is_eq(c, 8287)), U32.is_eq(c, 12288))))))

def pg.head.is(+s: String, +x: U32) -> Bool:
  match s:
    case SNil{}:
      False{}
    case SCon{Chr{c}, t}:
      U32.is_eq(c, x)

def pg.head.space(+s: String) -> Bool:
  match s:
    case SNil{}:
      False{}
    case SCon{Chr{+c}, t}:
      pg.is.space(c)

# Universal newlines (Python's text mode): \r\n and a lone \r read as \n.
# A scalar put on acc (reversed), lf when a \n follows it: a \r before a \n
# is dropped (the \n stays), any other \r is a \n
def pg.nl.keep(+c: U32, lf: Bool, +acc: String) -> String:
  Bool.pick(String, U32.is_eq(c, 13), Bool.pick(String, lf, acc, SCon{Chr{10}, acc}), SCon{Chr{c}, acc})

def pg.nl.go(s: String, acc: String) -> String:
  match s:
    case SNil{}:
      String.reverse(acc)
    case SCon{Chr{+c}, +t}:
      pg.nl.go(t, pg.nl.keep(c, pg.head.is(t, 10), acc))

def pg.nl(s: String) -> String:
  pg.nl.go(s, SNil{})

# Python's str.strip
def pg.lstrip.go(s: String, sp: Bool) -> String:
  match s sp:
    case SNil{} _:
      SNil{}
    case SCon{h, +t} True{}:
      pg.lstrip.go(t, pg.head.space(t))
    case SCon{h, t} False{}:
      SCon{h, t}

def pg.lstrip(+s: String) -> String:
  pg.lstrip.go(s, pg.head.space(s))

def pg.strip(s: String) -> String:
  String.reverse(pg.lstrip(String.reverse(pg.lstrip(s))))

# a word (reversed as it was gathered) put on the list, if there is one
def pg.words.put(+w: String, +acc: List<&2, String>) -> List<&2, String>:
  Bool.pick(List<&2, String>, String.is_empty(w), acc, String.reverse(w) <> acc)

# Python's str.split(): the words between runs of whitespace
def pg.words.go(s: String, +w: String, +acc: List<&2, String>) -> List<&2, String>:
  match s:
    case SNil{}:
      List.reverse(&2, String, pg.words.put(w, acc))
    case SCon{Chr{+c}, t}:
      pg.words.go(t, Bool.pick(String, pg.is.space(c), SNil{}, SCon{Chr{c}, w}),
        Bool.pick(List<&2, String>, pg.is.space(c), pg.words.put(w, acc), acc))

def pg.words(s: String) -> List<&2, String>:
  pg.words.go(s, SNil{}, [])

# Finding a constant ----------------------------------------------------------

# spaces (U+0020 only, a regex's ` *`) dropped
def pg.spaces.go(s: String, sp: Bool) -> String:
  match s sp:
    case SNil{} _:
      SNil{}
    case SCon{h, +t} True{}:
      pg.spaces.go(t, pg.head.is(t, 32))
    case SCon{h, t} False{}:
      SCon{h, t}

def pg.spaces(+s: String, sp: Bool) -> String:
  match sp:
    case True{}:
      pg.spaces.go(s, pg.head.is(s, 32))
    case False{}:
      s

# what follows `pre` (`const NAME`), its spaces when sp, then `= ` and q
def pg.past(+s: String, +pre: String, sp: Bool) -> String:
  pg.spaces(String.drop(s, String.length(pre)), sp)

# s opens the constant: `pre`, then spaces when sp, then `= ` and q
def pg.opens(+s: String, +pre: String, +sp: Bool, +q: String) -> Bool:
  Bool.and(String.starts_with(s, pre), String.starts_with(pg.past(s, pre, sp), "= " ++ q))

# the text after the opener on the first line that has one at its start
def pg.find.go(s: String, +pre: String, +sp: Bool, +q: String, hit: Bool) -> Maybe<&2, String>:
  match s hit:
    case SNil{} _:
      None{}
    case SCon{h, t} True{}:
      Some{String.drop(pg.past(SCon{h, t}, pre, sp), String.length("= " ++ q))}
    case SCon{Chr{+c}, +t} False{}:
      pg.find.go(t, pre, sp, q, Bool.and(U32.is_eq(c, 10), pg.opens(t, pre, sp, q)))

def pg.find(+s: String, +pre: String, +sp: Bool, +q: String) -> Maybe<&2, String>:
  pg.find.go(s, pre, sp, q, pg.opens(s, pre, sp, q))

# the text before the first `end`, if there is one
def pg.upto.go(s: String, +end: String, hit: Bool, acc: String) -> Maybe<&2, String>:
  match s hit:
    case SNil{} _:
      None{}
    case SCon{h, t} True{}:
      Some{String.reverse(acc)}
    case SCon{h, +t} False{}:
      pg.upto.go(t, end, String.starts_with(t, end), SCon{h, acc})

def pg.upto(+s: String, +end: String) -> Maybe<&2, String>:
  pg.upto.go(s, end, String.starts_with(s, end), SNil{})

# Templates -----------------------------------------------------------------

# a backslash before a backquote dropped (Python's replace("\\`", "`"))
def pg.unbt.go(s: String, drop: Bool) -> String:
  match s drop:
    case SNil{} _:
      SNil{}
    case SCon{h, +t} True{}:
      pg.unbt.go(t, String.starts_with(t, "\\`"))
    case SCon{h, +t} False{}:
      SCon{h, pg.unbt.go(t, String.starts_with(t, "\\`"))}

def pg.unbt(+s: String) -> String:
  pg.unbt.go(s, String.starts_with(s, "\\`"))

def pg.tpl.body(+name: String, m: Maybe<&2, String>) -> pg.R:
  match m:
    case None{}:
      pg.Err{"no plain template " ++ name}
    case Some{+b}:
      Bool.pick(pg.R, String.contains(b, "${"), pg.Err{"no plain template " ++ name}, pg.Ok{pg.unbt(b)})

def pg.tpl.at(+name: String, m: Maybe<&2, String>) -> pg.R:
  match m:
    case None{}:
      pg.Err{"no plain template " ++ name}
    case Some{r}:
      pg.tpl.body(name, pg.upto(r, "`;"))

# a template constant: `const NAME *= ` and a backquote, to "`;"
def pg.tpl(+text: String, +name: String) -> pg.R:
  pg.tpl.at(name, pg.find(text, "const " ++ name, True{}, "`"))

def pg.wds.of(m: Maybe<&2, String>) -> Maybe<&2, List<&2, String>>:
  match m:
    case None{}:
      None{}
    case Some{b}:
      Some{pg.words(b)}

def pg.wds.at(m: Maybe<&2, String>) -> Maybe<&2, List<&2, String>>:
  match m:
    case None{}:
      None{}
    case Some{r}:
      pg.wds.of(pg.upto(r, "`"))

# a list of words: `const NAME = ` and a backquote, to the next backquote
def pg.words.of(+text: String, +name: String) -> Maybe<&2, List<&2, String>>:
  pg.wds.at(pg.find(text, "const " ++ name ++ " ", False{}, "`"))

# String literals -------------------------------------------------------------

# what a scalar is in a literal's body: 0 any, 1 the closing quote, 2 a
# backslash (the next scalar is taken as it is)
def pg.lit.kind(+s: String) -> Nat:
  Bool.pick(Nat, pg.head.is(s, 34), 1n, Bool.pick(Nat, pg.head.is(s, 92), 2n, 0n))

# a literal's body as written, up to its closing quote, which a `;` follows
# (k 3: the scalar after a backslash)
def pg.lit.go(s: String, k: Nat, acc: String) -> Maybe<&2, String>:
  match s k:
    case SNil{} _:
      None{}
    case SCon{h, +t} 1n:
      Bool.pick(Maybe<&2, String>, pg.head.is(t, 59), Some{String.reverse(acc)}, None{})
    case SCon{h, t} 2n:
      pg.lit.go(t, 3n, SCon{h, acc})
    case SCon{h, +t} _:
      pg.lit.go(t, pg.lit.kind(t), SCon{h, acc})

# Python's unicode_escape decoding, a scalar at a time: mode 0 plain, 1
# after a backslash, 2 hex digits (left to read), 3 octal digits
type pg.St is Data:
  pg.St{mode: Nat, val: U32, left: Nat, out: String, bad: Bool}

def pg.hex(+c: U32) -> U32:
  Bool.pick(U32, Bool.and(U32.is_ge(c, 48), U32.is_le(c, 57)), U32.sub(c, 48),
    Bool.pick(U32, Bool.and(U32.is_ge(c, 97), U32.is_le(c, 102)), U32.sub(c, 87),
      Bool.pick(U32, Bool.and(U32.is_ge(c, 65), U32.is_le(c, 70)), U32.sub(c, 55), 16)))

def pg.is.oct(+c: U32) -> Bool:
  Bool.and(U32.is_ge(c, 48), U32.is_le(c, 55))

# the scalar a one-letter escape stands for (\\ \' \" \a \b \f \n \r \t \v),
# or 0 for none
def pg.simple(+c: U32) -> U32:
  Bool.pick(U32, U32.is_eq(c, 92), 92, Bool.pick(U32, U32.is_eq(c, 39), 39, Bool.pick(U32, U32.is_eq(c, 34), 34,
    Bool.pick(U32, U32.is_eq(c, 97), 7, Bool.pick(U32, U32.is_eq(c, 98), 8, Bool.pick(U32, U32.is_eq(c, 102), 12,
      Bool.pick(U32, U32.is_eq(c, 110), 10, Bool.pick(U32, U32.is_eq(c, 114), 13, Bool.pick(U32, U32.is_eq(c, 116), 9,
        Bool.pick(U32, U32.is_eq(c, 118), 11, 0))))))))))

# how many hex digits an escape letter takes (x 2, u 4, U 8), or 0
def pg.hexes(+c: U32) -> Nat:
  Bool.pick(Nat, U32.is_eq(c, 120), 2n, Bool.pick(Nat, U32.is_eq(c, 117), 4n, Bool.pick(Nat, U32.is_eq(c, 85), 8n, 0n)))

# a plain scalar: a backslash starts an escape, any other is kept
def pg.plain(+c: U32, +out: String, +bad: Bool) -> pg.St:
  Bool.pick(pg.St, U32.is_eq(c, 92), pg.St{1n, 0, 0n, out, bad}, pg.St{0n, 0, 0n, SCon{Chr{c}, out}, bad})

# the scalar after a backslash
def pg.after(+c: U32, +out: String, +bad: Bool) -> pg.St:
  Bool.pick(pg.St, Bool.not(U32.is_eq(pg.simple(c), 0)), pg.St{0n, 0, 0n, SCon{Chr{pg.simple(c)}, out}, bad},
    Bool.pick(pg.St, Bool.not(Nat.is_eq(pg.hexes(c), 0n)), pg.St{2n, 0, pg.hexes(c), out, bad},
      Bool.pick(pg.St, pg.is.oct(c), pg.St{3n, U32.sub(c, 48), 2n, out, bad},
        Bool.pick(pg.St, U32.is_eq(c, 10), pg.St{0n, 0, 0n, out, bad},
          Bool.pick(pg.St, U32.is_eq(c, 78), pg.St{0n, 0, 0n, out, True{}},
            pg.St{0n, 0, 0n, SCon{Chr{c}, SCon{Chr{92}, out}}, bad})))))

def pg.hexd.put(+v: U32, +p: Nat, +out: String, +bad: Bool) -> pg.St:
  Bool.pick(pg.St, Nat.is_eq(p, 0n), pg.St{0n, 0, 0n, SCon{Chr{v}, out}, bad}, pg.St{2n, v, p, out, bad})

# a hex digit of \x, \u or \U: the last one puts the scalar
def pg.hexd(+c: U32, +val: U32, left: Nat, +out: String, +bad: Bool) -> pg.St:
  match left:
    case 0n:
      pg.St{0n, 0, 0n, out, True{}}
    case 1n+p:
      pg.hexd.put(U32.add(U32.mul(val, 16), pg.hex(c)), p, out, Bool.or(bad, U32.is_eq(pg.hex(c), 16)))

def pg.octd.put(+v: U32, +p: Nat, +out: String, +bad: Bool) -> pg.St:
  Bool.pick(pg.St, Nat.is_eq(p, 0n), pg.St{0n, 0, 0n, SCon{Chr{v}, out}, bad}, pg.St{3n, v, p, out, bad})

# an octal digit after the first (two more at most); any other scalar puts
# the value and is then read as plain
def pg.octd(+c: U32, +val: U32, left: Nat, +out: String, +bad: Bool) -> pg.St:
  match left:
    case 0n:
      pg.plain(c, SCon{Chr{val}, out}, bad)
    case 1n+p:
      Bool.pick(pg.St, pg.is.oct(c), pg.octd.put(U32.add(U32.mul(val, 8), U32.sub(c, 48)), p, out, bad),
        pg.plain(c, SCon{Chr{val}, out}, bad))

def pg.step.m(mode: Nat, +c: U32, +val: U32, +left: Nat, +out: String, +bad: Bool) -> pg.St:
  match mode:
    case 0n:
      pg.plain(c, out, bad)
    case 1n:
      pg.after(c, out, bad)
    case 2n:
      pg.hexd(c, val, left, out, bad)
    case _:
      pg.octd(c, val, left, out, bad)

def pg.step(st: pg.St, +c: U32) -> pg.St:
  match st:
    case pg.St{m, v, l, o, b}:
      pg.step.m(m, c, v, l, o, b)

def pg.unesc.go(s: String, st: pg.St) -> pg.St:
  match s:
    case SNil{}:
      st
    case SCon{Chr{+c}, t}:
      pg.unesc.go(t, pg.step(st, c))

# the end: a backslash or hex digits left unfinished fail; octal puts its value
def pg.unesc.end(mode: Nat, +val: U32, +out: String, +bad: Bool) -> pg.R:
  match mode:
    case 0n:
      Bool.pick(pg.R, bad, pg.Err{"an escape unicode_escape refuses"}, pg.Ok{String.reverse(out)})
    case 3n:
      Bool.pick(pg.R, bad, pg.Err{"an escape unicode_escape refuses"}, pg.Ok{String.reverse(SCon{Chr{val}, out})})
    case _:
      pg.Err{"an escape unicode_escape refuses"}

def pg.unesc.fin(st: pg.St) -> pg.R:
  match st:
    case pg.St{m, v, l, o, b}:
      pg.unesc.end(m, v, o, b)

def pg.unesc(s: String) -> pg.R:
  pg.unesc.fin(pg.unesc.go(s, pg.St{0n, 0, 0n, SNil{}, False{}}))

def pg.lit.body(+name: String, m: Maybe<&2, String>) -> pg.R:
  match m:
    case None{}:
      pg.Err{"no string " ++ name}
    case Some{b}:
      pg.unesc(b)

def pg.lit.at(+name: String, m: Maybe<&2, String>) -> pg.R:
  match m:
    case None{}:
      pg.Err{"no string " ++ name}
    case Some{+r}:
      pg.lit.body(name, pg.lit.go(r, pg.lit.kind(r), SNil{}))

# a string constant: `const NAME *= "`, to its closing quote and `;`
def pg.lit(+text: String, +name: String) -> pg.R:
  pg.lit.at(name, pg.find(text, "const " ++ name, True{}, "\""))

# Bend literals ---------------------------------------------------------------

# a scalar a Bend literal can't hold as written (under 32 but \n, past 126)
# heads s
def pg.bad.at(+s: String) -> Bool:
  match s:
    case SNil{}:
      False{}
    case SCon{Chr{+c}, t}:
      Bool.and(Bool.or(U32.is_lt(c, 32), U32.is_gt(c, 126)), Bool.not(U32.is_eq(c, 10)))

# the first such scalar
def pg.bad.go(s: String, bad: Bool) -> Maybe<&2, U32>:
  match s bad:
    case SNil{} _:
      None{}
    case SCon{Chr{c}, t} True{}:
      Some{c}
    case SCon{h, +t} False{}:
      pg.bad.go(t, pg.bad.at(t))

def pg.bad(+s: String) -> Maybe<&2, U32>:
  pg.bad.go(s, pg.bad.at(s))

def pg.esc.one(+c: U32) -> String:
  Bool.pick(String, U32.is_eq(c, 92), "\\\\", Bool.pick(String, U32.is_eq(c, 34), "\\\"",
    Bool.pick(String, U32.is_eq(c, 10), "\\n", pg.ch(c))))

def pg.esc.go(s: String, acc: String) -> String:
  match s:
    case SNil{}:
      acc
    case SCon{Chr{+c}, t}:
      pg.esc.go(t, String.append(String.reverse(pg.esc.one(c)), acc))

def pg.quote(s: String) -> String:
  "\"" ++ String.reverse(pg.esc.go(s, SNil{})) ++ "\""

def pg.esc.fin(+s: String, bad: Maybe<&2, U32>) -> pg.R:
  match bad:
    case Some{c}:
      pg.Err{"a character to escape: U+" ++ U32.show(c)}
    case None{}:
      pg.Ok{s}

# s, if a Bend literal holds every scalar of it as written
def pg.esc(+s: String) -> pg.R:
  pg.esc.fin(s, pg.bad(s))

# The file ------------------------------------------------------------------

def pg.def.text(+name: String, +doc: String, lit: pg.R) -> pg.R:
  match lit:
    case pg.Ok{l}:
      pg.Ok{"# " ++ doc ++ "\ndef " ++ name ++ "() -> String:\n  " ++ pg.quote(l) ++ "\n\n"}
    case pg.Err{w}:
      pg.Err{w}

# one def: its doc, its name, the text as a literal
def pg.def(+name: String, +doc: String, r: pg.R) -> pg.R:
  match r:
    case pg.Ok{t}:
      pg.def.text(name, doc, pg.esc(t))
    case pg.Err{w}:
      pg.Err{w}

# texts as a Bend list literal's items
def pg.blist.go(xs: List<&2, String>, first: Bool, acc: String) -> String:
  match xs:
    case []:
      acc
    case x <> t:
      pg.blist.go(t, False{}, acc ++ Bool.pick(String, first, "", ", ") ++ pg.quote(x))

def pg.list.text(+name: String, +nl: String, +xs: List<&2, String>, r: pg.R) -> pg.R:
  match r:
    case pg.Ok{l}:
      pg.Ok{"def " ++ name ++ "() -> List<&2, String>:\n  [" ++ pg.blist.go(xs, True{}, "") ++ "]\n" ++ nl}
    case pg.Err{w}:
      pg.Err{w}

def pg.list.def(+name: String, +nl: String, m: Maybe<&2, List<&2, String>>) -> pg.R:
  match m:
    case None{}:
      pg.Err{"no words " ++ name}
    case Some{+xs}:
      pg.list.text(name, nl, xs, pg.esc(String.concat(xs)))

# two parts, or the first that failed
def pg.join.two(a: pg.R, b: pg.R) -> pg.R:
  match a b:
    case pg.Ok{x} pg.Ok{y}:
      pg.Ok{x ++ y}
    case pg.Ok{x} pg.Err{w}:
      pg.Err{w}
    case pg.Err{w} _:
      pg.Err{w}

# the parts in order, or the first that failed
def pg.join.go(rs: List<&2, pg.R>, acc: pg.R) -> pg.R:
  match rs:
    case []:
      acc
    case r <> t:
      pg.join.go(t, pg.join.two(acc, r))

def pg.head() -> String:
  "import Base\n\n# Prompts: UniiChat's own, word for word, generated from the pinned UniiChat by\n# bend/tools/PromptsGen.bend (do not edit: the flake's `prompts` check compares).\n# Every def is prefixed `pr.`.\n\n"

def pg.file(prompt: String, +tools: String, +server: String, +names: String) -> pg.R:
  pg.join.go([
    pg.Ok{pg.head()},
    pg.def("pr.master", "the master's prompt, a turn's and a compaction's (prompt.txt)", pg.Ok{pg.strip(prompt)}),
    pg.def("pr.sub.head", "a subagent's part of its prompt (Tools.ts SUB_HEAD)", pg.tpl(tools, "SUB_HEAD")),
    pg.def("pr.view.doc", "the view, for a subagent (Tools.ts VIEW_DOC)", pg.tpl(tools, "VIEW_DOC")),
    pg.def("pr.devices", "the devices, for a subagent (Tools.ts DEVICES)", pg.tpl(tools, "DEVICES")),
    pg.def("pr.devices.none", "no device open (Tools.ts DEVICES_NONE)", pg.lit(tools, "DEVICES_NONE")),
    pg.def("pr.head", "a turn's message's head (Server.ts HEAD)", pg.lit(server, "HEAD")),
    pg.def("pr.goal", "a goal check's system prompt (Server.ts GOAL)", pg.lit(server, "GOAL")),
    pg.def("pr.goal.ask", "before the goal, in a check's message (Server.ts GOAL_ASK)", pg.lit(server, "GOAL_ASK")),
    pg.def("pr.goal.no", "the nudge of a goal not met (Server.ts GOAL_NO)", pg.lit(server, "GOAL_NO")),
    pg.Ok{"# the agents' names, a common adjective and noun (Names.ts)\n"},
    pg.list.def("pr.adjs", "\n", pg.words.of(names, "ADJS")),
    pg.list.def("pr.nouns", "", pg.words.of(names, "NOUNS"))], pg.Ok{""})

def pg.out(r: pg.R) -> IO(Unit):
  match r:
    case pg.Ok{text}:
      IO.write(text)
    case pg.Err{why}:
      IO.die(Unit, 1, "promptsgen: " ++ why)

def pg.read(+dir: String, +f: String) -> IO(String):
  do IO<String>:
    t : String <- S.mu.must(String, "read " ++ f, S.mu.read_file(dir ++ "/" ++ f))
    return pg.nl(t)

def main() -> IO(Unit):
  do IO<Unit>:
    argv : List<String> <- IO.args()
    +dir : String = Maybe.default(&1, String, List.get(&1, String, argv, 1n), ".")
    prompt : String <- pg.read(dir, "prompt.txt")
    tools : String <- pg.read(dir, "Tools.ts")
    server : String <- pg.read(dir, "Server.ts")
    names : String <- pg.read(dir, "Names.ts")
    pg.out(pg.file(prompt, tools, server, names))
