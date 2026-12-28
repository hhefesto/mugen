
import Base
import ./Sys.bend as S
import ./Json.bend as J
import ./Ev.bend as E
import ./Keys.bend as K
import ./Edit.bend as D
import ./Pretty.bend as P
import ./Pic.bend as Pc
import ./Spell.bend as Sp
import ./Store.bend as St
import ./Tail.bend as Ta
import ./Emacs.bend as Em
import ./Clock.bend as C
import ./Ask.bend as Ak

# Screen: mugen on a terminal, full screen. One computation owns the
# terminal: it reads the keys (raw mode), draws the chat, and sends the
# hub (Hub.bend) the lines typed; the hub tells it what to show (sc.Put, as
# it logs) and how it is (sc.State: mugen's work, the messages waiting, the
# status line). Top down: the chat, scrolled with PgUp, PgDn and the wheel
# (Home and End on an empty input: its top and end; M-Up and M-Down: from
# one of mugen's answers to the next, see Answers; C-r and C-s search it, see
# Searching the chat), each tool call one
# block, open (a click folds or opens it, M-o all; a drag selects text and
# copies it, see Selecting); then a rule, what runs (with a spinner and its
# time), the messages waiting for mugen, the status line, and the input
# (Edit.bend) after the lambda, spellchecked (Spell.bend; see The
# spellcheck).
#
# Keys: Enter sends; Shift-, Alt-, Ctrl-Enter or C-j make a new line (so
# does a "\" ending the text); C-s sends the waiting messages now (Hub's
# /now), and with none it searches; C-g stops mugen's turn; Shift-Tab goes
# round the speed (slow, fast: how fast the answer comes; the effort stays);
# M-m switches plan and auto mode; M-e hands the input to an Emacs (emacs
# mode, see Emacs) and takes it back;
# Esc twice, C-c on an empty input or C-d leave. The terminal comes back as it was on every way out, a signal's
# too (Sys.bend mu.raw).
#
# Every def is prefixed `sc.` (a program's defs share one namespace).

def sc.fuel() -> Nat:
  U32.to_nat(4294967295)

def sc.csi() -> String:
  "\u{1B}["

# the alternate screen, no wrap at the margin, the mouse (SGR reports, its
# moves too: the spellcheck's box opens where it points),
# bracketed paste, modifyOtherKeys and kitty's disambiguated keys (each a
# way for Shift-Enter to be told from Enter)
def sc.init() -> String:
  "\u{1B}[?1049h\u{1B}[?7l\u{1B}[?1000h\u{1B}[?1002h\u{1B}[?1003h\u{1B}[?1006h\u{1B}[?2004h\u{1B}[>4;1m\u{1B}[>1u\u{1B}[H\u{1B}[2J"

def sc.back() -> String:
  "\u{1B}[<u\u{1B}[>4;0m\u{1B}[?2004l\u{1B}[?1006l\u{1B}[?1003l\u{1B}[?1002l\u{1B}[?1000l\u{1B}[?7h\u{1B}[?25h\u{1B}[?1049l"

# Types --------------------------------------------------------------------------

# A block of the chat: its id, who ("" mugen's), its kind, text, a tool
# call's result ("" none yet), open (unfolded), whether its tool runs and
# since when; its rows, bottom up, as drawn at width w (0: not yet), and how
# many they are; the local time it was logged at (ms since 1970 on the
# local clock; 0: none shown, see Times) and whether its day shows too
type sc.Blk is Data:
  sc.Blk{id: U32, who: String, kind: String, text: String, res: String, open: Bool, run: Bool, t0: Nat, w: U32, rows: List<&2, String>, n: U32, at: Nat, dt: Bool, tint: String}

# How the hub is: whether mugen works and at what since when; the messages
# waiting for it, and those handed to its running call (each a line);
# the status line (SGR in it); the agents at work; plan mode; the model,
# the effort and the speed
type sc.St is Data:
  sc.St{busy: Bool, what: String, since: Nat, wait: List<&2, String>, sent: List<&2, String>, line: String, agents: List<&2, String>, plan: Bool, model: String, effort: String, speed: String, blind: List<&2, String>}

# what the screen hears: a key (and when, IO.now), an entry to show, the
# hub's state, a tick (5 a second), stdin's end, and the hub leaving (the
# terminal given back, then `done` told); a message taken back from the
# queue; hunspell's answer about the words asked (Spell.bend); the first of
# the log's messages the chat opened with (Since), and older messages read
# from the log for M-Up (Old: the user's, mugen's answers, the agents'
# reports, the oldest first, from message `from` up to `before`); the rest
# of an agent's log, read in the background for its tab (AgRest: the
# agent's, the load's number, the entries; The agent's tab)
type sc.OldM is Data:
  sc.OldM{kind: String, text: String, at: Nat}

type sc.In is Data:
  sc.Key{key: K.ky.Key, at: Nat}
  sc.Keys{keys: List<&2, K.ky.Key>, at: Nat}
  sc.Put{who: String, kind: String, text: String}
  sc.PutAt{who: String, kind: String, text: String, at: Nat}
  sc.State{st: sc.St}
  sc.Tick{}
  sc.Eof{}
  # Server multiplexer only, never keys or drafts on the wire.
  sc.Join{id: Nat, out: Chan(String), count: U32, hello: String}
  sc.Gone{id: Nat}
  sc.Return{id: Nat, text: String}
  sc.Bye{done: Chan(Unit)}
  sc.Back{text: String}
  sc.Spelt{words: List<&2, String>, out: S.mu.Out}
  sc.Since{from: U32}
  # An attached screen (re)joining: its transcript starts over at from.
  sc.Fresh{from: U32}
  sc.Old{before: U32, from: U32, ms: List<&2, sc.OldM>}
  sc.Emacs{ask: Em.em.Ask}
  sc.AgRest{name: String, gen: U32, rs: List<&2, St.st.Root>}

# what never changes: the hub's inbox, our own, home (~ in paths), the
# history's file, the data dir
type sc.Cf is Data:
  sc.Cf{hub: Chan(E.ev.Ev), me: Chan(sc.In), home: String, hfile: String, dir: String}

# where the chat's top row was when last drawn: its block's id (0 none),
# the row's place in that block (from the block's top), and the rows
# scrolled up then. While those are still the rows scrolled up, the view
# is held on that row: what comes below (a block more, a result under its
# call) never moves what is being read.
type sc.An is Data:
  sc.An{id: U32, row: U32, off: U32}

# an entry the agent's tab took while its log's rest was read (sc.ag.step's
# arguments but the agent's name), to be taken again after the rest
type sc.AgE is Data:
  sc.AgE{k: Nat, id: U32, kind: String, text: String, now: Nat, tn: String}

# the agent whose log is loaded for its tab, and the load (The agent's
# tab): its number (an answer of an earlier load is dropped); no agent's;
# an agent's, whole; or an agent's whose tail shows and whose rest is to
# come: the tail's entries (oldest first) and the first id they took, the
# entries the tab took since (newest first). sc.Tr holds it in a list of
# one: a node of its own, a word in sc.S as the name it took the place of
# was (a def or a continuation takes at most 247 words, and sc.S, its
# records and sums unboxed into their fields' words, is at that).
type sc.Ld is Data:
  sc.LdNone{gen: U32}
  sc.LdAll{name: String, gen: U32}
  sc.LdOn{name: String, gen: U32, tail: List<&2, St.st.Root>, tid: U32, since: List<&2, sc.AgE>}

# the chat: its blocks (newest first; the last 400, and before them the
# messages and answers only, sc.keep), the next id, the rows scrolled up
# from its end, the ids of the blocks on its rows as drawn (top down), and
# where its top row was; the agent whose tab shows (none, or its name and
# its log as it is read) and its blocks, its log's (its last bytes', then
# all: The agent's tab) and those since; the first of the log's messages
# the chat has (0: all, or none sent)
type sc.Tr is Data:
  sc.Tr{blks: List<&2, sc.Blk>, next: U32, off: U32, ids: List<&2, U32>, an: sc.An, ag: List<&2, sc.Ld>, abs: List<&2, sc.Blk>, old: U32}

# the terminal: its columns and rows, what to draw (0 nothing, 1 the lines
# under the chat, 2 all), the mouse's reports on, the rows under the chat as
# last drawn
type sc.Tm is Data:
  sc.Tm{w: U32, h: U32, draw: U32, mouse: Bool, low: U32}

# a search of the chat (C-r, C-s; see Searching the chat): whether one is on;
# what it looks for; its match, as the rows from the chat's end to it (1 the
# last, 0 none); which way it looks (up: older); from where (a match is above
# or below ref, those rows counted from the end too); the rows scrolled up
# when it began (C-g goes back there); whether it found nothing; what the last
# search looked for (C-r or C-s on no text takes it again); whether the log
# was asked for older messages to look in
type sc.Fd is Data:
  sc.Fd{on: Bool, q: String, at: U32, up: Bool, ref: U32, off0: U32, fail: Bool, last: String, more: Bool}

# the moment: now (IO.now), the last Esc (0 none), a word for the user
# under the chat, leaving asked, the terminal given back, whose blocks the
# chat shows ("" all, "mugen" its own, else an agent's name), its search,
# and /model's picker (0 off, 1+i open at row i)
type sc.U is Data:
  sc.U{now: Nat, esc: Nat, hint: String, quit: Bool, done: Bool, focus: String, fd: sc.Fd, md: Nat}

# a selection by the mouse: on (the left button is down), moved (dragged),
# where it began and where it is (column, row; from 1), and the chat's rows
# as last drawn (top down, SGR in them), whose text it takes
type sc.Sel is Data:
  sc.Sel{on: Bool, moved: Bool, x0: U32, y0: U32, x1: U32, y1: U32, rows: List<&2, String>, pin: U32}

# a selection's ends in reading order (column, row of each)
type sc.Ends is Data:
  sc.Ends{xa: U32, ya: U32, xb: U32, yb: U32}

# a row cut in three: before the selection, inside, after
type sc.Three is Data:
  sc.Three{a: String, b: String, c: String}

# emacs mode (see Emacs): the Emacs that came (its pid; 0 none), whether it
# writes the input now, the user's own input kept aside meanwhile, the
# text it last sent and its cursor there
type sc.Em is Data:
  sc.Em{pid: U32, on: Bool, own: D.ed.Ed, text: String, at: Nat}

# copy mode (see Copy mode): on; the chat's rows as they were when it
# began (top down, SGR in them) and how many; the first one shown; the
# point (row and column, from 0) and the column C-n and C-p keep; the mark
# (set, its row and column); the mouse's left button held, and the screen
# row it was last at (past the chat's top or bottom, a tick scrolls); the
# ids of the blocks on its rows (top down: where its questions are)
type sc.Cp is Data:
  sc.Cp{on: Bool, rows: List<&2, String>, n: U32, top: U32, py: U32, px: U32, gx: U32, mk: Bool, my: U32, mx: U32, drag: Bool, dy: U32, ids: List<&2, U32>}

type sc.S is Data:
  sc.S{cf: sc.Cf, ed: D.ed.Ed, tr: sc.Tr, tm: sc.Tm, st: sc.St, u: sc.U, z: sc.Sel, k: Sp.sp.Sp, em: sc.Em, cp: sc.Cp}

def sc.idle() -> sc.St:
  sc.St{False{}, "", 0n, [], [], "", [], False{}, "", "", "", []}

def sc.em.none() -> sc.Em:
  sc.Em{0, False{}, D.ed.new([]), "", 0n}

# Fields -------------------------------------------------------------------------

def sc.cf(s: sc.S) -> sc.Cf:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      c

def sc.ed(s: sc.S) -> D.ed.Ed:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      e

def sc.tr(s: sc.S) -> sc.Tr:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      t

def sc.tm(s: sc.S) -> sc.Tm:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      m

def sc.st(s: sc.S) -> sc.St:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      st

def sc.u(s: sc.S) -> sc.U:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      u

def sc.with.ed(s: sc.S, +e2: D.ed.Ed) -> sc.S:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      sc.S{c, e2, t, m, st, u, z, k, em, cp}

def sc.with.tr(s: sc.S, +t2: sc.Tr) -> sc.S:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      sc.S{c, e, t2, m, st, u, z, k, em, cp}

def sc.with.tm(s: sc.S, +m2: sc.Tm) -> sc.S:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      sc.S{c, e, t, m2, st, u, z, k, em, cp}

def sc.with.st(s: sc.S, +st2: sc.St) -> sc.S:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      sc.S{c, e, t, m, st2, u, z, k, em, cp}

def sc.with.u(s: sc.S, +u2: sc.U) -> sc.S:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      sc.S{c, e, t, m, st, u2, z, k, em, cp}

def sc.z(s: sc.S) -> sc.Sel:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      z

def sc.with.z(s: sc.S, +z2: sc.Sel) -> sc.S:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      sc.S{c, e, t, m, st, u, z2, k, em, cp}

# the spellcheck's state (Spell.bend)
def sc.sp(s: sc.S) -> Sp.sp.Sp:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      k

def sc.with.sp(s: sc.S, +k2: Sp.sp.Sp) -> sc.S:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      sc.S{c, e, t, m, st, u, z, k2, em, cp}

# emacs mode's state
def sc.em(s: sc.S) -> sc.Em:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      em

def sc.with.em(s: sc.S, +em2: sc.Em) -> sc.S:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      sc.S{c, e, t, m, st, u, z, k, em2, cp}

# copy mode's state
def sc.cp(s: sc.S) -> sc.Cp:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      cp

def sc.with.cp(s: sc.S, +cp2: sc.Cp) -> sc.S:
  match s:
    case sc.S{c, e, t, m, st, u, z, k, em, cp}:
      sc.S{c, e, t, m, st, u, z, k, em, cp2}

def sc.em.pid(m: sc.Em) -> U32:
  match m:
    case sc.Em{p, o, w, t, a}:
      p

def sc.em.on(m: sc.Em) -> Bool:
  match m:
    case sc.Em{p, o, w, t, a}:
      o

def sc.em.own(m: sc.Em) -> D.ed.Ed:
  match m:
    case sc.Em{p, o, w, t, a}:
      w

def sc.em.text(m: sc.Em) -> String:
  match m:
    case sc.Em{p, o, w, t, a}:
      t

def sc.em.at(m: sc.Em) -> Nat:
  match m:
    case sc.Em{p, o, w, t, a}:
      a

# whether an Emacs writes the input now
def sc.emacs(+s: sc.S) -> Bool:
  sc.em.on(sc.em(s))

def sc.sel.none(+rows: List<&2, String>) -> sc.Sel:
  sc.Sel{False{}, False{}, 0, 0, 0, 0, rows, 0}

def sc.sel.on(z: sc.Sel) -> Bool:
  match z:
    case sc.Sel{on, mv, x0, y0, x1, y1, rs, pn}:
      on

def sc.sel.moved(z: sc.Sel) -> Bool:
  match z:
    case sc.Sel{on, mv, x0, y0, x1, y1, rs, pn}:
      mv

def sc.sel.rows(z: sc.Sel) -> List<&2, String>:
  match z:
    case sc.Sel{on, mv, x0, y0, x1, y1, rs, pn}:
      rs

# the selection's ends in reading order: the first's column and row, the
# last's (a drag up or left swaps them)
def sc.sel.ends(z: sc.Sel) -> sc.Ends:
  match z:
    case sc.Sel{on, mv, +x0, +y0, +x1, +y1, rs, pn}:
      +back = Bool.or(U32.is_lt(y1, y0), Bool.and(U32.is_eq(y1, y0), U32.is_lt(x1, x0)))
      sc.Ends{Bool.pick(U32, back, x1, x0), Bool.pick(U32, back, y1, y0), Bool.pick(U32, back, x0, x1), Bool.pick(U32, back, y0, y1)}

# a press: a selection begins where it is
def sc.sel.press(z: sc.Sel, +x: U32, +y: U32) -> sc.Sel:
  match z:
    case sc.Sel{on, mv, x0, y0, x1, y1, rs, pn}:
      sc.Sel{True{}, False{}, x, y, x, y, rs, pn}

# a drag: the selection reaches where the mouse is
def sc.sel.drag(z: sc.Sel, +x: U32, +y: U32) -> sc.Sel:
  match z:
    case sc.Sel{on, mv, x0, y0, x1, y1, rs, pn}:
      sc.Sel{on, True{}, x0, y0, x, y, rs, pn}

# the chat's rows and the prompt pinned on top (0 none), as drawn now
def sc.sel.with.drawn(z: sc.Sel, +rows: List<&2, String>, +pin: U32) -> sc.Sel:
  match z:
    case sc.Sel{on, mv, x0, y0, x1, y1, rs, pn}:
      sc.Sel{on, mv, x0, y0, x1, y1, rows, pin}

def sc.sel.pin(z: sc.Sel) -> U32:
  match z:
    case sc.Sel{on, mv, x0, y0, x1, y1, rs, pn}:
      pn

# the selection over, what is drawn kept
def sc.sel.off(z: sc.Sel) -> sc.Sel:
  match z:
    case sc.Sel{on, mv, x0, y0, x1, y1, rs, pn}:
      sc.Sel{False{}, False{}, 0, 0, 0, 0, rs, pn}

def sc.cf.hub(c: sc.Cf) -> Chan(E.ev.Ev):
  match c:
    case sc.Cf{h, m, ho, hf, dr}:
      h

def sc.cf.me(c: sc.Cf) -> Chan(sc.In):
  match c:
    case sc.Cf{h, m, ho, hf, dr}:
      m

def sc.cf.home(c: sc.Cf) -> String:
  match c:
    case sc.Cf{h, m, ho, hf, dr}:
      ho

def sc.cf.hfile(c: sc.Cf) -> String:
  match c:
    case sc.Cf{h, m, ho, hf, dr}:
      hf

def sc.cf.dir(c: sc.Cf) -> String:
  match c:
    case sc.Cf{h, m, ho, hf, dr}:
      dr

def sc.hub(+s: sc.S) -> Chan(E.ev.Ev):
  sc.cf.hub(sc.cf(s))

def sc.home(+s: sc.S) -> String:
  sc.cf.home(sc.cf(s))

def sc.dir(+s: sc.S) -> String:
  sc.cf.dir(sc.cf(s))

def sc.tr.blks(t: sc.Tr) -> List<&2, sc.Blk>:
  match t:
    case sc.Tr{b, n, o, i, a, g, x, d}:
      b

def sc.tr.next(t: sc.Tr) -> U32:
  match t:
    case sc.Tr{b, n, o, i, a, g, x, d}:
      n

def sc.tr.off(t: sc.Tr) -> U32:
  match t:
    case sc.Tr{b, n, o, i, a, g, x, d}:
      o

def sc.tr.ids(t: sc.Tr) -> List<&2, U32>:
  match t:
    case sc.Tr{b, n, o, i, a, g, x, d}:
      i

def sc.tr.an(t: sc.Tr) -> sc.An:
  match t:
    case sc.Tr{b, n, o, i, a, g, x, d}:
      a

def sc.tr.abs(t: sc.Tr) -> List<&2, sc.Blk>:
  match t:
    case sc.Tr{b, n, o, i, a, g, x, d}:
      x

def sc.tr.old(t: sc.Tr) -> U32:
  match t:
    case sc.Tr{b, n, o, i, a, g, x, d}:
      d

def sc.tr.with.old(t: sc.Tr, +d2: U32) -> sc.Tr:
  match t:
    case sc.Tr{b, n, o, i, a, g, x, d}:
      sc.Tr{b, n, o, i, a, g, x, d2}

# the loaded agent's blocks
def sc.tr.with.abs(t: sc.Tr, +x2: List<&2, sc.Blk>) -> sc.Tr:
  match t:
    case sc.Tr{b, n, o, i, a, g, x, d}:
      sc.Tr{b, n, o, i, a, g, x2, d}

# the next id, past k taken
def sc.tr.took(t: sc.Tr, +k: U32) -> sc.Tr:
  match t:
    case sc.Tr{b, n, o, i, a, g, x, d}:
      sc.Tr{b, (n + k : U32), o, i, a, g, x, d}

def sc.ld.of(g: List<&2, sc.Ld>) -> sc.Ld:
  match g:
    case []:
      sc.LdNone{0}
    case l <> rest:
      l

# the agent whose tab's log is loaded, and the load
def sc.tr.ld(t: sc.Tr) -> sc.Ld:
  match t:
    case sc.Tr{b, n, o, i, a, g, x, d}:
      sc.ld.of(g)

# (the list of one that holds it)
def sc.tr.lds(t: sc.Tr) -> List<&2, sc.Ld>:
  match t:
    case sc.Tr{b, n, o, i, a, g, x, d}:
      g

def sc.tr.with.ld(t: sc.Tr, +g2: sc.Ld) -> sc.Tr:
  match t:
    case sc.Tr{b, n, o, i, a, g, x, d}:
      sc.Tr{b, n, o, i, a, [g2], x, d}

def sc.ld.name(l: sc.Ld) -> String:
  match l:
    case sc.LdNone{g}:
      ""
    case sc.LdAll{m, g}:
      m
    case sc.LdOn{m, g, t, i, s}:
      m

def sc.ld.gen(l: sc.Ld) -> U32:
  match l:
    case sc.LdNone{g}:
      g
    case sc.LdAll{m, g}:
      g
    case sc.LdOn{m, g, t, i, s}:
      g

# whether a rest is to come
def sc.ld.pend(l: sc.Ld) -> Bool:
  match l:
    case sc.LdOn{m, g, t, i, s}:
      True{}
    case _:
      False{}

def sc.ld.tail(l: sc.Ld) -> List<&2, St.st.Root>:
  match l:
    case sc.LdOn{m, g, t, i, s}:
      t
    case _:
      []

def sc.ld.tid(l: sc.Ld) -> U32:
  match l:
    case sc.LdOn{m, g, t, i, s}:
      i
    case _:
      0

def sc.ld.since(l: sc.Ld) -> List<&2, sc.AgE>:
  match l:
    case sc.LdOn{m, g, t, i, s}:
      s
    case _:
      []

# the load's rest in: the agent's log loaded whole (its number kept: the
# next is past it)
def sc.ld.done(+l: sc.Ld) -> sc.Ld:
  sc.LdAll{sc.ld.name(l), sc.ld.gen(l)}

# no agent's log loaded (the number kept)
def sc.ld.drop(l: sc.Ld) -> sc.Ld:
  sc.LdNone{sc.ld.gen(l)}

# the agent whose tab's log is loaded ("" none)
def sc.tr.ag(+t: sc.Tr) -> String:
  sc.ld.name(sc.tr.ld(t))

def sc.an.id(a: sc.An) -> U32:
  match a:
    case sc.An{i, r, o}:
      i

def sc.an.row(a: sc.An) -> U32:
  match a:
    case sc.An{i, r, o}:
      r

def sc.an.off(a: sc.An) -> U32:
  match a:
    case sc.An{i, r, o}:
      o

# a block more at the end, while scrolled up (o > 0): the rows scrolled up
# grow by its k rows, and so do those the top row was drawn at
def sc.an.bump(a: sc.An, +o: U32, +k: U32) -> sc.An:
  match a:
    case sc.An{i, r, +ao}:
      sc.An{i, r, Bool.pick(U32, U32.is_eq(o, 0), ao, (ao + k : U32))}

def sc.blks(+s: sc.S) -> List<&2, sc.Blk>:
  sc.tr.blks(sc.tr(s))

def sc.off(+s: sc.S) -> U32:
  sc.tr.off(sc.tr(s))

def sc.with.blks(+s: sc.S, +bs: List<&2, sc.Blk>) -> sc.S:
  +t = sc.tr(s)
  sc.with.tr(s, sc.Tr{bs, sc.tr.next(t), sc.tr.off(t), sc.tr.ids(t), sc.tr.an(t), sc.tr.lds(t), sc.tr.abs(t), sc.tr.old(t)})

def sc.with.off(+s: sc.S, +o: U32) -> sc.S:
  +t = sc.tr(s)
  sc.with.tr(s, sc.Tr{sc.tr.blks(t), sc.tr.next(t), o, sc.tr.ids(t), sc.tr.an(t), sc.tr.lds(t), sc.tr.abs(t), sc.tr.old(t)})

def sc.u.focus(u: sc.U) -> String:
  match u:
    case sc.U{n, e, h, q, d, f, g, m}:
      f

def sc.focus(+s: sc.S) -> String:
  sc.u.focus(sc.u(s))

def sc.u.fd(u: sc.U) -> sc.Fd:
  match u:
    case sc.U{n, e, h, q, d, f, g, m}:
      g

def sc.fd(+s: sc.S) -> sc.Fd:
  sc.u.fd(sc.u(s))

def sc.u.md(u: sc.U) -> Nat:
  match u:
    case sc.U{n, e, h, q, d, f, g, m}:
      m

def sc.md(+s: sc.S) -> Nat:
  sc.u.md(sc.u(s))

def sc.fd.none() -> sc.Fd:
  sc.Fd{False{}, "", 0, True{}, 0, 0, False{}, "", False{}}

def sc.fd.on(f: sc.Fd) -> Bool:
  match f:
    case sc.Fd{on, q, at, up, ref, off0, fail, last, more}:
      on

def sc.fd.q(f: sc.Fd) -> String:
  match f:
    case sc.Fd{on, q, at, up, ref, off0, fail, last, more}:
      q

def sc.fd.at(f: sc.Fd) -> U32:
  match f:
    case sc.Fd{on, q, at, up, ref, off0, fail, last, more}:
      at

def sc.fd.up(f: sc.Fd) -> Bool:
  match f:
    case sc.Fd{on, q, at, up, ref, off0, fail, last, more}:
      up

def sc.fd.ref(f: sc.Fd) -> U32:
  match f:
    case sc.Fd{on, q, at, up, ref, off0, fail, last, more}:
      ref

def sc.fd.off0(f: sc.Fd) -> U32:
  match f:
    case sc.Fd{on, q, at, up, ref, off0, fail, last, more}:
      off0

def sc.fd.fail(f: sc.Fd) -> Bool:
  match f:
    case sc.Fd{on, q, at, up, ref, off0, fail, last, more}:
      fail

def sc.fd.last(f: sc.Fd) -> String:
  match f:
    case sc.Fd{on, q, at, up, ref, off0, fail, last, more}:
      last

def sc.fd.more(f: sc.Fd) -> Bool:
  match f:
    case sc.Fd{on, q, at, up, ref, off0, fail, last, more}:
      more

# whether the chat shows the loaded agent's tab (its whole log)
def sc.ag.on(+s: sc.S) -> Bool:
  +f = sc.focus(s)
  Bool.and(Bool.not(Bool.or(String.is_empty(f), String.eq(f, "mugen"))), String.eq(f, sc.tr.ag(sc.tr(s))))

# the blocks the chat shows: the loaded agent's on its tab, else the chat's
def sc.vw(+s: sc.S) -> List<&2, sc.Blk>:
  +t = sc.tr(s)
  Bool.pick(List<&2, sc.Blk>, sc.ag.on(s), sc.tr.abs(t), sc.tr.blks(t))

def sc.with.vw.go(on: Bool, +s: sc.S, +bs: List<&2, sc.Blk>) -> sc.S:
  match on:
    case True{}:
      +t = sc.tr(s)
      sc.with.tr(s, sc.tr.with.abs(t, bs))
    case False{}:
      sc.with.blks(s, bs)

def sc.with.vw(+s: sc.S, +bs: List<&2, sc.Blk>) -> sc.S:
  sc.with.vw.go(sc.ag.on(s), s, bs)

def sc.tm.w(t: sc.Tm) -> U32:
  match t:
    case sc.Tm{w, h, d, m, l}:
      w

def sc.tm.h(t: sc.Tm) -> U32:
  match t:
    case sc.Tm{w, h, d, m, l}:
      h

def sc.tm.draw(t: sc.Tm) -> U32:
  match t:
    case sc.Tm{w, h, d, m, l}:
      d

def sc.tm.mouse(t: sc.Tm) -> Bool:
  match t:
    case sc.Tm{w, h, d, m, l}:
      m

def sc.tm.low(t: sc.Tm) -> U32:
  match t:
    case sc.Tm{w, h, d, m, l}:
      l

def sc.w(+s: sc.S) -> U32:
  sc.tm.w(sc.tm(s))

def sc.h(+s: sc.S) -> U32:
  sc.tm.h(sc.tm(s))

# what to draw, at least k
def sc.tm.dirty(t: sc.Tm, +k: U32) -> sc.Tm:
  match t:
    case sc.Tm{w, h, d, m, l}:
      sc.Tm{w, h, U32.max(d, k), m, l}

def sc.dirty(+s: sc.S, +k: U32) -> sc.S:
  sc.with.tm(s, sc.tm.dirty(sc.tm(s), k))

def sc.u.now(u: sc.U) -> Nat:
  match u:
    case sc.U{n, e, h, q, d, f, g, m}:
      n

def sc.u.esc(u: sc.U) -> Nat:
  match u:
    case sc.U{n, e, h, q, d, f, g, m}:
      e

def sc.u.hint(u: sc.U) -> String:
  match u:
    case sc.U{n, e, h, q, d, f, g, m}:
      h

def sc.u.quit(u: sc.U) -> Bool:
  match u:
    case sc.U{n, e, h, q, d, f, g, m}:
      q

def sc.u.done(u: sc.U) -> Bool:
  match u:
    case sc.U{n, e, h, q, d, f, g, m}:
      d

def sc.now(+s: sc.S) -> Nat:
  sc.u.now(sc.u(s))

def sc.hint(+s: sc.S) -> String:
  sc.u.hint(sc.u(s))

def sc.with.fd(+s: sc.S, +f2: sc.Fd) -> sc.S:
  +u = sc.u(s)
  sc.with.u(s, sc.U{sc.u.now(u), sc.u.esc(u), sc.u.hint(u), sc.u.quit(u), sc.u.done(u), sc.u.focus(u), f2, sc.u.md(u)})

def sc.with.md(+s: sc.S, +m2: Nat) -> sc.S:
  +u = sc.u(s)
  sc.with.u(s, sc.U{sc.u.now(u), sc.u.esc(u), sc.u.hint(u), sc.u.quit(u), sc.u.done(u), sc.u.focus(u), sc.u.fd(u), m2})

def sc.with.now(+s: sc.S, +n2: Nat) -> sc.S:
  +u = sc.u(s)
  sc.with.u(s, sc.U{n2, sc.u.esc(u), sc.u.hint(u), sc.u.quit(u), sc.u.done(u), sc.u.focus(u), sc.u.fd(u), sc.u.md(u)})

def sc.with.esc(+s: sc.S, +e2: Nat) -> sc.S:
  +u = sc.u(s)
  sc.with.u(s, sc.U{sc.u.now(u), e2, sc.u.hint(u), sc.u.quit(u), sc.u.done(u), sc.u.focus(u), sc.u.fd(u), sc.u.md(u)})

def sc.with.hint(+s: sc.S, +h2: String) -> sc.S:
  +u = sc.u(s)
  sc.with.u(s, sc.U{sc.u.now(u), sc.u.esc(u), h2, sc.u.quit(u), sc.u.done(u), sc.u.focus(u), sc.u.fd(u), sc.u.md(u)})

def sc.with.quit(+s: sc.S) -> sc.S:
  +u = sc.u(s)
  sc.with.u(s, sc.U{sc.u.now(u), sc.u.esc(u), sc.u.hint(u), True{}, sc.u.done(u), sc.u.focus(u), sc.u.fd(u), sc.u.md(u)})

def sc.with.done(+s: sc.S) -> sc.S:
  +u = sc.u(s)
  sc.with.u(s, sc.U{sc.u.now(u), sc.u.esc(u), sc.u.hint(u), sc.u.quit(u), True{}, sc.u.focus(u), sc.u.fd(u), sc.u.md(u)})

# Views ----------------------------------------------------------------------------
#
# The chat shows every block (focus "": all), or mugen's own ("mugen"), or
# one agent's (its name). Once agents work, tabs follow the status line:
# all, mugen, each agent at work (and the one in view); a click on one, or
# M-Left / M-Right, switches to it, at the chat's end.

def sc.blk.who(b: sc.Blk) -> String:
  match b:
    case sc.Blk{i, who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      who

def sc.shows(+focus: String, +who: String) -> Bool:
  Bool.or(String.is_empty(focus), String.eq(Bool.pick(String, String.is_empty(who), "mugen", who), focus))

# whether the chat shows the first block
def sc.shows.head(bs: List<&2, sc.Blk>, +focus: String) -> Bool:
  match bs:
    case []:
      True{}
    case +b <> rest:
      sc.shows(focus, sc.blk.who(b))

def sc.has(xs: List<&2, String>, +x: String) -> Bool:
  match xs:
    case []:
      False{}
    case +y <> rest:
      Bool.or(String.eq(x, y), sc.has(rest, x))

def sc.tab.of(+focus: String) -> String:
  Bool.pick(String, String.is_empty(focus), "all", focus)

# the tabs: none while no agent works and the chat shows all, or mugen's own
def sc.tabs(+ags: List<&2, String>, +focus: String) -> List<&2, String>:
  +mine = Bool.or(String.is_empty(focus), String.eq(focus, "mugen"))
  +extra = Bool.pick(List<&2, String>, Bool.or(mine, sc.has(ags, focus)), [], [focus])
  +all = List.concat(&2, String, [["all", "mugen"], ags, extra])
  Bool.pick(List<&2, String>, Bool.and(List.is_empty(&2, String, ags), List.is_empty(&2, String, extra)), Bool.pick(List<&2, String>, String.is_empty(focus), [], all), all)

# Blind agents (fresh ones: they see nothing of the chat) show in a colour
# of their own, magenta where a subagent is cyan: their name on their
# blocks, their report, their tab (the user, 12-10: "I also want blind
# agents to show differently to regular subagents (a different color could
# do)"). The hub names them (sc.St's blind); an agent's tab of an earlier
# run, its log's first note ("fresh subagent").
def sc.blind.sgr() -> String:
  "35"

def sc.tint.of(+blind: Bool) -> String:
  Bool.pick(String, blind, sc.blind.sgr(), "")

def sc.line.go(s: String, +acc: String) -> String:
  match s:
    case SNil{}:
      String.reverse(acc)
    case SCon{Chr{10}, t}:
      String.reverse(acc)
    case SCon{c, t}:
      sc.line.go(t, SCon{c, acc})

# the agent a report names on its first line, "[Name]" ("" none)
def sc.work.name(+text: String) -> String:
  +l = sc.line.go(text, "")
  +n = String.length(l)
  Bool.pick(String, Bool.and(Nat.is_gt(n, 2n), Bool.and(String.starts_with(l, "["), String.ends_with(l, "]"))), String.drop(String.take(l, Nat.sub(n, 1n)), 1n), "")

# whose a block is, for its colour: a report's agent, else its own
def sc.tint.name(work: Bool, +who: String, +text: String) -> String:
  match work:
    case True{}:
      sc.work.name(text)
    case False{}:
      who

def sc.st.blind(t: sc.St) -> List<&2, String>:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      bl

def sc.st.with.blind(t: sc.St, +bl2: List<&2, String>) -> sc.St:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl2}

# a blind agent's first note ("fresh subagent ...") names it blind at once,
# before the hub's next state does
def sc.blind.add(new: Bool, +s: sc.S, +who: String) -> sc.S:
  match new:
    case True{}:
      +st = sc.st(s)
      sc.with.st(s, sc.st.with.blind(st, who <> sc.st.blind(st)))
    case False{}:
      s

def sc.blind.learn(+s: sc.S, +who: String, +kind: String, +text: String) -> sc.S:
  +new = Bool.and(Bool.and(String.eq(kind, "note"), String.starts_with(text, "fresh subagent")), Bool.and(Bool.not(String.is_empty(who)), Bool.not(sc.has(sc.st.blind(sc.st(s)), who))))
  sc.blind.add(new, s, who)

# the colour of a block's agent ("" a subagent's cyan, or none)
def sc.tint(+s: sc.S, +who: String, +kind: String, +text: String) -> String:
  +name = sc.tint.name(String.eq(kind, "work"), who, text)
  sc.tint.of(Bool.and(Bool.not(String.is_empty(name)), sc.has(sc.st.blind(sc.st(s)), name)))

# an agent's tab read from its log: blind if the hub says so, or if its
# first note does (an agent of an earlier run)
def sc.tint.log(+s: sc.S, +name: String, rs: List<&2, St.st.Root>) -> String:
  match rs:
    case []:
      sc.tint(s, name, "", "")
    case +r <> rest:
      sc.tint.of(Bool.or(sc.has(sc.st.blind(sc.st(s)), name), Bool.and(String.eq(St.st.root.kind(r), "note"), String.starts_with(St.st.root.text(r), "fresh subagent"))))

# a tab: the one shown reversed, the others dim; a blind agent's in its colour
def sc.tab.paint(+t: String, +on: Bool, +ags: List<&2, String>, +bl: List<&2, String>) -> String:
  +dot = Bool.pick(String, sc.has(ags, t), " \u{25cf}", "")
  +c = Bool.pick(String, sc.has(bl, t), ";" ++ sc.blind.sgr(), "")
  Bool.pick(String, on, P.pp.paint("1;7" ++ c, " " ++ t ++ dot ++ " "), P.pp.paint("2" ++ c, " " ++ t ++ dot ++ " "))

def sc.tabs.paint(ts: List<&2, String>, +focus: String, +ags: List<&2, String>, +bl: List<&2, String>) -> String:
  match ts:
    case []:
      ""
    case +t <> rest:
      sc.tab.paint(t, String.eq(t, sc.tab.of(focus)), ags, bl) ++ sc.tabs.paint(rest, focus, ags, bl)

# a tab's width on the screen
def sc.tab.w(+t: String, +ags: List<&2, String>) -> U32:
  (U32.from_nat(String.length(t)) + Bool.pick(U32, sc.has(ags, t), 4, 2) : U32)

# the tab at column x (from 0, past the status line): "" none
def sc.tab.at(ts: List<&2, String>, +x: U32, +ags: List<&2, String>) -> Maybe<&2, String>:
  match ts:
    case []:
      None{}
    case +t <> rest:
      +tw = sc.tab.w(t, ags)
      Bool.pick(Maybe<&2, String>, U32.is_lt(x, tw), Some{t}, sc.tab.at(rest, (x - tw : U32), ags))

def sc.tab.index(ts: List<&2, String>, +t: String, +i: Nat) -> Nat:
  match ts:
    case []:
      0n
    case +y <> rest:
      Bool.pick(Nat, String.eq(y, t), i, sc.tab.index(rest, t, Nat.add(i, 1n)))

# the chat on tab t, at its end
def sc.with.focus(+s: sc.S, +t: String) -> sc.S:
  +u = sc.u(s)
  +f = Bool.pick(String, String.eq(t, "all"), "", t)
  sc.dirty(sc.with.off(sc.with.u(s, sc.U{sc.u.now(u), sc.u.esc(u), "", sc.u.quit(u), sc.u.done(u), f, sc.u.fd(u), sc.u.md(u)}), 0), 2)

def sc.st.busy(t: sc.St) -> Bool:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      b

def sc.st.what(t: sc.St) -> String:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      w

def sc.st.since(t: sc.St) -> Nat:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      si

def sc.st.wait(t: sc.St) -> List<&2, String>:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      wa

def sc.st.sent(t: sc.St) -> List<&2, String>:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      se

def sc.st.line(t: sc.St) -> String:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      l

def sc.st.agents(t: sc.St) -> List<&2, String>:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      a

# whether mugen is in plan mode (Hub's /plan), else auto
def sc.st.plan(t: sc.St) -> Bool:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      pl

def sc.st.with.plan(t: sc.St, +p2: Bool) -> sc.St:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      sc.St{b, w, si, wa, se, l, a, p2, mo, ef, sd, bl}

def sc.st.model(t: sc.St) -> String:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      mo

# the chat's effort (Hub's /effort)
def sc.st.effort(t: sc.St) -> String:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      ef

def sc.st.with.effort(t: sc.St, +e2: String) -> sc.St:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      sc.St{b, w, si, wa, se, l, a, pl, mo, e2, sd, bl}

# the chat's speed (Hub's /speed): what Shift-Tab goes round
def sc.st.speed(t: sc.St) -> String:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      sd

def sc.st.with.speed(t: sc.St, +s2: String) -> sc.St:
  match t:
    case sc.St{b, w, si, wa, se, l, a, pl, mo, ef, sd, bl}:
      sc.St{b, w, si, wa, se, l, a, pl, mo, ef, s2, bl}

# Blocks -------------------------------------------------------------------------

def sc.blk.id(b: sc.Blk) -> U32:
  match b:
    case sc.Blk{i, w, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      i

def sc.blk.n(b: sc.Blk) -> U32:
  match b:
    case sc.Blk{i, w, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      n

def sc.blk.rows(b: sc.Blk) -> List<&2, String>:
  match b:
    case sc.Blk{i, w, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      rs

# Times ---------------------------------------------------------------------------
#
# The user's messages and mugen's answers in mugen's own chat (not an
# agent's) carry the local time they were logged at (sc.PutAt, sc.OldM: ms
# since 1970 on the local clock), shown dim at the right end of the blank
# row over the block, so a time costs no row: "21:40", and with its day
# when the stamped block before it is of another day, or there is none
# (dt): "Fri Nov 27 \u{b7} 21:40". A block with no time (at 0) shows none.

# whether a block of who's of this kind shows its time
def sc.stampable(+who: String, +kind: String) -> Bool:
  Bool.and(String.is_empty(who), Bool.or(String.eq(kind, "user"), String.eq(kind, "mugen")))

# a time's local day, plus 1 (0: no time)
def sc.stamp.day(+at: Nat) -> Nat:
  Bool.pick(Nat, Nat.is_eq(at, 0n), 0n, Nat.add(Nat.div(at, C.ck.day()), 1n))

def sc.stamp.hm(+at: Nat) -> String:
  String.take(C.ck.clock(at, False{}), 5n)

# its day: Fri Nov 27 (1970-01-01 was a Thursday)
def sc.stamp.date(+at: Nat) -> String:
  +day = Nat.div(at, C.ck.day())
  +civ = C.ck.civil(U32.from_nat(day))
  +wd = Maybe.default(&2, String, List.get(&2, String, ["Thu", "Fri", "Sat", "Sun", "Mon", "Tue", "Wed"], Nat.mod(day, 7n)), "")
  +mo = Maybe.default(&2, String, List.get(&2, String, ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"], Nat.sub(C.ck.field(civ, 5n, 2n), 1n)), "")
  wd ++ " " ++ mo ++ " " ++ Nat.show(C.ck.field(civ, 8n, 2n))

def sc.stamp.text(dt: Bool, +at: Nat) -> String:
  match dt:
    case False{}:
      sc.stamp.hm(at)
    case True{}:
      sc.stamp.date(at) ++ " \u{b7} " ++ sc.stamp.hm(at)

# its row: right-aligned, a column from the edge, dim (none on a screen too
# narrow for it)
def sc.stamp.row(+tx: String, +w: U32) -> String:
  +n = (P.pp.width(tx) + 1 : U32)
  Bool.pick(String, U32.is_lt(w, (n + 2 : U32)), "", P.pp.spaces((w - n : U32)) ++ P.pp.paint("2", tx))

# the block's rows (top down), its time on the first (its blank row)
def sc.stamp.head(rs: List<&2, String>, +row: String) -> List<&2, String>:
  match rs:
    case []:
      []
    case r <> rest:
      row <> rest

def sc.stamp.rows(on: Bool, rs: List<&2, String>, +dt: Bool, +at: Nat, +w: U32) -> List<&2, String>:
  match on:
    case True{}:
      sc.stamp.head(rs, sc.stamp.row(sc.stamp.text(dt, at), w))
    case False{}:
      rs

# whether a time shows its day: at's against the day (plus 1) of the stamped
# block before it (0: none)
def sc.stamp.dt(+at: Nat, +prev: Nat) -> Bool:
  Bool.or(Nat.is_eq(prev, 0n), Bool.not(Nat.is_eq(prev, sc.stamp.day(at))))

# its rows drawn anew at width w (bottom up)
def sc.blk.draw(b: sc.Blk, +w: U32, +home: String) -> sc.Blk:
  match b:
    case sc.Blk{i, +who, +k, +t, +r, +o, +ru, t0, bw, rs, n, +at, +dt, +tn}:
      +rows = List.reverse(&2, String, sc.stamp.rows(Nat.is_gt(at, 0n), P.pp.block.tn(k, who, tn, t, r, o, ru, w, home), dt, at, w))
      sc.Blk{i, who, k, t, r, o, ru, t0, w, rows, U32.from_nat(List.length(&2, String, rows)), at, dt, tn}

# its time's day, plus 1 (0: none)
def sc.blk.day(b: sc.Blk) -> Nat:
  match b:
    case sc.Blk{i, who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      sc.stamp.day(at)

# the day (plus 1) of the newest stamped block (d: the one looked at's)
def sc.stamp.prev(bs: List<&2, sc.Blk>, d: Nat) -> Nat:
  match bs d:
    case _ 1n+k:
      1n+k
    case Nil{} 0n:
      0n
    case b <> rest 0n:
      sc.stamp.prev(rest, sc.blk.day(b))

# whether a block at the chat's end shows its time's day (none: no time)
def sc.stamp.dt.at(on: Bool, +at: Nat, bs: List<&2, sc.Blk>) -> Bool:
  match on:
    case True{}:
      sc.stamp.dt(at, sc.stamp.prev(bs, 0n))
    case False{}:
      False{}

# its day shown or not, drawn anew
def sc.blk.with.dt(b: sc.Blk, +dt2: Bool, +w: U32, +home: String) -> sc.Blk:
  match b:
    case sc.Blk{i, who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      sc.blk.draw(sc.Blk{i, who, k, t, r, o, ru, t0, 0, [], 0, at, dt2, tn}, w, home)

def sc.blks.day(bs: List<&2, sc.Blk>) -> Nat:
  match bs:
    case []:
      0n
    case b <> rest:
      sc.blk.day(b)

# blocks oldest first: the first stamped one's day shown again against d,
# the day (plus 1) of a stamped block now before it (v: the head's day)
def sc.restamp(bs: List<&2, sc.Blk>, v: Nat, +d: Nat, +w: U32, +home: String) -> List<&2, sc.Blk>:
  match bs v:
    case Nil{} _:
      []
    case b <> +rest 0n:
      b <> sc.restamp(rest, sc.blks.day(rest), d, w, home)
    case b <> rest 1n+k:
      sc.blk.with.dt(b, Bool.not(Nat.is_eq(1n+k, d)), w, home) <> rest

def sc.blk.w(b: sc.Blk) -> U32:
  match b:
    case sc.Blk{i, who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      bw

def sc.blk.redraw(same: Bool, +b: sc.Blk, +w: U32, +home: String) -> sc.Blk:
  match same:
    case True{}:
      b
    case False{}:
      sc.blk.draw(b, w, home)

# drawn at w, unless it already is
def sc.blk.fresh(+b: sc.Blk, +w: U32, +home: String) -> sc.Blk:
  sc.blk.redraw(U32.is_eq(sc.blk.w(b), w), b, w, home)

def sc.blk.new(+id: U32, +who: String, +kind: String, +text: String, +run: Bool, +now: Nat, +w: U32, +home: String) -> sc.Blk:
  sc.blk.draw(sc.Blk{id, who, kind, text, "", True{}, run, now, 0, [], 0, 0n, False{}, ""}, w, home)

# the same, with its time (at, 0 none) and whether its day shows
def sc.blk.new.at(+id: U32, +who: String, +kind: String, +text: String, +run: Bool, +now: Nat, +w: U32, +home: String, +at: Nat, +dt: Bool, +tn: String) -> sc.Blk:
  sc.blk.draw(sc.Blk{id, who, kind, text, "", True{}, run, now, 0, [], 0, at, dt, tn}, w, home)

def sc.blk.toggle(b: sc.Blk, +w: U32, +home: String) -> sc.Blk:
  match b:
    case sc.Blk{i, who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      sc.blk.draw(sc.Blk{i, who, k, t, r, Bool.not(o), ru, t0, 0, [], 0, at, dt, tn}, w, home)

def sc.blk.foldable(b: sc.Blk) -> Bool:
  match b:
    case sc.Blk{i, who, +k, +t, +r, o, ru, t0, bw, rs, n, at, dt, tn}:
      P.pp.foldable(k, t, r)

def sc.blk.is.open(b: sc.Blk) -> Bool:
  match b:
    case sc.Blk{i, who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      o

def sc.blk.opened(b: sc.Blk, +o2: Bool, +w: U32, +home: String) -> sc.Blk:
  match b:
    case sc.Blk{i, who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      sc.blk.draw(sc.Blk{i, who, k, t, r, o2, ru, t0, 0, [], 0, at, dt, tn}, w, home)

def sc.blk.set.go(change: Bool, +b: sc.Blk, +o2: Bool, +w: U32, +home: String) -> sc.Blk:
  match change:
    case True{}:
      sc.blk.opened(b, o2, w, home)
    case False{}:
      b

def sc.blk.set.open(+b: sc.Blk, +o2: Bool, +w: U32, +home: String) -> sc.Blk:
  sc.blk.set.go(Bool.and(sc.blk.foldable(b), Bool.xor(sc.blk.is.open(b), o2)), b, o2, w, home)

# a tool call waiting on its result: who's, and (if text is not "") this one
def sc.blk.waits(b: sc.Blk, +who: String, +text: String) -> Bool:
  match b:
    case sc.Blk{i, +w, +k, +t, +r, o, ru, t0, bw, rs, n, at, dt, tn}:
      Bool.and(Bool.and(String.eq(k, "tool"), String.is_empty(r)), Bool.and(String.eq(w, who), Bool.or(String.is_empty(text), String.eq(t, text))))

# its result in (or, res empty, its run over), drawn anew
def sc.blk.result(b: sc.Blk, +res: String, +w: U32, +home: String) -> sc.Blk:
  match b:
    case sc.Blk{i, who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      sc.blk.draw(sc.Blk{i, who, k, t, res, o, False{}, t0, 0, [], 0, at, dt, tn}, w, home)

def sc.attach.more(m: Maybe<&2, List<&2, sc.Blk>>, +b: sc.Blk) -> Maybe<&2, List<&2, sc.Blk>>:
  match m:
    case Some{+bs}:
      Some{b <> bs}
    case None{}:
      None{}

def sc.attach.v(bs: List<&2, sc.Blk>, +who: String, +text: String) -> Bool:
  match bs:
    case []:
      False{}
    case +b <> rest:
      sc.blk.waits(b, who, text)

# the newest block that waits (sc.blk.waits), its result set; None if none
# does (hit: the head waits)
def sc.attach(bs: List<&2, sc.Blk>, hit: Bool, +who: String, +text: String, +res: String, +w: U32, +home: String) -> Maybe<&2, List<&2, sc.Blk>>:
  match bs hit:
    case Nil{} _:
      None{}
    case +b <> +rest True{}:
      Some{sc.blk.result(b, res, w, home) <> rest}
    case +b <> +rest False{}:
      sc.attach.more(sc.attach(rest, sc.attach.v(rest, who, text), who, text, res, w, home), b)

def sc.blk.runs(b: sc.Blk) -> Bool:
  match b:
    case sc.Blk{i, +who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      Bool.and(ru, String.is_empty(who))

# the newest running call of mugen's: its text and since when
def sc.running(bs: List<&2, sc.Blk>) -> Maybe<&2, sc.Blk>:
  match bs:
    case []:
      None{}
    case +b <> rest:
      Bool.pick(Maybe<&2, sc.Blk>, sc.blk.runs(b), Some{b}, sc.running(rest))

def sc.toggle.v(bs: List<&2, sc.Blk>, +id: U32) -> Bool:
  match bs:
    case []:
      False{}
    case +b <> rest:
      U32.is_eq(sc.blk.id(b), id)

# the block of this id opened or folded (hit: the head is it)
def sc.toggle(bs: List<&2, sc.Blk>, hit: Bool, +id: U32, +w: U32, +home: String) -> List<&2, sc.Blk>:
  match bs hit:
    case Nil{} _:
      []
    case b <> +rest True{}:
      sc.blk.toggle(b, w, home) <> rest
    case +b <> +rest False{}:
      b <> sc.toggle(rest, sc.toggle.v(rest, id), id, w, home)

def sc.blk.closed(b: sc.Blk) -> Bool:
  match b:
    case sc.Blk{i, who, +k, +t, +r, o, ru, t0, bw, rs, n, at, dt, tn}:
      Bool.and(P.pp.foldable(k, t, r), Bool.not(o))

def sc.any.closed(bs: List<&2, sc.Blk>) -> Bool:
  match bs:
    case []:
      False{}
    case +b <> rest:
      Bool.or(sc.blk.closed(b), sc.any.closed(rest))

def sc.open.all(bs: List<&2, sc.Blk>, +o: Bool, +w: U32, +home: String) -> List<&2, sc.Blk>:
  match bs:
    case []:
      []
    case b <> rest:
      sc.blk.set.open(b, o, w, home) <> sc.open.all(rest, o, w, home)

# Drawing ------------------------------------------------------------------------
#
# The chat's rows are its blocks' rows, from the newest up: as many as the
# rows scrolled up plus the room there is, of which the top ones show. The
# blocks drawn on the way are kept drawn (a resize draws them anew as they
# are reached); off is held to what there is.

type sc.G is Data:
  sc.G{bs: List<&2, sc.Blk>, rows: List<&2, String>, ids: List<&2, U32>, k: U32}

def sc.g.bs(g: sc.G) -> List<&2, sc.Blk>:
  match g:
    case sc.G{b, r, i, k}:
      b

def sc.g.rows(g: sc.G) -> List<&2, String>:
  match g:
    case sc.G{b, r, i, k}:
      r

def sc.g.ids(g: sc.G) -> List<&2, U32>:
  match g:
    case sc.G{b, r, i, k}:
      i

def sc.g.k(g: sc.G) -> U32:
  match g:
    case sc.G{b, r, i, k}:
      k

def sc.g.with.bs(g: sc.G, +bs: List<&2, sc.Blk>) -> sc.G:
  match g:
    case sc.G{b, r, i, k}:
      sc.G{bs, r, i, k}

# a block's rows (bottom up) onto the rows (top down), while more are needed
def sc.take.rows(rs: List<&2, String>, more: Bool, +id: U32, +need: U32, +k: U32, +rows: List<&2, String>, +ids: List<&2, U32>) -> sc.G:
  match rs more:
    case r <> +rest True{}:
      +k2 = (k + 1 : U32)
      sc.take.rows(rest, U32.is_lt(k2, need), id, need, k2, r <> rows, id <> ids)
    case _ _:
      sc.G{[], rows, ids, k}

def sc.gather(bs: List<&2, sc.Blk>, more: Bool, show: Bool, +need: U32, +k: U32, +rows: List<&2, String>, +ids: List<&2, U32>, +w: U32, +home: String, +focus: String) -> sc.G:
  match bs more show:
    case b <> +rest True{} True{}:
      +b2 = sc.blk.fresh(b, w, home)
      +g = sc.take.rows(sc.blk.rows(b2), U32.is_lt(k, need), sc.blk.id(b2), need, k, rows, ids)
      +g2 = sc.gather(rest, U32.is_lt(sc.g.k(g), need), sc.shows.head(rest, focus), need, sc.g.k(g), sc.g.rows(g), sc.g.ids(g), w, home, focus)
      sc.g.with.bs(g2, b2 <> sc.g.bs(g2))
    case b <> +rest True{} False{}:
      +g2 = sc.gather(rest, True{}, sc.shows.head(rest, focus), need, k, rows, ids, w, home, focus)
      sc.g.with.bs(g2, b <> sc.g.bs(g2))
    case +b <> +rest False{} _:
      sc.G{b <> rest, rows, ids, k}
    case _ _ _:
      sc.G{[], rows, ids, k}

def sc.at(+r: U32) -> String:
  "\u{1B}[" ++ U32.show(r) ++ ";1H\u{1B}[2K"

# rows from screen row r down, n of them (the missing ones empty)
def sc.paint.rows(n: Nat, rs: List<&2, String>, +r: U32) -> List<&2, String>:
  match n rs:
    case 0n _:
      []
    case 1n+f Nil{}:
      sc.at(r) <> sc.paint.rows(f, [], (r + 1 : U32))
    case 1n+f x <> rest:
      (sc.at(r) ++ x) <> sc.paint.rows(f, rest, (r + 1 : U32))

def sc.rule(+w: U32, +off: U32) -> String:
  +say = "\u{2193} " ++ U32.show(off) ++ " rows below \u{b7} M-> or End follows"
  Bool.pick(String, U32.is_eq(off, 0), P.pp.paint("2", String.repeat("\u{2500}", U32.to_nat(w))),
    P.pp.paint("2", "\u{2500}\u{2500} ") ++ P.pp.paint("33", say) ++ P.pp.paint("2", " " ++ String.repeat("\u{2500}", U32.to_nat((w - U32.min(w, (P.pp.width(say) + 4 : U32)) : U32)))))

def sc.frames() -> List<&2, String>:
  ["\u{280b}", "\u{2819}", "\u{2839}", "\u{2838}", "\u{283c}", "\u{2834}", "\u{2826}", "\u{2827}", "\u{2807}", "\u{280f}"]

def sc.spin(+now: Nat) -> String:
  Maybe.default(&2, String, List.get(&2, String, sc.frames(), Nat.mod(Nat.div(now, 100n), 10n)), "*")

def sc.two(+n: Nat) -> String:
  Bool.pick(String, Nat.is_lt(n, 10n), "0", "") ++ Nat.show(n)

# a time, as 12s, 3m 05s, 1h 02m
def sc.ago(+ms: Nat) -> String:
  +t = Nat.div(ms, 1000n)
  Bool.pick(String, Nat.is_lt(t, 60n), Nat.show(t) ++ "s",
    Bool.pick(String, Nat.is_lt(t, 3600n), Nat.show(Nat.div(t, 60n)) ++ "m " ++ sc.two(Nat.mod(t, 60n)) ++ "s",
      Nat.show(Nat.div(t, 3600n)) ++ "h " ++ sc.two(Nat.mod(Nat.div(t, 60n), 60n)) ++ "m"))

def sc.blk.text(b: sc.Blk) -> String:
  match b:
    case sc.Blk{i, who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      t

def sc.blk.t0(b: sc.Blk) -> Nat:
  match b:
    case sc.Blk{i, who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      t0

def sc.tool.now(m: Maybe<&2, sc.Blk>, +now: Nat, +home: String) -> String:
  match m:
    case Some{+b}:
      +name = P.pp.tool.name(sc.blk.text(b))
      " \u{b7} " ++ P.pp.paint("33", "\u{25b8} " ++ name) ++ " " ++ sc.ago(Nat.sub(now, sc.blk.t0(b))) ++ "  " ++ P.pp.paint("2", P.pp.clean(P.pp.summary(name, P.pp.tool.input(sc.blk.text(b)), home)))
    case None{}:
      ""

# what runs: mugen's turn and its time, its tool running, the agents at work
def sc.act(+s: sc.S) -> List<&2, String>:
  +st = sc.st(s)
  +run = sc.running(sc.blks(s))
  +ags = sc.st.agents(st)
  +busy = sc.st.busy(st)
  +now = sc.now(s)
  +what = Bool.pick(String, busy, sc.st.what(st) ++ " \u{b7} " ++ sc.ago(Nat.sub(now, sc.st.since(st))), "")
  +agents = Bool.pick(String, List.is_empty(&2, String, ags), "", Bool.pick(String, busy, " \u{b7} ", "") ++ String.join(ags, ", ") ++ " at work")
  Bool.pick(List<&2, String>, Bool.and(Bool.and(Bool.not(busy), List.is_empty(&2, String, ags)), Maybe.is_none(&2, sc.Blk, run)), [],
    [P.pp.sgr.cut(P.pp.paint("1;33", sc.spin(now)) ++ " " ++ what ++ agents ++ sc.tool.now(run, now, sc.home(s)), sc.w(s))])

def sc.first(+xs: List<&2, String>) -> String:
  P.pp.fit(P.pp.clean(Maybe.default(&2, String, List.get(&2, String, xs, 0n), "")), 48)

def sc.more(+xs: List<&2, String>) -> String:
  +n = List.length(&2, String, xs)
  Bool.pick(String, Nat.is_le(n, 1n), "", " +" ++ Nat.show(Nat.sub(n, 1n)) ++ " more")

# the messages waiting for mugen, and those its call has
def sc.queue(+s: sc.S) -> List<&2, String>:
  +st = sc.st(s)
  +wa = sc.st.wait(st)
  +se = sc.st.sent(st)
  +w = sc.w(s)
  List.append(&2, String,
    Bool.pick(List<&2, String>, List.is_empty(&2, String, wa), [],
      [P.pp.sgr.cut(P.pp.paint("33", "\u{29d7} " ++ Nat.show(List.length(&2, String, wa)) ++ " waiting: ") ++ "\u{ab}" ++ sc.first(wa) ++ "\u{bb}" ++ sc.more(wa) ++ P.pp.paint("2", " \u{b7} Up edits \u{b7} C-s sends now"), w)]),
    Bool.pick(List<&2, String>, List.is_empty(&2, String, se), [],
      [P.pp.sgr.cut(P.pp.paint("36", "\u{2192} handed to mugen: ") ++ "\u{ab}" ++ sc.first(se) ++ "\u{bb}" ++ sc.more(se) ++ P.pp.paint("2", " \u{b7} read after its running tool \u{b7} C-s cuts the tool"), w)]))

def sc.find.row(m: Maybe<&2, String>) -> List<&2, String>:
  match m:
    case Some{q}:
      [P.pp.paint("33", "history search: ") ++ q ++ P.pp.paint("2", "  (M-r older \u{b7} C-g back)")]
    case None{}:
      []

# the line of a search of the chat, under it
# (older: the log has messages older than the chat's, which C-r reads)
def sc.fd.row(+f: sc.Fd, +w: U32, +older: Bool) -> String:
  +more = sc.fd.more(f)
  +fail = Bool.pick(String, Bool.and(older, sc.fd.up(f)), "not in the chat (C-r reads 50 older answers of the log): ", "failing search: ")
  +tag = Bool.pick(String, more, "reading older messages for: ", Bool.pick(String, sc.fd.fail(f), fail, Bool.pick(String, sc.fd.up(f), "search back: ", "search: ")))
  P.pp.sgr.cut(P.pp.paint("33", tag) ++ sc.fd.q(f) ++ P.pp.paint("2", "  (C-r older \u{b7} C-s newer \u{b7} Enter stays \u{b7} C-g back)"), w)

def sc.placeholder() -> String:
  "Enter sends \u{b7} Alt-Enter: a new line \u{b7} C-s sends waiting now \u{b7} C-g stops mugen \u{b7} Esc Esc leaves"

# while an Emacs writes the input (emacs mode), and has nothing yet
def sc.em.placeholder() -> String:
  "emacs mode: what you write in Emacs shows here, C-c C-c there sends it \u{b7} M-e takes the input back"

# The spellcheck's box as laid out: its rows (none: no box), its column and
# row on the screen (from 1), its width
type sc.Bx is Data:
  sc.Bx{rows: List<&2, String>, x: U32, y: U32, w: U32}

def sc.bx.none() -> sc.Bx:
  sc.Bx{[], 0, 0, 0}

def sc.bx.rows(b: sc.Bx) -> List<&2, String>:
  match b:
    case sc.Bx{r, x, y, w}:
      r

def sc.bx.x(b: sc.Bx) -> U32:
  match b:
    case sc.Bx{r, x, y, w}:
      x

def sc.bx.y(b: sc.Bx) -> U32:
  match b:
    case sc.Bx{r, x, y, w}:
      y

def sc.bx.w(b: sc.Bx) -> U32:
  match b:
    case sc.Bx{r, x, y, w}:
      w

def sc.bx.n(+b: sc.Bx) -> U32:
  U32.from_nat(List.length(&2, String, sc.bx.rows(b)))

# what it is drawn as, to tell a box moved or gone (its place and rows)
def sc.bx.key(+b: sc.Bx) -> String:
  U32.show(sc.bx.x(b)) ++ ";" ++ U32.show(sc.bx.y(b)) ++ ";" ++ String.join(sc.bx.rows(b), "|")

def sc.bx.paint(rs: List<&2, String>, +x: U32, +y: U32) -> String:
  match rs:
    case []:
      ""
    case +r <> rest:
      "\u{1B}[" ++ U32.show(y) ++ ";" ++ U32.show(x) ++ "H" ++ r ++ sc.bx.paint(rest, x, (y + 1 : U32))

# drawn over what is on the screen
def sc.bx.out(+b: sc.Bx) -> String:
  sc.bx.paint(sc.bx.rows(b), sc.bx.x(b), sc.bx.y(b))

# whether column x, row y is on it
def sc.bx.on(+b: sc.Bx, +x: U32, +y: U32) -> Bool:
  +bx = sc.bx.x(b)
  +by = sc.bx.y(b)
  Bool.and(Bool.and(U32.is_gt(by, 0), Bool.and(U32.is_ge(y, by), U32.is_lt(y, (by + sc.bx.n(b) : U32)))), Bool.and(U32.is_ge(x, bx), U32.is_lt(x, (bx + sc.bx.w(b) : U32))))

# The input as the spellcheck sees it: the bad words, the one the keys fix
# (the mouse's, else the cursor's), the box over it (if open), the rows as
# laid out (plain) and where each starts in the text, the first row shown,
# how many show, and the screen row (from 1) of the first shown
type sc.Sl is Data:
  sc.Sl{fs: List<&2, Sp.sp.F>, tgt: Maybe<&2, Sp.sp.F>, box: sc.Bx, rows: List<&2, String>, sts: List<&2, Nat>, top: U32, n: U32, y0: U32}

def sc.sl.fs(l: sc.Sl) -> List<&2, Sp.sp.F>:
  match l:
    case sc.Sl{f, g, b, r, st, t, n, y}:
      f

def sc.sl.tgt(l: sc.Sl) -> Maybe<&2, Sp.sp.F>:
  match l:
    case sc.Sl{f, g, b, r, st, t, n, y}:
      g

def sc.sl.box(l: sc.Sl) -> sc.Bx:
  match l:
    case sc.Sl{f, g, b, r, st, t, n, y}:
      b

def sc.sl.rows(l: sc.Sl) -> List<&2, String>:
  match l:
    case sc.Sl{f, g, b, r, st, t, n, y}:
      r

def sc.sl.sts(l: sc.Sl) -> List<&2, Nat>:
  match l:
    case sc.Sl{f, g, b, r, st, t, n, y}:
      st

def sc.sl.top(l: sc.Sl) -> U32:
  match l:
    case sc.Sl{f, g, b, r, st, t, n, y}:
      t

def sc.sl.n(l: sc.Sl) -> U32:
  match l:
    case sc.Sl{f, g, b, r, st, t, n, y}:
      n

def sc.sl.y0(l: sc.Sl) -> U32:
  match l:
    case sc.Sl{f, g, b, r, st, t, n, y}:
      y

# The lines under the chat, top down, where the cursor is among them, the
# status line's row among them, and the spellcheck's view of the input
type sc.Low is Data:
  sc.Low{rows: List<&2, String>, row: U32, col: U32, stat: U32, sl: sc.Sl}

def sc.low.rows(l: sc.Low) -> List<&2, String>:
  match l:
    case sc.Low{r, y, x, st, sl}:
      r

def sc.low.row(l: sc.Low) -> U32:
  match l:
    case sc.Low{r, y, x, st, sl}:
      y

def sc.low.col(l: sc.Low) -> U32:
  match l:
    case sc.Low{r, y, x, st, sl}:
      x

# the status line's row among them
def sc.low.stat(l: sc.Low) -> U32:
  match l:
    case sc.Low{r, y, x, st, sl}:
      st

def sc.low.sl(l: sc.Low) -> sc.Sl:
  match l:
    case sc.Low{r, y, x, st, sl}:
      sl

def sc.low.box(+l: sc.Low) -> sc.Bx:
  sc.sl.box(sc.low.sl(l))

# the input's bad words (none while the spellcheck is off)
def sc.flags.go(on: Bool, +s: sc.S) -> List<&2, Sp.sp.F>:
  match on:
    case False{}:
      []
    case True{}:
      +e = sc.ed(s)
      Sp.sp.flag(Sp.sp.words(D.ed.text(e), String.length(D.ed.pre(e))), Sp.sp.bad(sc.sp(s)))

# (none while an Emacs writes the input: it has its own)
def sc.flags(+s: sc.S) -> List<&2, Sp.sp.F>:
  sc.flags.go(Bool.and(Sp.sp.on(sc.sp(s)), Bool.not(sc.emacs(s))), s)

# the box for the word the keys fix, over it, if it shows (open, and its
# row among those shown); w the screen's width
def sc.box.at(m: Maybe<&2, Sp.sp.F>, +open: Bool, +rows: List<&2, String>, +sts: List<&2, Nat>, +top: U32, +n: U32, +y0: U32, +w: U32) -> sc.Bx:
  match m:
    case None{}:
      sc.bx.none()
    case Some{+f}:
      +p = Sp.sp.place(rows, sts, Sp.sp.f.at(f), 0)
      +r = Sp.sp.pt.row(p)
      +vis = Bool.and(open, Bool.and(U32.is_ge(r, top), U32.is_lt(r, (top + n : U32))))
      +wy = (y0 + (r - U32.min(r, top) : U32) : U32)
      +brows = Sp.sp.box.rows(f)
      +nb = U32.from_nat(List.length(&2, String, brows))
      +bw = Sp.sp.box.width(f)
      +by = Bool.pick(U32, U32.is_gt(wy, nb), (wy - nb : U32), 1)
      +wx = (Sp.sp.pt.col(p) + 3 : U32)
      +bx = U32.max(1, U32.min(wx, ((w - U32.min(w, bw) : U32) + 1 : U32)))
      Bool.pick(sc.Bx, vis, sc.Bx{brows, bx, by, bw}, sc.bx.none())

# the status line: the hub's (mugen's name till it comes), then the tabs
def sc.status.base(+s: sc.S) -> String:
  +line = sc.st.line(sc.st(s))
  Bool.pick(String, String.is_empty(line), P.pp.paint("1;35", "\u{7121}\u{9650} mugen"), line)

def sc.status(+s: sc.S) -> String:
  +ags = sc.st.agents(sc.st(s))
  +ts = sc.tabs(ags, sc.focus(s))
  sc.status.base(s) ++ Bool.pick(String, sc.emacs(s), P.pp.paint("2", " \u{b7} ") ++ P.pp.paint("1;36", "\u{270e} emacs"), "")
    ++ Bool.pick(String, List.is_empty(&2, String, ts), "", P.pp.paint("2", " \u{b7} ") ++ sc.tabs.paint(ts, sc.focus(s), ags, sc.st.blind(sc.st(s))))

# the input's first row starts with a lambda, or a pencil while an Emacs
# writes it
def sc.glyph(on: Bool) -> String:
  match on:
    case True{}:
      P.pp.paint("1;36", "\u{270e}")
    case False{}:
      P.pp.paint("1;35", "\u{3bb}")

def sc.prompt(rs: List<&2, String>, +first: Bool, +g: String) -> List<&2, String>:
  match rs:
    case []:
      []
    case r <> rest:
      (Bool.pick(String, first, g ++ " ", "  ") ++ r) <> sc.prompt(rest, False{}, g)

# the input's mask (Spell.bend: 1 a bad word) with the region in it (2, 3), while the mark is set
def sc.rg.mask(r: Maybe<&2, D.ed.Rg>, +m: String) -> String:
  match r:
    case Some{D.ed.Rg{+a, +b}}:
      Sp.sp.mask.rg(m, a, b, 0n)
    case None{}:
      m

def sc.md.row(+m: Em.em.Md, +cur: String, +here: Bool, +i: Nat, +w: U32) -> String:
  +id = Em.em.md.id(m)
  +pad = P.pp.spaces((19 - U32.min(18, U32.from_nat(String.length(id))) : U32))
  +chk = Bool.pick(String, String.eq(id, cur), P.pp.paint("1;32", " \u{2713}"), "")
  +lead = Bool.pick(String, here, P.pp.paint("1;36", " \u{25b8} "), "   ")
  +num = P.pp.paint("2", Nat.show(Nat.add(i, 1n)) ++ ". ")
  +nm = Bool.pick(String, here, P.pp.paint("1;36", id), P.pp.paint("36", id))
  +ds = Bool.pick(String, here, Em.em.md.desc(m), P.pp.paint("2", Em.em.md.desc(m)))
  P.pp.sgr.cut(lead ++ num ++ nm ++ pad ++ ds ++ chk, w)

def sc.md.rows(ms: List<&2, Em.em.Md>, +cur: String, +sel: Nat, +i: Nat, +w: U32) -> List<&2, String>:
  match ms:
    case []:
      []
    case +m <> rest:
      sc.md.row(m, cur, Nat.is_eq(i, sel), i, w) <> sc.md.rows(rest, cur, sel, Nat.add(i, 1n), w)

# extract the compactor model from the status line (after "summaries on ",
# skipping any SGR escape codes, up to ESC or space)
def sc.sgr.skip(s: String, esc: Bool) -> String:
  match s esc:
    case SNil{} _:
      ""
    case SCon{Chr{27}, t} False{}:
      sc.sgr.skip(t, True{})
    case SCon{Chr{109}, t} True{}:
      sc.sgr.skip(t, False{})
    case SCon{c, t} True{}:
      sc.sgr.skip(t, True{})
    case SCon{c, t} False{}:
      SCon{c, t}

def sc.comp.take(s: String, +acc: String) -> String:
  match s:
    case SNil{}:
      String.reverse(acc)
    case SCon{Chr{27}, t}:
      String.reverse(acc)
    case SCon{Chr{32}, t}:
      String.reverse(acc)
    case SCon{c, t}:
      sc.comp.take(t, SCon{c, acc})

def sc.comp.find.go(s: String, hit: Bool) -> String:
  match s hit:
    case SNil{} _:
      ""
    case SCon{c, t} True{}:
      sc.comp.take(sc.sgr.skip(String.drop(t, 12n), False{}), "")
    case SCon{c, +t} False{}:
      sc.comp.find.go(t, String.starts_with(t, "summaries on "))

def sc.comp.find(+s: String) -> String:
  sc.comp.find.go(s, String.starts_with(s, "summaries on "))

def sc.st.compactor(+st: sc.St) -> String:
  sc.comp.find(sc.st.line(st))

def sc.md.is.comp(+s: sc.S) -> Bool:
  Nat.is_ge(sc.md(s), 100n)

def sc.md.list(comp: Bool) -> List<&2, Em.em.Md>:
  match comp:
    case True{}:
      Em.em.compactors()
    case False{}:
      Em.em.models()

def sc.md.base(comp: Bool) -> Nat:
  match comp:
    case True{}:
      100n
    case False{}:
      1n

def sc.md.menu.of(comp: Bool, +s: sc.S, +w: U32) -> List<&2, String>:
  match comp:
    case True{}:
      +head = P.pp.sgr.cut(P.pp.paint("1;35", " Choose a summary model") ++ P.pp.paint("2", "  (\u{2191}/\u{2193} or 1-8 \u{b7} Enter picks \u{b7} Esc cancels \u{b7} cross-platform)"), w)
      head <> sc.md.rows(Em.em.compactors(), sc.st.compactor(sc.st(s)), Nat.sub(sc.md(s), 100n), 0n, w)
    case False{}:
      +head = P.pp.sgr.cut(P.pp.paint("1;35", " Choose a model") ++ P.pp.paint("2", "  (\u{2191}/\u{2193} or 1-9 \u{b7} Enter picks \u{b7} Esc cancels \u{b7} /compactor sets summaries)"), w)
      head <> sc.md.rows(Em.em.models(), sc.st.model(sc.st(s)), Nat.sub(sc.md(s), 1n), 0n, w)

def sc.md.menu(+s: sc.S, +w: U32) -> List<&2, String>:
  sc.md.menu.of(sc.md.is.comp(s), s, w)

def sc.info.rows(md: Bool, +s: sc.S, +w: U32, +hint: String, +fd: sc.Fd, +e: D.ed.Ed) -> List<&2, String>:
  match md:
    case True{}:
      sc.md.menu(s, w)
    case False{}:
      Bool.pick(List<&2, String>, sc.fd.on(fd), [sc.fd.row(fd, w, U32.is_gt(sc.tr.old(sc.tr(s)), 0))],
        Bool.pick(List<&2, String>, Bool.not(String.is_empty(hint)), [P.pp.sgr.cut(P.pp.paint("2", hint), w)], sc.find.row(D.ed.find(e))))

def sc.low(+s: sc.S) -> sc.Low:
  +w = sc.w(s)
  +e = sc.ed(s)
  +lay = D.ed.lay(e, (w - 2 : U32))
  +max = U32.max(1, U32.div(sc.h(s), 3))
  +cy = D.ed.lay.row(lay)
  +top = Bool.pick(U32, U32.is_lt(cy, max), 0, ((cy - max : U32) + 1 : U32))
  +text = D.ed.text(e)
  +lrows = D.ed.lay.rows(lay)
  +fs = sc.flags(s)
  +painted = Sp.sp.paint(lrows, text, sc.rg.mask(D.ed.region(e), Sp.sp.mask(fs, 0n, String.length(text))))
  +shown = List.take(&2, String, List.drop(&2, String, painted, U32.to_nat(top)), U32.to_nat(max))
  +hint = sc.hint(s)
  +fd = sc.fd(s)
  +info = sc.info.rows(Nat.is_gt(sc.md(s), 0n), s, w, hint, fd, e)
  +empty = D.ed.is.empty(e)
  +input = Bool.pick(List<&2, String>, empty, [P.pp.paint("2", P.pp.fit(Bool.pick(String, sc.emacs(s), sc.em.placeholder(), sc.placeholder()), (w - 2 : U32)))], shown)
  +head = List.concat(&2, String, [[sc.rule(w, sc.off(s))], sc.act(s), sc.queue(s), info, [P.pp.sgr.cut(sc.status(s), w)]])
  +nh = U32.from_nat(List.length(&2, String, head))
  +rows = List.append(&2, String, head, sc.prompt(input, True{}, sc.glyph(sc.emacs(s))))
  +nl = U32.from_nat(List.length(&2, String, rows))
  +h = sc.h(s)
  +y0 = (Bool.pick(U32, U32.is_gt(h, nl), (h - nl : U32), 0) + (nh + 1 : U32) : U32)
  +nsh = U32.from_nat(List.length(&2, String, shown))
  +sp = sc.sp(s)
  +tgt = Sp.sp.target(fs, String.length(D.ed.pre(e)), Sp.sp.mx(sp))
  +open = Bool.and(Bool.not(Nat.is_eq(Sp.sp.key.of(tgt), Sp.sp.shut(sp))), Maybe.is_none(&2, String, D.ed.find(e)))
  +sts = Sp.sp.starts(lrows, text, 0n)
  +box = sc.box.at(tgt, open, lrows, sts, top, nsh, y0, w)
  sc.Low{rows, (nh + (cy - top : U32) : U32), (D.ed.lay.col(lay) + 2 : U32), (nh - 1 : U32), sc.Sl{fs, tgt, box, lrows, sts, top, nsh, y0}}

# Selecting -----------------------------------------------------------------------
#
# The left button dragged over the chat selects its text: the rows show it
# reversed, and letting go copies it (to X's clipboard by xclip, and to
# tmux's buffers, which tmux hands the terminal as OSC 52). A press let go
# where it was is a click. Shift-drag is the terminal's own selection.

def sc.ends.xa(e: sc.Ends) -> U32:
  match e:
    case sc.Ends{xa, ya, xb, yb}:
      xa

def sc.ends.ya(e: sc.Ends) -> U32:
  match e:
    case sc.Ends{xa, ya, xb, yb}:
      ya

def sc.ends.xb(e: sc.Ends) -> U32:
  match e:
    case sc.Ends{xa, ya, xb, yb}:
      xb

def sc.ends.yb(e: sc.Ends) -> U32:
  match e:
    case sc.Ends{xa, ya, xb, yb}:
      yb

# a row's text cut where the selection meets it: before, inside, after.
# Row y of the ends takes columns from xa on its first row, to xb on its
# last, all between.
def sc.cut(+r: String, +y: U32, +e: sc.Ends) -> sc.Three:
  +p = P.pp.clean(r)
  +from = Bool.pick(U32, U32.is_eq(y, sc.ends.ya(e)), sc.ends.xa(e), 1)
  +to = Bool.pick(U32, U32.is_eq(y, sc.ends.yb(e)), sc.ends.xb(e), 65535)
  +a = P.pp.take(p, (from - 1 : U32))
  +b = P.pp.take(P.pp.snd(a), (to - U32.min(to, (from - 1 : U32)) : U32))
  sc.Three{P.pp.fst(a), P.pp.fst(b), P.pp.snd(b)}

def sc.three.a(t: sc.Three) -> String:
  match t:
    case sc.Three{a, b, c}:
      a

def sc.three.b(t: sc.Three) -> String:
  match t:
    case sc.Three{a, b, c}:
      b

def sc.three.c(t: sc.Three) -> String:
  match t:
    case sc.Three{a, b, c}:
      c

# whether row y is selected: 1 yes, 0 no
def sc.in.k(+y: U32, +e: sc.Ends) -> Nat:
  Bool.pick(Nat, Bool.and(U32.is_ge(y, sc.ends.ya(e)), U32.is_le(y, sc.ends.yb(e))), 1n, 0n)

def sc.hl.one(k: Nat, +r: String, +y: U32, +e: sc.Ends) -> String:
  match k:
    case 0n:
      r
    case _:
      +t = sc.cut(r, y, e)
      sc.three.a(t) ++ "\u{1B}[7m" ++ sc.three.b(t) ++ "\u{1B}[27m" ++ sc.three.c(t)

# the rows (top down, from row y), the selected ones reversed
def sc.hl.rows(rs: List<&2, String>, +y: U32, +e: sc.Ends) -> List<&2, String>:
  match rs:
    case []:
      []
    case r <> rest:
      sc.hl.one(sc.in.k(y, e), r, y, e) <> sc.hl.rows(rest, (y + 1 : U32), e)

# A copy is the text as it is, not as the screen wraps it (2026-11-12, the
# user: "I want the non-wrapped copy (the true one in disk) to be handed"):
# a row a line wrapped onto (Pretty.bend's mark at its start, after its
# prefix) joins the row before with no newline, its prefix left out.

# a row's wrap: 0 none (a line of its own), 1 it goes on the row before
# after a space, 2 with nothing between; and the columns before the mark
type sc.Wr is Data:
  sc.Wr{k: Nat, pw: U32}

def sc.wr.k(w: sc.Wr) -> Nat:
  match w:
    case sc.Wr{k, pw}:
      k

def sc.wr.pw(w: sc.Wr) -> U32:
  match w:
    case sc.Wr{k, pw}:
      pw

def sc.wrap.go(s: String, +acc: String) -> sc.Wr:
  match s:
    case SNil{}:
      sc.Wr{0n, 0}
    case SCon{Chr{27}, SCon{Chr{91}, SCon{Chr{50}, SCon{Chr{50}, SCon{Chr{109}, t}}}}}:
      sc.Wr{1n, P.pp.vis(String.reverse(acc))}
    case SCon{Chr{27}, SCon{Chr{91}, SCon{Chr{50}, SCon{Chr{51}, SCon{Chr{109}, t}}}}}:
      sc.Wr{2n, P.pp.vis(String.reverse(acc))}
    case SCon{+c, +t}:
      sc.wrap.go(t, SCon{c, acc})

# a row's text cut where the selection meets it, from column lo at least
# (a wrapped row's prefix left out)
def sc.cut.lo(+r: String, +y: U32, +e: sc.Ends, +lo: U32) -> sc.Three:
  +p = P.pp.clean(r)
  +from = U32.max(lo, Bool.pick(U32, U32.is_eq(y, sc.ends.ya(e)), sc.ends.xa(e), 1))
  +to = Bool.pick(U32, U32.is_eq(y, sc.ends.yb(e)), sc.ends.xb(e), 65535)
  +a = P.pp.take(p, (from - 1 : U32))
  +b = P.pp.take(P.pp.snd(a), (to - U32.min(to, (from - 1 : U32)) : U32))
  sc.Three{P.pp.fst(a), P.pp.fst(b), P.pp.snd(b)}

# a selected row's piece: its text and its wrap
type sc.Pc is Data:
  sc.Pc{text: String, k: Nat}

def sc.take.one(k: Nat, +r: String, +y: U32, +e: sc.Ends, +acc: List<&2, sc.Pc>) -> List<&2, sc.Pc>:
  match k:
    case 0n:
      acc
    case _:
      +w = sc.wrap.go(r, "")
      sc.Pc{sc.three.b(sc.cut.lo(r, y, e, (sc.wr.pw(w) + 1 : U32))), sc.wr.k(w)} <> acc

# the selected text of the rows (top down, from row y), its pieces reversed
def sc.take.sel(rs: List<&2, String>, +y: U32, +e: sc.Ends, +acc: List<&2, sc.Pc>) -> List<&2, sc.Pc>:
  match rs:
    case []:
      acc
    case r <> rest:
      sc.take.sel(rest, (y + 1 : U32), e, sc.take.one(sc.in.k(y, e), r, y, e, acc))

def sc.pc.next.k(ps: List<&2, sc.Pc>) -> Nat:
  match ps:
    case []:
      0n
    case sc.Pc{t, k} <> rest:
      k

# the pieces joined: a newline before a row of its own, a space before a row
# a prose line wrapped onto, nothing before one code was cut onto; each
# piece less its trailing spaces, but one the next goes on from with nothing
# between (code's spaces are its own)
def sc.join.pcs(ps: List<&2, sc.Pc>, +first: Bool) -> String:
  match ps:
    case []:
      ""
    case sc.Pc{+t, +k} <> +rest:
      +body = Bool.pick(String, Nat.is_eq(sc.pc.next.k(rest), 2n), t, String.trim_end(t))
      +sep = Bool.pick(String, first, "", Bool.pick(String, Nat.is_eq(k, 0n), "\n", Bool.pick(String, Nat.is_eq(k, 1n), " ", "")))
      sep ++ body ++ sc.join.pcs(rest, False{})

def sc.sel.text(+z: sc.Sel) -> String:
  sc.join.pcs(List.reverse(&2, sc.Pc, sc.take.sel(sc.sel.rows(z), 1, sc.sel.ends(z), [])), True{})

# the rows to paint: reversed where a drag selects
def sc.sel.show.go(k: Nat, +z: sc.Sel, +rows: List<&2, String>) -> List<&2, String>:
  match k:
    case 0n:
      rows
    case _:
      sc.hl.rows(rows, 1, sc.sel.ends(z))

def sc.sel.show(+z: sc.Sel, +rows: List<&2, String>) -> List<&2, String>:
  sc.sel.show.go(Bool.pick(Nat, Bool.and(sc.sel.on(z), sc.sel.moved(z)), 1n, 0n), z, rows)

# copying: X's clipboard (xclip), tmux's buffer (and so the terminal's, by
# OSC 52), or outside tmux the terminal's own, by an OSC 52 of ours (a
# terminal that takes it, as Windows Terminal, kitty, WezTerm, foot, iTerm2
# do, and over ssh too: issue #2); whichever is there. In tmux the X display
# is the one of the terminal the user is at, tmux's client (its pid's
# environment: DISPLAY, XAUTHORITY), not mugen's own: mugen started over
# mosh has none, and the desktop's terminal does (the user, 11-15: "I
# select, it says copied, can't paste"). It says where it went: x X's, t
# tmux's, o the terminal's (sent, not known taken); and v when that terminal
# is VTE's (GNOME Terminal, Tilix...), which drops OSC 52.
def sc.clip() -> String:
  "t=$(cat); r=; v=; [ -n \"$VTE_VERSION\" ] && v=v; if [ -n \"$TMUX\" ]; then v=; c=$(tmux display-message -p '#{client_pid} #{client_termtype}' 2>/dev/null); p=${c%% *}; case \"$c\" in *' VTE'*) v=v;; esac; if [ -n \"$p\" ] && [ -r \"/proc/$p/environ\" ]; then e=$(tr '\\000' '\\n' < \"/proc/$p/environ\"); DISPLAY=$(printf '%s\\n' \"$e\" | sed -n 's/^DISPLAY=//p' | head -n 1); XAUTHORITY=$(printf '%s\\n' \"$e\" | sed -n 's/^XAUTHORITY=//p' | head -n 1); export DISPLAY; if [ -n \"$XAUTHORITY\" ]; then export XAUTHORITY; else unset XAUTHORITY; fi; printf '%s\\n' \"$e\" | grep -q '^VTE_VERSION=' && v=v; fi; fi; if [ -n \"$DISPLAY\" ] && command -v xclip >/dev/null && printf %s \"$t\" | xclip -selection clipboard >/dev/null 2>&1; then r=x; fi; if [ -n \"$TMUX\" ]; then if printf %s \"$t\" | tmux load-buffer -w - >/dev/null 2>&1; then r=${r}t; fi; elif { printf '\\033]52;c;%s\\a' \"$(printf %s \"$t\" | base64 | tr -d '\\n')\" > /dev/tty; } 2>/dev/null; then r=${r}o; fi; printf %s \"$r$v\""

# whether a copy reached a clipboard (sc.clip's answer): X's, or the
# terminal's by OSC 52 when it isn't VTE's
def sc.clip.took(+to: String) -> Bool:
  Bool.or(String.contains(to, "x"), Bool.and(Bool.or(String.contains(to, "t"), String.contains(to, "o")), Bool.not(String.contains(to, "v"))))

# Copy mode -----------------------------------------------------------------------
#
# The chat as a buffer, to move a point in, set a mark and copy, as in Emacs
# (the user, 11-22: "move my point within mugen with a simple key binding
# and be able to select and copy just like if I was in emacs"; "selecting
# with the mouse large quantities of text (can't get to text that overflows
# the current terminal window view)"). C-x o (Emacs's other window), or
# C-SPC on an empty input, goes into it; so does a drag of the mouse held on
# the chat's top row or past its bottom, which then scrolls the chat a tick
# at a time, the region growing. It holds the chat's rows as they were then
# (what comes meanwhile shows once it ends), the point on the last row
# shown. C-f C-b C-n C-p (or the arrows), M-f M-b, C-a C-e (Home End), C-v
# M-v (PgDn PgUp), M-< M-> move the point, the chat following it; C-SPC
# sets the mark (again on the same place, unsets it); M-w (or C-w, Enter,
# y) copies the region, as a drag's copy does (sc.clip), and leaves; C-g
# unsets the mark, or leaves; q or Esc leaves. The mouse: a press puts the
# point there, a drag selects from the press to the pointer (its let go
# copies it and leaves, as tmux's does), the wheel scrolls. Leaving, the
# chat stays scrolled where the point was.

def sc.cp.none() -> sc.Cp:
  sc.Cp{False{}, [], 0, 0, 0, 0, 0, False{}, 0, 0, False{}, 0, []}

def sc.cp.on(c: sc.Cp) -> Bool:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      on

def sc.cp.rows(c: sc.Cp) -> List<&2, String>:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      rs

def sc.cp.n(c: sc.Cp) -> U32:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      n

def sc.cp.top(c: sc.Cp) -> U32:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      tp

def sc.cp.py(c: sc.Cp) -> U32:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      py

def sc.cp.px(c: sc.Cp) -> U32:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      px

def sc.cp.gx(c: sc.Cp) -> U32:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      gx

def sc.cp.mk(c: sc.Cp) -> Bool:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      mk

def sc.cp.my(c: sc.Cp) -> U32:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      my

def sc.cp.mx(c: sc.Cp) -> U32:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      mx

# the left button held (a press in copy mode, not let go yet)
def sc.cp.held(c: sc.Cp) -> Bool:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      dr

def sc.cp.dy(c: sc.Cp) -> U32:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      dy

# the point at row y, column x; gx2 the column C-n and C-p keep
def sc.cp.to(c: sc.Cp, +y: U32, +x: U32, +gx2: U32) -> sc.Cp:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      sc.Cp{on, rs, n, tp, y, x, gx2, mk, my, mx, dr, dy, ci}

def sc.cp.with.top(c: sc.Cp, +t2: U32) -> sc.Cp:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      sc.Cp{on, rs, n, t2, py, px, gx, mk, my, mx, dr, dy, ci}

def sc.cp.with.mark(c: sc.Cp, +on2: Bool, +y: U32, +x: U32) -> sc.Cp:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      sc.Cp{on, rs, n, tp, py, px, gx, on2, y, x, dr, dy, ci}

def sc.cp.with.held(c: sc.Cp, +d: Bool, +y: U32) -> sc.Cp:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, d, y, ci}

# the last row
def sc.cp.last(+c: sc.Cp) -> U32:
  (sc.cp.n(c) - U32.min(sc.cp.n(c), 1) : U32)

# a row's text as shown (no SGR), and its width
def sc.cp.text.of(+c: sc.Cp, +y: U32) -> String:
  P.pp.clean(Maybe.default(&2, String, List.get(&2, String, sc.cp.rows(c), U32.to_nat(y)), ""))

def sc.cp.wd(+c: sc.Cp, +y: U32) -> U32:
  P.pp.width(sc.cp.text.of(c, y))

# the first row shown, so that the point is among the t shown
def sc.cp.view(+c: sc.Cp, +t: U32) -> sc.Cp:
  +tp = sc.cp.top(c)
  +py = sc.cp.py(c)
  +t1 = U32.max(t, 1)
  sc.cp.with.top(c, Bool.pick(U32, U32.is_lt(py, tp), py, Bool.pick(U32, U32.is_ge(py, (tp + t1 : U32)), ((py - t1 : U32) + 1 : U32), tp)))

# a word's character: a letter, a digit, _, or any past ASCII
def sc.cp.isw(+c: U32) -> Bool:
  Bool.or(Bool.or(P.pp.in(c, 48, 57), Bool.or(P.pp.in(c, 65, 90), P.pp.in(c, 97, 122))), Bool.or(U32.is_eq(c, 95), U32.is_gt(c, 127)))

# past what is no word, then past the word: the place (i, from where s began)
def sc.cp.wf(s: String, inw: Bool, +i: U32) -> U32:
  match s inw:
    case SNil{} _:
      i
    case SCon{Chr{+c}, t} False{}:
      sc.cp.wf(t, sc.cp.isw(c), (i + 1 : U32))
    case SCon{Chr{+c}, t} True{}:
      Bool.pick(U32, sc.cp.isw(c), sc.cp.wf(t, True{}, (i + 1 : U32)), i)

# M-f on row y from column x: the end of the next word on the row
def sc.cp.wfwd(+c: sc.Cp, +y: U32, +x: U32) -> U32:
  sc.cp.wf(String.drop(sc.cp.text.of(c, y), U32.to_nat(x)), False{}, x)

# M-b on row y from column x: the start of the word before
def sc.cp.wback(+c: sc.Cp, +y: U32, +x: U32) -> U32:
  +k = sc.cp.wf(String.reverse(String.take(sc.cp.text.of(c, y), U32.to_nat(x))), False{}, 0)
  (x - U32.min(x, k) : U32)

# a move: 1 C-f, 2 C-b, 3 C-n, 4 C-p, 5 C-a, 6 C-e, 7 M-f, 8 M-b, 9 C-v,
# 10 M-v, 11 M-<, 12 M-> (t the rows shown: a page)
def sc.cp.move(k: Nat, +c: sc.Cp, +t: U32) -> sc.Cp:
  match k:
    case 1n:
      +py = sc.cp.py(c)
      +px = sc.cp.px(c)
      +eol = U32.is_ge(px, sc.cp.wd(c, py))
      +down = Bool.and(eol, U32.is_lt(py, sc.cp.last(c)))
      +x = Bool.pick(U32, down, 0, Bool.pick(U32, eol, px, (px + 1 : U32)))
      sc.cp.to(c, Bool.pick(U32, down, (py + 1 : U32), py), x, x)
    case 2n:
      +py = sc.cp.py(c)
      +px = sc.cp.px(c)
      +bol = U32.is_eq(px, 0)
      +up = Bool.and(bol, U32.is_gt(py, 0))
      +y = Bool.pick(U32, up, (py - U32.min(py, 1) : U32), py)
      +x = Bool.pick(U32, up, sc.cp.wd(c, y), (px - U32.min(px, 1) : U32))
      sc.cp.to(c, y, x, x)
    case 3n:
      +y = U32.min((sc.cp.py(c) + 1 : U32), sc.cp.last(c))
      sc.cp.to(c, y, U32.min(sc.cp.gx(c), sc.cp.wd(c, y)), sc.cp.gx(c))
    case 4n:
      +py = sc.cp.py(c)
      +y = (py - U32.min(py, 1) : U32)
      sc.cp.to(c, y, U32.min(sc.cp.gx(c), sc.cp.wd(c, y)), sc.cp.gx(c))
    case 5n:
      sc.cp.to(c, sc.cp.py(c), 0, 0)
    case 6n:
      +w = sc.cp.wd(c, sc.cp.py(c))
      sc.cp.to(c, sc.cp.py(c), w, w)
    case 7n:
      +py = sc.cp.py(c)
      +eol = Bool.and(U32.is_ge(sc.cp.px(c), sc.cp.wd(c, py)), U32.is_lt(py, sc.cp.last(c)))
      +y = Bool.pick(U32, eol, (py + 1 : U32), py)
      +x = sc.cp.wfwd(c, y, Bool.pick(U32, eol, 0, sc.cp.px(c)))
      sc.cp.to(c, y, x, x)
    case 8n:
      +py = sc.cp.py(c)
      +bol = Bool.and(U32.is_eq(sc.cp.px(c), 0), U32.is_gt(py, 0))
      +y = Bool.pick(U32, bol, (py - U32.min(py, 1) : U32), py)
      +x = sc.cp.wback(c, y, Bool.pick(U32, bol, sc.cp.wd(c, y), sc.cp.px(c)))
      sc.cp.to(c, y, x, x)
    case 9n:
      +pg = U32.max(1, (t - U32.min(t, 2) : U32))
      +n = sc.cp.n(c)
      +y = U32.min((sc.cp.py(c) + pg : U32), sc.cp.last(c))
      +tp = U32.min((sc.cp.top(c) + pg : U32), (n - U32.min(n, t) : U32))
      sc.cp.to(sc.cp.with.top(c, tp), y, U32.min(sc.cp.gx(c), sc.cp.wd(c, y)), sc.cp.gx(c))
    case 10n:
      +pg = U32.max(1, (t - U32.min(t, 2) : U32))
      +py = sc.cp.py(c)
      +tp = sc.cp.top(c)
      +y = (py - U32.min(py, pg) : U32)
      sc.cp.to(sc.cp.with.top(c, (tp - U32.min(tp, pg) : U32)), y, U32.min(sc.cp.gx(c), sc.cp.wd(c, y)), sc.cp.gx(c))
    case 11n:
      sc.cp.to(sc.cp.with.top(c, 0), 0, 0, 0)
    case _:
      +y = sc.cp.last(c)
      +w = sc.cp.wd(c, y)
      sc.cp.to(c, y, w, w)

# C-SPC: the mark set at the point; set there already, unset
def sc.cp.mark(+c: sc.Cp) -> sc.Cp:
  +same = Bool.and(sc.cp.mk(c), Bool.and(U32.is_eq(sc.cp.my(c), sc.cp.py(c)), U32.is_eq(sc.cp.mx(c), sc.cp.px(c))))
  sc.cp.with.mark(c, Bool.not(same), sc.cp.py(c), sc.cp.px(c))

# no region: no mark, or the mark at the point
def sc.cp.empty(+c: sc.Cp) -> Bool:
  Bool.or(Bool.not(sc.cp.mk(c)), Bool.and(U32.is_eq(sc.cp.my(c), sc.cp.py(c)), U32.is_eq(sc.cp.mx(c), sc.cp.px(c))))

# the region as sc.Ends (rows and columns from 1, its last column taken):
# from the lesser of the mark and the point to the column before the greater
def sc.cp.ends(+c: sc.Cp) -> sc.Ends:
  +my = sc.cp.my(c)
  +mx = sc.cp.mx(c)
  +py = sc.cp.py(c)
  +px = sc.cp.px(c)
  +back = Bool.or(U32.is_lt(py, my), Bool.and(U32.is_eq(py, my), U32.is_lt(px, mx)))
  sc.Ends{(Bool.pick(U32, back, px, mx) + 1 : U32), (Bool.pick(U32, back, py, my) + 1 : U32), Bool.pick(U32, back, mx, px), (Bool.pick(U32, back, my, py) + 1 : U32)}

# the region's text, as a drag's copy takes it (a line the screen wrapped
# whole again)
def sc.cp.text(+c: sc.Cp) -> String:
  sc.join.pcs(List.reverse(&2, sc.Pc, sc.take.sel(sc.cp.rows(c), 1, sc.cp.ends(c), [])), True{})

# the t rows shown, from the first shown, the region reversed
def sc.cp.shown(+c: sc.Cp, +t: U32) -> List<&2, String>:
  +rs = List.take(&2, String, List.drop(&2, String, sc.cp.rows(c), U32.to_nat(sc.cp.top(c))), U32.to_nat(t))
  Bool.pick(List<&2, String>, sc.cp.empty(c), rs, sc.hl.rows(rs, (sc.cp.top(c) + 1 : U32), sc.cp.ends(c)))

# copy mode begun on the chat's rows (g: all of them, top down) as the
# screen shows them now (off rows scrolled up, t shown): the first shown the
# same, the point at the start of the last row shown
def sc.cp.begin.of(+g: sc.G, +off: U32, +t: U32) -> sc.Cp:
  +n = sc.g.k(g)
  sc.Cp{True{}, sc.g.rows(g), n, (n - U32.min(n, (off + t : U32)) : U32), (n - U32.min(n, (off + 1 : U32)) : U32), 0, 0, False{}, 0, 0, False{}, 0, sc.g.ids(g)}

# the screen's row y (from 1) as a row of the copy's (t rows shown)
def sc.cp.at.y(+c: sc.Cp, +y: U32, +t: U32) -> U32:
  U32.min((sc.cp.top(c) + (U32.min(U32.max(y, 1), U32.max(t, 1)) - 1 : U32) : U32), sc.cp.last(c))

# a tick with the button held on the chat's top row, or under its last: the
# chat scrolls 3 rows that way, the point with it to the row's start (up)
# or end (down)
def sc.cp.edge.of(+c: sc.Cp, +t: U32) -> sc.Cp:
  +dy = sc.cp.dy(c)
  +on = Bool.and(sc.cp.on(c), sc.cp.held(c))
  +n = sc.cp.n(c)
  +tp = sc.cp.top(c)
  +maxtop = (n - U32.min(n, t) : U32)
  +up = Bool.and(on, Bool.and(U32.is_le(dy, 1), U32.is_gt(tp, 0)))
  +down = Bool.and(on, Bool.and(U32.is_gt(dy, t), U32.is_lt(tp, maxtop)))
  +tp2 = Bool.pick(U32, up, (tp - U32.min(tp, 3) : U32), U32.min((tp + 3 : U32), maxtop))
  +r = Bool.pick(U32, up, tp2, U32.min(((tp2 + U32.max(t, 1) : U32) - 1 : U32), sc.cp.last(c)))
  +x = Bool.pick(U32, up, 0, sc.cp.wd(c, r))
  Bool.pick(sc.Cp, Bool.or(up, down), sc.cp.to(sc.cp.with.top(c, tp2), r, x, x), c)

# the wheel: the chat 3 rows up or down, the point kept among those shown
def sc.cp.wheel.of(+c: sc.Cp, +up: Bool, +t: U32) -> sc.Cp:
  +n = sc.cp.n(c)
  +tp = sc.cp.top(c)
  +maxtop = (n - U32.min(n, t) : U32)
  +tp2 = Bool.pick(U32, up, (tp - U32.min(tp, 3) : U32), U32.min((tp + 3 : U32), maxtop))
  +y = U32.min(U32.min(U32.max(sc.cp.py(c), tp2), ((tp2 + U32.max(t, 1) : U32) - 1 : U32)), sc.cp.last(c))
  sc.cp.to(sc.cp.with.top(c, tp2), y, U32.min(sc.cp.gx(c), sc.cp.wd(c, y)), sc.cp.gx(c))

def sc.cp.hint() -> String:
  P.pp.paint("1;36", "copy mode") ++ P.pp.paint("2", " \u{b7} move as in Emacs (C-n C-p C-f C-b M-f M-b C-a C-e C-v M-v M-< M->) \u{b7} C-SPC the mark \u{b7} M-w copies \u{b7} C-g the mark off \u{b7} M-p M-n a question, Enter quotes it \u{b7} q leaves")

def sc.cursor(+r: U32, +c: U32) -> String:
  "\u{1B}[" ++ U32.show(r) ++ ";" ++ U32.show((c + 1 : U32)) ++ "H"

def sc.with.drawn(+s: sc.S, +g: sc.G, +ids: List<&2, U32>, +off: U32, +an: sc.An, +low: U32, +rows: List<&2, String>, +pin: U32) -> sc.S:
  +t = sc.tr(s)
  +m = sc.tm(s)
  +s1 = sc.with.tr(s, sc.Tr{sc.tr.blks(t), sc.tr.next(t), off, ids, an, sc.tr.lds(t), sc.tr.abs(t), sc.tr.old(t)})
  sc.with.z(sc.with.tm(sc.with.vw(s1, sc.g.bs(g)), sc.Tm{sc.tm.w(m), sc.tm.h(m), 0, sc.tm.mouse(m), low}), sc.sel.with.drawn(sc.z(s), rows, pin))

# The prompt pinned on top: the newest of the user's messages at or above
# the chat's top row (its block's id under it) stays on the first row, on
# its background, while what answers it is read; a click there scrolls to
# it. (At: an answer M-Up brings to the second row has its message's last
# row on the first, and that message is the one pinned, not the one before.)

def sc.blk.kind(b: sc.Blk) -> String:
  match b:
    case sc.Blk{i, who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      k

# the next block: 0 none, 1 the one pinned, 2 not it
def sc.pin.v(bs: List<&2, sc.Blk>, +top: U32) -> Nat:
  match bs:
    case []:
      0n
    case +b <> rest:
      Bool.pick(Nat, Bool.and(String.eq(sc.blk.kind(b), "user"), U32.is_le(sc.blk.id(b), top)), 1n, 2n)

def sc.pin.go(bs: List<&2, sc.Blk>, v: Nat, +top: U32) -> Maybe<&2, sc.Blk>:
  match bs v:
    case b <> rest 1n:
      Some{b}
    case b <> +rest 2n:
      sc.pin.go(rest, sc.pin.v(rest, top), top)
    case _ _:
      None{}

def sc.pin.id(m: Maybe<&2, sc.Blk>) -> U32:
  match m:
    case None{}:
      0
    case Some{b}:
      sc.blk.id(b)

# its row: the first line, how many more, an arrow up
def sc.pin.row(m: Maybe<&2, sc.Blk>, +w: U32) -> String:
  match m:
    case None{}:
      ""
    case Some{b}:
      +ls = P.pp.lines(P.pp.clean(sc.blk.text(b)))
      +n = List.length(&2, String, ls)
      +more = Bool.pick(String, Nat.is_le(n, 1n), "", " (+" ++ Nat.show(Nat.sub(n, 1n)) ++ " lines)") ++ " \u{2191}"
      +room = (w - U32.min(w, (P.pp.width(more) + 3 : U32)) : U32)
      P.pp.bg(P.pp.user.bg(), w, P.pp.paint("1;35", "\u{276f} ") ++ P.pp.paint("1", P.pp.fit(Maybe.default(&2, String, List.get(&2, String, ls, 0n), ""), room)) ++ P.pp.paint("2", more))

# the rows (and their ids) with the pinned prompt over the first
def sc.pinned.rows(+pid: U32, +prow: String, +rows: List<&2, String>) -> List<&2, String>:
  Bool.pick(List<&2, String>, U32.is_eq(pid, 0), rows, prow <> List.drop(&2, String, rows, 1n))

def sc.pinned.ids(+pid: U32, +ids: List<&2, U32>) -> List<&2, U32>:
  Bool.pick(List<&2, U32>, U32.is_eq(pid, 0), ids, 0 <> List.drop(&2, U32, ids, 1n))

# the rows from the newest block up to block id's, inclusive (each drawn at w)
def sc.rows.to(bs: List<&2, sc.Blk>, go: Bool, +id: U32, +w: U32, +home: String, +acc: U32, +focus: String) -> U32:
  match bs go:
    case b <> rest True{}:
      +b2 = sc.blk.fresh(b, w, home)
      +n = Bool.pick(U32, sc.shows(focus, sc.blk.who(b2)), sc.blk.n(b2), 0)
      sc.rows.to(rest, Bool.not(U32.is_eq(sc.blk.id(b2), id)), id, w, home, (acc + n : U32), focus)
    case _ _:
      acc

# a click on the pinned prompt: the chat scrolled to put it on top
def sc.to.pin(+s: sc.S) -> sc.S:
  +total = sc.rows.to(sc.blks(s), True{}, sc.sel.pin(sc.z(s)), sc.w(s), sc.home(s), 0, sc.focus(s))
  +h = sc.h(s)
  +t = (h - U32.min(h, sc.tm.low(sc.tm(s))) : U32)
  sc.dirty(sc.with.off(s, (total - U32.min(total, t) : U32)), 2)

# Answers: M-Up and M-Down (or M-p and M-n, or M-{ and M-}, as Emacs's
# previous and next, paragraph back and forward) go from one of mugen's answers to
# the one before or after it, past its thoughts, its tools and what they
# said. An answer is a "mugen" block of mugen's (on an agent's tab, the
# agent's). The one gone to is put on the chat's second row: the first is
# the pinned prompt's, the message it answers.

def sc.ans.is(+b: sc.Blk, +focus: String) -> Bool:
  +who = sc.blk.who(b)
  Bool.and(String.eq(sc.blk.kind(b), "mugen"), Bool.pick(Bool, Bool.or(String.is_empty(focus), String.eq(focus, "mugen")), String.is_empty(who), String.eq(who, focus)))

# a block's rows on the chat shown (0 where it is another's tab's)
def sc.ans.n(+b: sc.Blk, +focus: String) -> U32:
  Bool.pick(U32, sc.shows(focus, sc.blk.who(b)), sc.blk.n(b), 0)

# the rows from the chat's end to the top of the nearest answer whose top
# is above row ref (rows counted from the end too), the newest block first,
# acc the rows of those passed; 0 none
def sc.ans.up(bs: List<&2, sc.Blk>, hit: Bool, +ref: U32, +acc: U32, +w: U32, +home: String, +focus: String) -> U32:
  match bs hit:
    case _ True{}:
      acc
    case Nil{} False{}:
      0
    case b <> rest False{}:
      +b2 = sc.blk.fresh(b, w, home)
      +top = (acc + sc.ans.n(b2, focus) : U32)
      sc.ans.up(rest, Bool.and(sc.ans.is(b2, focus), U32.is_gt(top, ref)), ref, top, w, home, focus)

# the same for the nearest answer whose top is below row ref: the last one
# passed (got) before a block's top reaches ref
def sc.ans.down(bs: List<&2, sc.Blk>, more: Bool, +ref: U32, +acc: U32, +got: U32, +w: U32, +home: String, +focus: String) -> U32:
  match bs more:
    case _ False{}:
      got
    case Nil{} True{}:
      got
    case b <> rest True{}:
      +b2 = sc.blk.fresh(b, w, home)
      +top = (acc + sc.ans.n(b2, focus) : U32)
      +below = U32.is_lt(top, ref)
      sc.ans.down(rest, below, ref, top, Bool.pick(U32, Bool.and(below, sc.ans.is(b2, focus)), top, got), w, home, focus)

def sc.ans.find(up: Bool, +bs: List<&2, sc.Blk>, +ref: U32, +w: U32, +home: String, +focus: String) -> U32:
  match up:
    case True{}:
      sc.ans.up(bs, False{}, ref, 0, w, home, focus)
    case False{}:
      sc.ans.down(bs, True{}, ref, 0, 0, w, home, focus)

# all the chat's rows (each block drawn at w; another's tab's none)
def sc.rows.all(bs: List<&2, sc.Blk>, +w: U32, +home: String, +focus: String, +acc: U32) -> U32:
  match bs:
    case []:
      acc
    case b <> rest:
      sc.rows.all(rest, w, home, focus, (acc + sc.ans.n(sc.blk.fresh(b, w, home), focus) : U32))

# M-Up's answer above row ref (sc.ans.up's: the rows from the chat's end to
# its top, 0 none), unless going to it would not move the chat. An answer is
# put one row under the chat's top row; one whose top is at or under the top
# row as drawn (at) and that is the chat's oldest rows is there already, the
# chat scrolled to its top: none is above, and the log is asked for older
# ones (the user, 12-28: at the start of the loaded chat M-Up and M-p did
# nothing; the chat keeps its newest 400 blocks and, before them, only the
# messages and answers, so its oldest block is often an answer).
def sc.ans.above.go(edge: Bool, +bs: List<&2, sc.Blk>, +top: U32, +w: U32, +home: String, +focus: String) -> U32:
  match edge:
    case True{}:
      Bool.pick(U32, U32.is_le(sc.rows.all(bs, w, home, focus, 0), top), 0, top)
    case False{}:
      top

def sc.ans.above(+bs: List<&2, sc.Blk>, +ref: U32, +at: U32, +w: U32, +home: String, +focus: String) -> U32:
  +top = sc.ans.up(bs, False{}, ref, 0, w, home, focus)
  sc.ans.above.go(Bool.and(U32.is_gt(top, 0), U32.is_le(top, at)), bs, top, w, home, focus)

# the chat's rows, the lines under it laid out as they will be drawn
def sc.ans.t(+s: sc.S) -> U32:
  +h = sc.h(s)
  +nl = U32.from_nat(List.length(&2, String, sc.low.rows(sc.low(s))))
  Bool.pick(U32, U32.is_gt(h, nl), (h - nl : U32), 0)

# the chat scrolled to the answer found (top: the rows from the chat's end
# to its top row), that row the chat's second, counted with the lines
# under the chat as they will be (a hint said or gone changes how many);
# none above: the top row as drawn (at) kept, and that said; none below:
# the end
def sc.ans.go(+s: sc.S, +up: Bool, +top: U32, +at: U32) -> sc.S:
  +none = U32.is_eq(top, 0)
  +s1 = sc.with.hint(s, Bool.pick(String, Bool.and(none, up), "no answer of mugen's above", ""))
  +t = sc.ans.t(s1)
  +want = Bool.pick(U32, none, Bool.pick(U32, up, at, 0), (top + 1 : U32))
  sc.dirty(sc.with.off(s1, (want - U32.min(want, t) : U32)), 2)

# M-Up (up) and M-Down: the answer before or after the one on the chat's
# second row (where the one gone to last is), from the rows as drawn
def sc.to.ans(+s: sc.S, +up: Bool) -> sc.S:
  +h = sc.h(s)
  +t = (h - U32.min(h, sc.tm.low(sc.tm(s))) : U32)
  +at = (sc.off(s) + t : U32)
  +ref = (at - U32.min(at, 1) : U32)
  sc.ans.go(s, up, sc.ans.find(up, sc.vw(s), ref, sc.w(s), sc.home(s), sc.focus(s)), at)

def sc.to.ans.ask(ask: Bool, +s: sc.S, +old: U32, +top: U32, +at: U32) -> IO(sc.S):
  match ask:
    case True{}:
      IO.bind(Unit, sc.S, E.ev.send(sc.hub(s), E.ev.Older{old, 1}), u => IO.pure(sc.S, sc.dirty(sc.with.hint(s, "reading older answers from the log\u{2026}"), 1)))
    case False{}:
      IO.pure(sc.S, sc.ans.go(s, True{}, top, at))

# M-Up with no answer of mugen's above in the chat's blocks: on the chat
# (not an agent's tab), the hub is asked for the log's answer before the
# first message the chat has (sc.Old brings it, and this again), unless the
# chat has the log's first message
def sc.to.ans.up(+s: sc.S) -> IO(sc.S):
  +h = sc.h(s)
  +t = (h - U32.min(h, sc.tm.low(sc.tm(s))) : U32)
  +at = (sc.off(s) + t : U32)
  +ref = (at - U32.min(at, 1) : U32)
  +focus = sc.focus(s)
  +top = sc.ans.above(sc.vw(s), ref, at, sc.w(s), sc.home(s), focus)
  +old = sc.tr.old(sc.tr(s))
  +ask = Bool.and(U32.is_eq(top, 0), Bool.and(Bool.or(String.is_empty(focus), String.eq(focus, "mugen")), U32.is_gt(old, 0)))
  sc.to.ans.ask(ask, s, old, top, at)

# the lowest id of the chat's blocks (the oldest's), else n
def sc.blk.low(bs: List<&2, sc.Blk>, +n: U32) -> U32:
  match bs:
    case []:
      n
    case b <> rest:
      sc.blk.low(rest, sc.blk.id(b))

# an older message's time, if it shows one: its day, plus 1 (0: none)
def sc.oldm.day(m: sc.OldM) -> Nat:
  match m:
    case sc.OldM{+kind, text, +at}:
      Bool.pick(Nat, sc.stampable("", kind), sc.stamp.day(at), 0n)

# the day (plus 1) of the newest of them with a time shown (d: the one
# looked at's)
def sc.old.prev(ms: List<&2, sc.OldM>, d: Nat) -> Nat:
  match ms d:
    case _ 1n+k:
      1n+k
    case Nil{} 0n:
      0n
    case m <> rest 0n:
      sc.old.prev(rest, sc.oldm.day(m))

# the log's older messages as blocks, the newest first, ids under id; each
# time's day shown against the one's before it
def sc.old.blks(ms: List<&2, sc.OldM>, +id: U32, +now: Nat, +w: U32, +home: String) -> List<&2, sc.Blk>:
  match ms:
    case []:
      []
    case sc.OldM{+kind, +text, +at} <> +rest:
      +i = (id - U32.min(id, 1) : U32)
      +at2 = Bool.pick(Nat, sc.stampable("", kind), at, 0n)
      sc.blk.new.at(i, "", kind, text, False{}, now, w, home, at2, sc.stamp.dt(at2, sc.old.prev(rest, 0n)), "") <> sc.old.blks(rest, i, now, w, home)

# older messages from the log (the oldest first), put before the chat's
# oldest block, the chat's first message then `from` (its first time's day
# shown again, against theirs); an answer that is no longer asked for
# (another came first) changes nothing
def sc.old.put(+s: sc.S, +from: U32, ms: List<&2, sc.OldM>) -> sc.S:
  +t = sc.tr(s)
  +bs = sc.blks(s)
  +olds = sc.old.blks(List.reverse(&2, sc.OldM, ms), sc.blk.low(bs, sc.tr.next(t)), sc.now(s), sc.w(s), sc.home(s))
  +up = List.reverse(&2, sc.Blk, bs)
  +bs2 = List.reverse(&2, sc.Blk, sc.restamp(up, sc.blks.day(up), sc.stamp.prev(olds, 0n), sc.w(s), sc.home(s)))
  +s2 = sc.with.blks(s, List.append(&2, sc.Blk, bs2, olds))
  sc.with.tr(s2, sc.tr.with.old(sc.tr(s2), from))

# Searching the chat: C-r looks up the chat, C-s down it, as Emacs's isearch.
# A character looks further for a longer text from the match it is on,
# Backspace takes one back and begins again from where the search began; C-r
# and C-s go to the match before and after, and past the last they go round
# (a search that failed starts over at the other end); Enter stays there, C-g
# and Esc go back; any other key stays there and is then a key of its own. On
# no text they take the last search's. All lowercase looks in any case, one
# capital makes it exact. It looks at the rows as drawn, so a folded block's
# inside is not seen, and over the wrap of a line into the next row. Past the
# chat's oldest block C-r asks the log for older messages as M-Up does.

# one capital and it is exact
def sc.fd.cased(+q: String) -> Bool:
  Bool.not(String.eq(q, String.to_lower(q)))

def sc.fd.norm(+s: String, +cased: Bool) -> String:
  Bool.pick(String, cased, s, String.to_lower(s))

# where q begins in s, from i on
def sc.fd.idx.go(s: String, here: Bool, +q: String, +i: Nat) -> Maybe<&2, Nat>:
  match s here:
    case _ True{}:
      Some{i}
    case SNil{} False{}:
      None{}
    case SCon{c, +t} False{}:
      sc.fd.idx.go(t, String.starts_with(t, q), q, Nat.add(i, 1n))

def sc.fd.idx.of(+s: String, +q: String, +i: Nat) -> Maybe<&2, Nat>:
  sc.fd.idx.go(s, String.starts_with(s, q), q, i)

# whether q begins in this row, plain and with its case as q's: all in it, or
# running on into the row below it (a line that wrapped)
def sc.fd.hit.at(m: Maybe<&2, Nat>, +n: Nat) -> Bool:
  match m:
    case Some{i}:
      Nat.is_lt(i, n)
    case None{}:
      False{}

def sc.fd.hit(+row: String, +below: String, +q: String) -> Bool:
  sc.fd.hit.at(sc.fd.idx.of(row ++ " " ++ String.trim_start(below), q, 0n), String.length(row))

# what a walk knows: the row it reached, the match it holds, whether it ended
type sc.FdG is Data:
  sc.FdG{r: U32, got: U32, stop: Bool}

def sc.fd.g.r(g: sc.FdG) -> U32:
  match g:
    case sc.FdG{r, got, stop}:
      r

def sc.fd.g.got(g: sc.FdG) -> U32:
  match g:
    case sc.FdG{r, got, stop}:
      got

def sc.fd.g.stop(g: sc.FdG) -> Bool:
  match g:
    case sc.FdG{r, got, stop}:
      stop

# a row met at nr: going up, the first match above ref ends the walk (1);
# going down, the walk ends at ref with the last match below it (2); else on (0)
def sc.fd.k(+up: Bool, +hit: Bool, +nr: U32, +ref: U32) -> Nat:
  Bool.pick(Nat, up, Bool.pick(Nat, Bool.and(hit, U32.is_gt(nr, ref)), 1n, 0n), Bool.pick(Nat, U32.is_ge(nr, ref), 2n, 0n))

# a block's rows, bottom up; k what the row before them said, at r
def sc.fd.rows(rs: List<&2, String>, k: Nat, +up: Bool, +q: String, +cased: Bool, +ref: U32, +r: U32, +got: U32, +below: String) -> sc.FdG:
  match rs k:
    case Nil{} 0n:
      sc.FdG{r, got, False{}}
    case row <> more 0n:
      +p = sc.fd.norm(P.pp.clean(row), cased)
      +nr = (r + 1 : U32)
      +hit = sc.fd.hit(p, below, q)
      sc.fd.rows(more, sc.fd.k(up, hit, nr, ref), up, q, cased, ref, nr, Bool.pick(U32, Bool.and(hit, U32.is_lt(nr, ref)), nr, got), p)
    case _ 1n:
      sc.FdG{r, r, True{}}
    case _ _:
      sc.FdG{r, got, True{}}

# the blocks, newest first; going up, a block wholly at or below ref is passed
# by its count of rows, unread
def sc.fd.blks(bs: List<&2, sc.Blk>, stop: Bool, +up: Bool, +q: String, +cased: Bool, +ref: U32, +r: U32, +got: U32, +w: U32, +home: String, +focus: String) -> U32:
  match bs stop:
    case _ True{}:
      got
    case Nil{} False{}:
      got
    case b <> rest False{}:
      +b2 = sc.blk.fresh(b, w, home)
      +n = sc.ans.n(b2, focus)
      +top = (r + n : U32)
      +pass = Bool.or(U32.is_eq(n, 0), Bool.and(up, U32.is_le(top, ref)))
      +g = sc.fd.rows(Bool.pick(List<&2, String>, pass, [], sc.blk.rows(b2)), 0n, up, q, cased, ref, r, got, "")
      sc.fd.blks(rest, sc.fd.g.stop(g), up, q, cased, ref, Bool.pick(U32, pass, top, sc.fd.g.r(g)), sc.fd.g.got(g), w, home, focus)

# going up, the nearest match above ref; going down, the nearest below it; 0 none
def sc.fd.find(+s: sc.S, +up: Bool, +q: String, +ref: U32) -> U32:
  +cased = sc.fd.cased(q)
  sc.fd.blks(sc.vw(s), False{}, up, q, cased, ref, 0, 0, sc.w(s), sc.home(s), sc.focus(s))

# the rows scrolled up that show the match: as they are while it shows (under
# the pinned prompt's row), else with it a third of the way down
def sc.fd.place(+at: U32, +off: U32, +t: U32) -> U32:
  +shows = Bool.and(U32.is_gt(at, off), U32.is_lt(at, (off + t : U32)))
  +want = (at + U32.div(t, 3) : U32)
  Bool.pick(U32, shows, off, (want - U32.min(want, t) : U32))

# the search as it now stands, drawn: scrolled to its match; none, where it was
def sc.fd.show(+s: sc.S, +f: sc.Fd) -> sc.S:
  +s1 = sc.with.fd(sc.with.hint(s, ""), f)
  +at = sc.fd.at(f)
  +off = Bool.pick(U32, U32.is_eq(at, 0), Bool.pick(U32, String.is_empty(sc.fd.q(f)), sc.fd.off0(f), sc.off(s1)), sc.fd.place(at, sc.off(s1), sc.ans.t(s1)))
  sc.dirty(sc.with.off(s1, off), 2)

# look for q from ref: found, or none; going up in the chat, with older
# messages in the log and none here, they are asked for (sc.Old brings them,
# and this again, with no fetch) only when fetch is on: C-r pressed. A
# character typed, a Backspace and the older messages' coming look in the
# chat alone, and a miss with older messages left says that C-r reads them
# (sc.fd.row): 50 answers back a press, 4000 messages at most (Hub.bend
# hb.older).
# It once read on by itself, 4000 messages at a time, back to the log's
# first, each round laying out and searching again all it had read: with
# 125,000 messages, a search for what isn't there (a message typed after a
# C-s that found nothing waiting began a search) held one core for minutes
# and every key typed went to the search (the user, 12-01: "I couldn't
# type anything or copy anything").
def sc.fd.look.ask(ask: Bool, +s: sc.S, +f: sc.Fd, +old: U32, +at: U32) -> IO(sc.S):
  match ask:
    case True{}:
      IO.bind(Unit, sc.S, E.ev.send(sc.hub(s), E.ev.Older{old, 50}), u => IO.pure(sc.S, sc.dirty(sc.with.fd(s, sc.Fd{True{}, sc.fd.q(f), sc.fd.at(f), sc.fd.up(f), sc.fd.ref(f), sc.fd.off0(f), False{}, sc.fd.last(f), True{}}), 1)))
    case False{}:
      +q = sc.fd.q(f)
      IO.pure(sc.S, sc.fd.show(s, sc.Fd{True{}, q, at, sc.fd.up(f), sc.fd.ref(f), sc.fd.off0(f), Bool.and(U32.is_eq(at, 0), Bool.not(String.is_empty(q))), sc.fd.last(f), False{}}))

def sc.fd.look(+s: sc.S, +f: sc.Fd, +fetch: Bool) -> IO(sc.S):
  +q = sc.fd.q(f)
  +none = String.is_empty(q)
  +at = Bool.pick(U32, none, 0, sc.fd.find(s, sc.fd.up(f), q, sc.fd.ref(f)))
  +focus = sc.focus(s)
  +old = sc.tr.old(sc.tr(s))
  +miss = Bool.and(Bool.and(U32.is_eq(at, 0), Bool.not(none)), Bool.and(sc.fd.up(f), Bool.and(Bool.or(String.is_empty(focus), String.eq(focus, "mugen")), U32.is_gt(old, 0))))
  sc.fd.look.ask(Bool.and(miss, fetch), s, f, old, at)

# where a new search looks from: going up, the last row showing; going down,
# the top one
def sc.fd.ref.of(+s: sc.S, +up: Bool) -> U32:
  +off = sc.off(s)
  Bool.pick(U32, up, off, ((off + sc.ans.t(s) : U32) + 1 : U32))

# C-r (up) or C-s pressed: a new search, on the last one's text if there is one
def sc.fd.begin(+s: sc.S, +up: Bool) -> IO(sc.S):
  +f = sc.fd(s)
  sc.fd.look(s, sc.Fd{True{}, "", 0, up, sc.fd.ref.of(s, up), sc.off(s), False{}, sc.fd.last(f), False{}}, False{})

# the search over: stays where it is, or goes back; its text kept for the next
def sc.fd.end(+s: sc.S, +back: Bool) -> sc.S:
  +f = sc.fd(s)
  +q = sc.fd.q(f)
  +last = Bool.pick(String, String.is_empty(q), sc.fd.last(f), q)
  +s1 = sc.with.fd(s, sc.Fd{False{}, "", 0, sc.fd.up(f), 0, 0, False{}, last, False{}})
  sc.dirty(Bool.pick(sc.S, back, sc.with.off(s1, sc.fd.off0(f)), s1), 2)

# C-r (up) or C-s in a search: the next match that way; on no text, the last
# search's; a search that failed goes round, from the end it looks towards
def sc.fd.next(+s: sc.S, +up: Bool) -> IO(sc.S):
  +f = sc.fd(s)
  +q0 = sc.fd.q(f)
  +none = String.is_empty(q0)
  +at = sc.fd.at(f)
  +older = Bool.and(up, U32.is_gt(sc.tr.old(sc.tr(s)), 0))
  +ref = Bool.pick(U32, Bool.and(sc.fd.fail(f), Bool.not(older)), Bool.pick(U32, up, 0, 4294967295), Bool.pick(U32, U32.is_eq(at, 0), sc.fd.ref.of(s, up), at))
  sc.fd.look(s, sc.Fd{True{}, Bool.pick(String, none, sc.fd.last(f), q0), at, up, ref, sc.fd.off0(f), False{}, sc.fd.last(f), False{}}, up)

# the text grown: looked for from the match it is on, that one included
def sc.fd.grow(+s: sc.S, +more: String) -> IO(sc.S):
  +f = sc.fd(s)
  +at = sc.fd.at(f)
  +up = sc.fd.up(f)
  +ref = Bool.pick(U32, U32.is_eq(at, 0), sc.fd.ref(f), Bool.pick(U32, up, (at - 1 : U32), (at + 1 : U32)))
  sc.fd.look(s, sc.Fd{True{}, sc.fd.q(f) ++ more, at, up, ref, sc.fd.off0(f), False{}, sc.fd.last(f), False{}}, False{})

# Backspace: the text less a character, looked for again from the start, there
def sc.fd.shrink(+s: sc.S) -> IO(sc.S):
  +f = sc.fd(s)
  +q = sc.fd.q(f)
  +up = sc.fd.up(f)
  +off0 = sc.fd.off0(f)
  +s1 = sc.with.off(s, off0)
  sc.fd.look(s1, sc.Fd{True{}, String.take(q, Nat.sub(String.length(q), 1n)), 0, up, sc.fd.ref.of(s1, up), off0, False{}, sc.fd.last(f), False{}}, False{})

# older messages came for a search: looked in
def sc.fd.more.got(+s: sc.S) -> IO(sc.S):
  sc.fd.look(s, sc.fd(s), False{})

# Painting the matches, in the rows as drawn. A row with one loses its colors,
# as a selected row does. The current match is yellow, the others reversed.
def sc.fd.mark.go(fuel: Nat, m: Maybe<&2, Nat>, +p: String, +n: String, +q: String, +cur: Bool, +acc: String) -> String:
  match fuel m:
    case 0n _:
      acc ++ p
    case 1n+f None{}:
      acc ++ p
    case 1n+f Some{+i}:
      +j = Nat.add(i, Nat.max(String.length(q), 1n))
      +on = Bool.pick(String, cur, "\u{1B}[30;43m", "\u{1B}[7m")
      +off = Bool.pick(String, cur, "\u{1B}[39;49m", "\u{1B}[27m")
      +n2 = String.drop(n, j)
      sc.fd.mark.go(f, sc.fd.idx.of(n2, q, 0n), String.drop(p, j), n2, q, False{}, acc ++ String.take(p, i) ++ on ++ String.take(String.drop(p, i), Nat.sub(j, i)) ++ off)

def sc.fd.mark(+p: String, +n: String, +q: String, +cur: Bool) -> String:
  sc.fd.mark.go(String.length(n), sc.fd.idx.of(n, q, 0n), p, n, q, cur, "")

def sc.fd.row.on(has: Bool, +r: String, +p: String, +n: String, +q: String, +cur: Bool) -> String:
  match has:
    case True{}:
      sc.fd.mark(p, n, q, cur)
    case False{}:
      r

def sc.fd.row.show(+r: String, +q: String, +cased: Bool, +cur: Bool) -> String:
  +p = P.pp.clean(r)
  +n = sc.fd.norm(p, cased)
  sc.fd.row.on(String.contains(n, q), r, p, n, q, cur)

# the rows to draw (top down, y the first's): cur is the row of the match
def sc.fd.rows.show(rs: List<&2, String>, +q: String, +cased: Bool, +y: U32, +cur: U32) -> List<&2, String>:
  match rs:
    case []:
      []
    case r <> rest:
      sc.fd.row.show(r, q, cased, U32.is_eq(y, cur)) <> sc.fd.rows.show(rest, q, cased, (y + 1 : U32), cur)

def sc.fd.paint.go(go: Bool, +f: sc.Fd, +rows: List<&2, String>, +top: U32) -> List<&2, String>:
  match go:
    case True{}:
      +q = sc.fd.q(f)
      +at = sc.fd.at(f)
      sc.fd.rows.show(rows, q, sc.fd.cased(q), 1, ((top + 1 : U32) - U32.min((top + 1 : U32), at) : U32))
    case False{}:
      rows

# top: the rows from the chat's end to its top row, as drawn
def sc.fd.paint(+f: sc.Fd, +rows: List<&2, String>, +top: U32) -> List<&2, String>:
  sc.fd.paint.go(Bool.and(sc.fd.on(f), Bool.not(String.is_empty(sc.fd.q(f)))), f, rows, top)

def sc.old.got.go(k: Nat, +s: sc.S) -> IO(sc.S):
  match k:
    case 1n:
      sc.fd.more.got(s)
    case _:
      sc.to.ans.up(s)

def sc.old.got.on(on: Bool, +s: sc.S, +from: U32, ms: List<&2, sc.OldM>) -> IO(sc.S):
  match on:
    case True{}:
      +f = sc.fd(s)
      sc.old.got.go(Bool.pick(Nat, Bool.and(sc.fd.on(f), sc.fd.more(f)), 1n, 0n), sc.old.put(s, from, ms))
    case False{}:
      IO.pure(sc.S, s)

def sc.old.got(+s: sc.S, +before: U32, +from: U32, ms: List<&2, sc.OldM>) -> IO(sc.S):
  sc.old.got.on(U32.is_eq(before, sc.tr.old(sc.tr(s))), s, from, ms)

def sc.blk.has(bs: List<&2, sc.Blk>, +id: U32) -> Bool:
  match bs:
    case []:
      False{}
    case b <> rest:
      Bool.or(U32.is_eq(sc.blk.id(b), id), sc.blk.has(rest, id))

# the rows scrolled up: those that put the chat's top row back where it was
# drawn (k 1: nothing but new rows moved it), else off as it is (k 0). The
# top row is the row-th of its block's, so as many rows are left from it to
# the chat's end as there are to its block's top, less row; t of them show.
def sc.an.go(k: Nat, +a: sc.An, bs: List<&2, sc.Blk>, +off: U32, +t: U32, +w: U32, +home: String, +focus: String) -> U32:
  match k:
    case 0n:
      off
    case _:
      +n = sc.rows.to(bs, True{}, sc.an.id(a), w, home, 0, focus)
      +top = (n - U32.min(n, sc.an.row(a)) : U32)
      (top - U32.min(top, t) : U32)

# held while scrolled up and not scrolled since the last draw (the rows
# scrolled up are still those the top row was drawn at), its block still there
def sc.an.held(+s: sc.S, +off: U32, +t: U32) -> U32:
  +a = sc.tr.an(sc.tr(s))
  +id = sc.an.id(a)
  +bs = sc.vw(s)
  +same = Bool.and(U32.is_gt(off, 0), U32.is_eq(sc.an.off(a), off))
  +k = Bool.pick(Nat, Bool.and(same, Bool.and(Bool.not(U32.is_eq(id, 0)), sc.blk.has(bs, id))), 1n, 0n)
  sc.an.go(k, a, bs, off, t, sc.w(s), sc.home(s), sc.focus(s))

# the top row as drawn: its block's id, its place there (the rows from the
# chat's end to the block's top, less the seen ones: those from the end up to
# the top row), and the rows scrolled up
def sc.an.take(bs: List<&2, sc.Blk>, +top: U32, +seen: U32, +off: U32, +w: U32, +home: String, +focus: String) -> sc.An:
  +n = sc.rows.to(bs, True{}, top, w, home, 0, focus)
  sc.An{top, (n - U32.min(n, seen) : U32), off}

# all of it (the lines under the chat laid out again once the rows scrolled
# up are known: the rule says how many are below)
def sc.draw.all(+s: sc.S) -> IO(sc.S):
  +nl = U32.from_nat(List.length(&2, String, sc.low.rows(sc.low(s))))
  +h = sc.h(s)
  +t = Bool.pick(U32, U32.is_gt(h, nl), (h - nl : U32), 0)
  +off = sc.an.held(s, sc.off(s), t)
  +need = (off + t : U32)
  +focus = sc.focus(s)
  +g = sc.gather(sc.vw(s), U32.is_gt(need, 0), sc.shows.head(sc.vw(s), focus), need, 0, [], [], sc.w(s), sc.home(s), focus)
  +k = sc.g.k(g)
  +off2 = U32.min(off, (k - U32.min(k, t) : U32))
  +low = sc.low(sc.with.off(s, off2))
  +lrows = sc.low.rows(low)
  +rows0 = List.take(&2, String, sc.g.rows(g), U32.to_nat(t))
  +ids0 = List.take(&2, U32, sc.g.ids(g), U32.to_nat(t))
  +an = sc.an.take(sc.g.bs(g), Maybe.default(&2, U32, List.get(&2, U32, ids0, 0n), 0), (off2 + U32.from_nat(List.length(&2, String, rows0)) : U32), off2, sc.w(s), sc.home(s), focus)
  +pm = sc.pin.go(sc.g.bs(g), sc.pin.v(sc.g.bs(g), Maybe.default(&2, U32, List.get(&2, U32, ids0, 0n), 0)), Maybe.default(&2, U32, List.get(&2, U32, ids0, 0n), 0))
  +pid = Bool.pick(U32, Bool.and(U32.is_ge(t, 4), Bool.or(String.is_empty(focus), String.eq(focus, "mugen"))), sc.pin.id(pm), 0)
  +rows = sc.pinned.rows(pid, sc.pin.row(pm, sc.w(s)), rows0)
  +ids = sc.pinned.ids(pid, ids0)
  +out = String.concat(List.concat(&2, String, [["\u{1B}[?2026h\u{1B}[?25l"], sc.paint.rows(U32.to_nat(t), sc.sel.show(sc.z(s), sc.fd.paint(sc.fd(s), rows, (off2 + U32.from_nat(List.length(&2, String, rows)) : U32))), 1), sc.paint.rows(U32.to_nat(nl), lrows, (t + 1 : U32)),
    [sc.bx.out(sc.low.box(low)), sc.cursor((t + (sc.low.row(low) + 1 : U32) : U32), sc.low.col(low)), "\u{1B}[?25h\u{1B}[?2026l"]]))
  +s2 = sc.with.sp(s, Sp.sp.with.drawn(sc.sp(s), sc.bx.key(sc.low.box(low))))
  IO.bind(Unit, sc.S, IO.write(out), u => IO.pure(sc.S, sc.with.drawn(s2, g, ids, off2, an, nl, rows, pid)))

def sc.with.clean(+s: sc.S) -> sc.S:
  +m = sc.tm(s)
  sc.with.tm(s, sc.Tm{sc.tm.w(m), sc.tm.h(m), 0, sc.tm.mouse(m), sc.tm.low(m)})

# the lines under the chat only; all if their number changed, or the
# spellcheck's box did (what it covered drawn again)
def sc.draw.low.go(same: Bool, +s: sc.S, +low: sc.Low) -> IO(sc.S):
  match same:
    case True{}:
      +lrows = sc.low.rows(low)
      +nl = U32.from_nat(List.length(&2, String, lrows))
      +h = sc.h(s)
      +t = Bool.pick(U32, U32.is_gt(h, nl), (h - nl : U32), 0)
      +out = String.concat(List.concat(&2, String, [["\u{1B}[?2026h\u{1B}[?25l"], sc.paint.rows(U32.to_nat(nl), lrows, (t + 1 : U32)),
        [sc.bx.out(sc.low.box(low)), sc.cursor((t + (sc.low.row(low) + 1 : U32) : U32), sc.low.col(low)), "\u{1B}[?25h\u{1B}[?2026l"]]))
      IO.bind(Unit, sc.S, IO.write(out), u => IO.pure(sc.S, sc.with.clean(s)))
    case False{}:
      sc.draw.all(s)

def sc.draw.low(+s: sc.S) -> IO(sc.S):
  +low = sc.low(s)
  +nl = U32.from_nat(List.length(&2, String, sc.low.rows(low)))
  +same = Bool.and(U32.is_eq(nl, sc.tm.low(sc.tm(s))), String.eq(sc.bx.key(sc.low.box(low)), Sp.sp.drawn(sc.sp(s))))
  sc.draw.low.go(same, s, low)

def sc.draw.live(k: U32, +s: sc.S) -> IO(sc.S):
  match k:
    case 0:
      IO.pure(sc.S, s)
    case 1:
      sc.draw.low(s)
    case _:
      sc.draw.all(s)

# copy mode's screen (see Copy mode), drawn whole each time (its cursor is
# the point's): the copy's rows from the first shown, the region reversed,
# the lines under the chat as ever
def sc.draw.cp(+s: sc.S) -> IO(sc.S):
  +low = sc.low(s)
  +lrows = sc.low.rows(low)
  +nl = U32.from_nat(List.length(&2, String, lrows))
  +h = sc.h(s)
  +t = Bool.pick(U32, U32.is_gt(h, nl), (h - nl : U32), 0)
  +c = sc.cp.view(sc.cp(s), t)
  +m = sc.tm(s)
  +out = String.concat(List.concat(&2, String, [["\u{1B}[?2026h\u{1B}[?25l"], sc.paint.rows(U32.to_nat(t), sc.cp.shown(c, t), 1), sc.paint.rows(U32.to_nat(nl), lrows, (t + 1 : U32)),
    [sc.cursor(((sc.cp.py(c) - U32.min(sc.cp.py(c), sc.cp.top(c)) : U32) + 1 : U32), sc.cp.px(c)), "\u{1B}[?25h\u{1B}[?2026l"]]))
  IO.bind(Unit, sc.S, IO.write(out), u => IO.pure(sc.S, sc.with.tm(sc.with.cp(s, c), sc.Tm{sc.tm.w(m), sc.tm.h(m), 0, sc.tm.mouse(m), nl})))

def sc.draw.go(cp: Bool, +k: U32, +s: sc.S) -> IO(sc.S):
  match cp:
    case True{}:
      Bool.pick(IO(sc.S), U32.is_eq(k, 0), IO.pure(sc.S, s), sc.draw.cp(s))
    case False{}:
      sc.draw.live(k, s)

def sc.draw(+s: sc.S) -> IO(sc.S):
  sc.draw.go(sc.cp.on(sc.cp(s)), Bool.pick(U32, sc.u.done(sc.u(s)), 0, sc.tm.draw(sc.tm(s))), s)

# Entries ------------------------------------------------------------------------

# The chat keeps its newest 400 blocks, and of those before them the
# messages and answers (the user's, mugen's, the agents' reports: mugen's
# own, not an agent's tab's), so M-Up reaches every answer since the chat
# opened, past any number of tool calls; older ones the log gives (sc.Old).
def sc.keep.one(on: Bool, b: sc.Blk, rest: List<&2, sc.Blk>) -> List<&2, sc.Blk>:
  match on:
    case True{}:
      b <> rest
    case False{}:
      rest

def sc.keep.is(+b: sc.Blk) -> Bool:
  +k = sc.blk.kind(b)
  Bool.and(String.is_empty(sc.blk.who(b)), Bool.or(String.eq(k, "user"), Bool.or(String.eq(k, "mugen"), String.eq(k, "work"))))

def sc.keep.old(bs: List<&2, sc.Blk>) -> List<&2, sc.Blk>:
  match bs:
    case []:
      []
    case +b <> rest:
      sc.keep.one(sc.keep.is(b), b, sc.keep.old(rest))

def sc.keep(+bs: List<&2, sc.Blk>) -> List<&2, sc.Blk>:
  List.append(&2, sc.Blk, List.take(&2, sc.Blk, bs, 400n), sc.keep.old(List.drop(&2, sc.Blk, bs, 400n)))

def sc.tr.add(t: sc.Tr, +b: sc.Blk) -> sc.Tr:
  match t:
    case sc.Tr{bs, n, +o, i, a, g, x, d}:
      +k = sc.blk.n(b)
      sc.Tr{sc.keep(b <> bs), (n + 1 : U32), Bool.pick(U32, U32.is_eq(o, 0), 0, (o + k : U32)), i, sc.an.bump(a, o, k), g, x, d}

# a block more, at the chat's end (the view held where it is if scrolled
# up), with the local time it was logged at (0: none; one shows on the
# user's messages and mugen's answers, see Times)
def sc.add.at(+s: sc.S, +who: String, +kind: String, +text: String, +run: Bool, +at: Nat) -> sc.S:
  +at2 = Bool.pick(Nat, sc.stampable(who, kind), at, 0n)
  +dt = sc.stamp.dt.at(Nat.is_gt(at2, 0n), at2, sc.blks(s))
  +b = sc.blk.new.at(sc.tr.next(sc.tr(s)), who, kind, text, run, sc.now(s), sc.w(s), sc.home(s), at2, dt, sc.tint(s, who, kind, text))
  sc.dirty(sc.with.tr(s, sc.tr.add(sc.tr(s), b)), 2)

def sc.add(+s: sc.S, +who: String, +kind: String, +text: String, +run: Bool) -> sc.S:
  sc.add.at(s, who, kind, text, run, 0n)

def sc.attached(m: Maybe<&2, List<&2, sc.Blk>>, +s: sc.S, +who: String, +kind: String, +text: String) -> sc.S:
  match m:
    case Some{+bs}:
      sc.dirty(sc.with.blks(s, bs), 2)
    case None{}:
      sc.add(s, who, kind, text, False{})

# 0 a bell, 1 a tool starts, 2 a call (its result follows), 3 a result, 4 any
# other, 5 a page of help
def sc.put.k(+kind: String) -> Nat:
  Bool.pick(Nat, String.eq(kind, "bell"), 0n, Bool.pick(Nat, String.eq(kind, "run"), 1n,
    Bool.pick(Nat, String.eq(kind, "tool"), 2n, Bool.pick(Nat, String.eq(kind, "echo"), 3n, Bool.pick(Nat, String.eq(kind, "help"), 5n, 4n)))))

def sc.page.rows(bs: List<&2, sc.Blk>) -> U32:
  match bs:
    case []:
      0
    case +b <> rest:
      sc.blk.n(b)

# a page of help too long for the chat is read from its head, not its end:
# its title on the chat's second row, where M-Up puts an answer (the block's
# blank row is the first, the pinned prompt's). The view stays there as what
# comes next arrives; End goes on to the chat's end.
def sc.add.page(+s: sc.S, +who: String, +kind: String, +text: String) -> sc.S:
  +s1 = sc.add(s, who, kind, text, False{})
  +k = sc.page.rows(sc.blks(s1))
  Bool.pick(sc.S, sc.shows(sc.focus(s1), who), sc.with.off(s1, (k - U32.min(k, sc.ans.t(s1)) : U32)), s1)

def sc.put.chat(k: Nat, +s: sc.S, +who: String, +kind: String, +text: String, +at: Nat) -> sc.S:
  match k:
    case 1n:
      sc.add(s, who, "tool", text, True{})
    case 2n:
      sc.attached(sc.attach(sc.blks(s), sc.attach.v(sc.blks(s), who, text), who, text, "", sc.w(s), sc.home(s)), s, who, "tool", text)
    case 3n:
      sc.attached(sc.attach(sc.blks(s), sc.attach.v(sc.blks(s), who, ""), who, "", text, sc.w(s), sc.home(s)), s, who, "echo", text)
    case 5n:
      sc.add.page(s, who, kind, text)
    case _:
      sc.add.at(s, who, kind, text, False{}, at)

# The agent's tab --------------------------------------------------------------
#
# An agent's tab shows its whole log: as the tab opens, the end of the
# agent's log (docs/agent/NAME.jsonl: its last 128 KiB, Tail.bend
# ta.most, Store.bend st.agent.tail) is read into blocks of the tab's own
# (drawn as the chat reaches them), at once, and the rest is read in the
# background (sc.ag.rest: its lines but the tail's, parsed on all cores);
# when it comes (sc.AgRest), the tab's blocks are made again from the
# rest's entries, then the tail's and those the tab took meanwhile, each
# with the id it had, so the view held on a row stays there (and one at
# the chat's end stays at its end). What the agent does after joins them
# too; so Home there reaches its first message, however long it ran (the
# chat keeps only its last 400 blocks). The rest's lines, then the tail's,
# are the whole log's (Tail.bend's laws, LAWS.bend, proved in PROOF.bend):
# the tab, once the rest is in, is the whole log's, as when it was read
# whole at a switch (which, for a log of megabytes, held the screen for
# seconds). A switch while the rest is read starts a load of its own; an
# earlier load's rest, when it comes, is dropped (sc.ld.gen).

# a block not drawn yet
def sc.blk.raw(+id: U32, +who: String, +kind: String, +text: String, +run: Bool, +now: Nat, +tn: String) -> sc.Blk:
  sc.Blk{id, who, kind, text, "", True{}, run, now, 0, [], 0, 0n, False{}, tn}

def sc.blk.got(b: sc.Blk, +res: String) -> sc.Blk:
  match b:
    case sc.Blk{i, who, k, t, r, o, ru, t0, bw, rs, n, at, dt, tn}:
      sc.Blk{i, who, k, t, res, o, False{}, t0, 0, [], 0, at, dt, tn}

# sc.attach, the block not drawn
def sc.attach.raw(bs: List<&2, sc.Blk>, hit: Bool, +who: String, +text: String, +res: String) -> Maybe<&2, List<&2, sc.Blk>>:
  match bs hit:
    case Nil{} _:
      None{}
    case +b <> +rest True{}:
      Some{sc.blk.got(b, res) <> rest}
    case +b <> +rest False{}:
      sc.attach.more(sc.attach.raw(rest, sc.attach.v(rest, who, text), who, text, res), b)

def sc.ag.or(m: Maybe<&2, List<&2, sc.Blk>>, +b: sc.Blk, +bs: List<&2, sc.Blk>) -> List<&2, sc.Blk>:
  match m:
    case Some{+x}:
      x
    case None{}:
      b <> bs

# an entry of the agent's onto its blocks, as sc.put takes it (k: sc.put.k)
def sc.ag.step(k: Nat, +bs: List<&2, sc.Blk>, +id: U32, +who: String, +kind: String, +text: String, +now: Nat, +tn: String) -> List<&2, sc.Blk>:
  match k:
    case 0n:
      bs
    case 1n:
      sc.blk.raw(id, who, "tool", text, True{}, now, tn) <> bs
    case 2n:
      sc.ag.or(sc.attach.raw(bs, sc.attach.v(bs, who, text), who, text, ""), sc.blk.raw(id, who, "tool", text, False{}, now, tn), bs)
    case 3n:
      sc.ag.or(sc.attach.raw(bs, sc.attach.v(bs, who, ""), who, "", text), sc.blk.raw(id, who, "echo", text, False{}, now, tn), bs)
    case _:
      sc.blk.raw(id, who, kind, text, False{}, now, tn) <> bs

# the log's entries (oldest first) onto blocks (newest first), their ids
# from id on
def sc.ag.blks(rs: List<&2, St.st.Root>, +who: String, +tn: String, +id: U32, +bs: List<&2, sc.Blk>) -> List<&2, sc.Blk>:
  match rs:
    case []:
      bs
    case +r <> rest:
      +kind = St.st.root.kind(r)
      sc.ag.blks(rest, who, tn, (id + 1 : U32), sc.ag.step(sc.put.k(kind), bs, id, who, kind, St.st.root.text(r), 0n, tn))

def sc.ag.most() -> Nat:
  20000n

# an entry the tab took, kept while the rest is to come
def sc.ld.took(l: sc.Ld, +e: sc.AgE) -> sc.Ld:
  match l:
    case sc.LdOn{m, g, t, i, s}:
      sc.LdOn{m, g, t, i, e <> s}
    case l:
      l

# (The tab's state is changed in defs on sc.Tr alone: a def or a
# continuation takes at most 247 words, and sc.S with an sc.Tr and a few
# more held over a call is past that.)

# an entry onto the tab's blocks (kept too while the rest is to come)
def sc.ag.put.tr(+t: sc.Tr, +k: Nat, +who: String, +kind: String, +text: String, +now: Nat, +tn: String) -> sc.Tr:
  +id = sc.tr.next(t)
  +bs = sc.ag.step(k, sc.tr.abs(t), id, who, kind, text, now, tn)
  sc.tr.with.ld(sc.tr.took(sc.tr.with.abs(t, List.take(&2, sc.Blk, bs, sc.ag.most())), 1), sc.ld.took(sc.tr.ld(t), sc.AgE{k, id, kind, text, now, tn}))

# an entry of the loaded agent's: onto its tab's blocks too
def sc.ag.put(go: Bool, +k: Nat, +s: sc.S, +who: String, +kind: String, +text: String) -> sc.S:
  match go:
    case False{}:
      s
    case True{}:
      +tn = sc.tint(s, who, kind, text)
      sc.dirty(sc.with.tr(s, sc.ag.put.tr(sc.tr(s), k, who, kind, text, sc.now(s), tn)), 2)

# the entries the tab took while the rest was read, again (oldest first)
def sc.ag.again(es: List<&2, sc.AgE>, +who: String, +bs: List<&2, sc.Blk>) -> List<&2, sc.Blk>:
  match es:
    case []:
      bs
    case sc.AgE{k, id, kind, text, now, tn} <> rest:
      sc.ag.again(rest, who, sc.ag.step(k, bs, id, who, kind, text, now, tn))

def sc.put.go(bell: Bool, +k: Nat, +s: sc.S, +who: String, +kind: String, +text: String, +at: Nat) -> IO(sc.S):
  match bell:
    case True{}:
      IO.bind(Unit, sc.S, IO.write("\u{7}"), u => IO.pure(sc.S, s))
    case False{}:
      +ag = sc.tr.ag(sc.tr(s))
      IO.pure(sc.S, sc.ag.put(Bool.and(Bool.not(String.is_empty(ag)), String.eq(who, ag)), k, sc.put.chat(k, s, who, kind, text, at), who, kind, text))

# an entry the hub shows (k: sc.put.k), with the local time it was logged
# at (0: none)
def sc.put(+k: Nat, +s: sc.S, +who: String, +kind: String, +text: String, +at: Nat) -> IO(sc.S):
  sc.put.go(Nat.is_eq(k, 0n), k, sc.blind.learn(s, who, kind, text), who, kind, text, at)

# what the agent's tab needs before a draw: 0 nothing, 1 the log of the
# agent whose tab shows loaded (none or another's is), 2 the loaded one
# dropped (no agent's tab shows)
def sc.ag.want(+s: sc.S) -> Nat:
  +f = sc.focus(s)
  +ag = sc.tr.ag(sc.tr(s))
  +agent = Bool.not(Bool.or(String.is_empty(f), String.eq(f, "mugen")))
  Bool.pick(Nat, agent, Bool.pick(Nat, String.eq(f, ag), 0n, 1n), Bool.pick(Nat, String.is_empty(ag), 0n, 2n))

# the tab's colour: its log's first note says if the agent is blind (one
# of an earlier run), so only a tail that is the whole log can; else the
# hub's word
def sc.ag.tn(whole: Bool, +s: sc.S, +name: String, rs: List<&2, St.st.Root>) -> String:
  match whole:
    case True{}:
      sc.tint.log(s, name, rs)
    case False{}:
      sc.tint(s, name, "", "")

# the load numbered gen: its rest to come, unless the tail is the whole
# log (the tail's entries kept till then, and the first id they took)
def sc.ld.new(whole: Bool, +name: String, +gen: U32, +rs: List<&2, St.st.Root>, +tid: U32) -> sc.Ld:
  match whole:
    case True{}:
      sc.LdAll{name, gen}
    case False{}:
      sc.LdOn{name, gen, rs, tid, []}

# the tail read (whole: it is the whole log, no rest to come) into the
# tab's blocks, the load numbered gen
def sc.ag.shown.tr(+whole: Bool, +t: sc.Tr, +name: String, +rs: List<&2, St.st.Root>, +gen: U32, +tn: String) -> sc.Tr:
  +tid = sc.tr.next(t)
  +bs = sc.ag.blks(rs, name, tn, tid, [])
  sc.tr.with.ld(sc.tr.took(sc.tr.with.abs(t, List.take(&2, sc.Blk, bs, sc.ag.most())), U32.from_nat(List.length(&2, St.st.Root, rs))), sc.ld.new(whole, name, gen, rs, tid))

def sc.ag.shown(+whole: Bool, +s: sc.S, +name: String, +rs: List<&2, St.st.Root>, +gen: U32) -> sc.S:
  +tn = sc.ag.tn(whole, s, name, rs)
  sc.dirty(sc.with.tr(s, sc.ag.shown.tr(whole, sc.tr(s), name, rs, gen, tn)), 2)

# the whole log's colour: by its first entry, the rest's (or the tail's,
# if the rest has none)
def sc.ag.tn.of(+s: sc.S, +name: String, rs: List<&2, St.st.Root>, +tl: List<&2, St.st.Root>) -> String:
  match rs:
    case []:
      sc.tint.log(s, name, tl)
    case r <> rest:
      sc.tint.log(s, name, [r])

# the rest come (on: for the load under way): the tab's blocks made again,
# the rest's entries (ids past all taken), then the tail's and those taken
# since (with their own ids)
def sc.ag.merge.tr(+t: sc.Tr, +name: String, +rs: List<&2, St.st.Root>, +tn: String) -> sc.Tr:
  +l = sc.tr.ld(t)
  +b0 = sc.ag.blks(rs, name, tn, sc.tr.next(t), [])
  +b1 = sc.ag.blks(sc.ld.tail(l), name, tn, sc.ld.tid(l), b0)
  +b2 = sc.ag.again(List.reverse(&2, sc.AgE, sc.ld.since(l)), name, b1)
  sc.tr.with.ld(sc.tr.took(sc.tr.with.abs(t, List.take(&2, sc.Blk, b2, sc.ag.most())), U32.from_nat(List.length(&2, St.st.Root, rs))), sc.ld.done(l))

def sc.ag.merge(on: Bool, +s: sc.S, +name: String, +rs: List<&2, St.st.Root>) -> sc.S:
  match on:
    case False{}:
      s
    case True{}:
      +tn = sc.ag.tn.of(s, name, rs, sc.ld.tail(sc.tr.ld(sc.tr(s))))
      sc.dirty(sc.with.tr(s, sc.ag.merge.tr(sc.tr(s), name, rs, tn)), 2)

# whether a rest is the load's under way: its agent's, its number
def sc.ag.rest.on(+t: sc.Tr, +name: String, +gen: U32) -> Bool:
  +l = sc.tr.ld(t)
  Bool.and(sc.ld.pend(l), Bool.and(U32.is_eq(gen, sc.ld.gen(l)), String.eq(name, sc.ld.name(l))))

# an agent's log's rest, come from the background (sc.AgRest)
def sc.ag.rest.got(+s: sc.S, +name: String, +gen: U32, +rs: List<&2, St.st.Root>) -> sc.S:
  sc.ag.merge(sc.ag.rest.on(sc.tr(s), name, gen), s, name, rs)

# no agent's log loaded, nor its blocks
def sc.ag.drop.tr(+t: sc.Tr) -> sc.Tr:
  sc.tr.with.ld(sc.tr.with.abs(t, []), sc.ld.drop(sc.tr.ld(t)))

# the mugen dir (the history's file's)
def sc.mugen(+s: sc.S) -> String:
  String.reverse(String.drop(String.reverse(sc.cf.hfile(sc.cf(s))), 8n))

# the rest of an agent's log, read and parsed in the background, to the
# screen
def sc.ag.rest(me: Chan(sc.In), +dir: String, +name: String, +size: Nat, +m: Nat, +gen: U32) -> IO(Unit):
  IO.bind(List<&2, St.st.Root>, Unit, St.st.agent.rest(dir, name, size, m),
    rs => IO.bind(Result<&1, &1, sc.In, Unit>, Unit, Chan.send(sc.In, me, sc.AgRest{name, gen, rs}), r => IO.pure(Unit, Unit{})))

# the rest asked for, unless the tail was the whole log
def sc.ag.later(whole: Bool, +s: sc.S, +name: String, +size: Nat, +m: Nat, +gen: U32) -> IO(sc.S):
  match whole:
    case True{}:
      IO.pure(sc.S, s)
    case False{}:
      IO.bind(Unit, sc.S, IO.spawn(Unit, sc.ag.rest(sc.cf.me(sc.cf(s)), sc.mugen(s), name, size, m, gen)), u => IO.pure(sc.S, s))

# the tail read (none: no such agent, an empty tab)
def sc.ag.opened(m: Maybe<&2, St.st.Tail>, +s: sc.S, +name: String) -> IO(sc.S):
  match m:
    case Some{+tl}:
      +gen = (sc.ld.gen(sc.tr.ld(sc.tr(s))) + 1 : U32)
      +whole = Nat.is_eq(St.st.tail.from(tl), 0n)
      sc.ag.later(whole, sc.ag.shown(whole, s, name, St.st.tail.rs(tl), gen), name, St.st.tail.size(tl), St.st.tail.m(tl), gen)
    case None{}:
      IO.pure(sc.S, sc.ag.shown(True{}, s, name, [], (sc.ld.gen(sc.tr.ld(sc.tr(s))) + 1 : U32)))

def sc.ag.load(k: Nat, +s: sc.S) -> IO(sc.S):
  match k:
    case 1n:
      +name = sc.focus(s)
      IO.bind(Maybe<&2, St.st.Tail>, sc.S, St.st.agent.tail(sc.mugen(s), name, Ta.ta.most()), m => sc.ag.opened(m, s, name))
    case 2n:
      IO.pure(sc.S, sc.with.tr(s, sc.ag.drop.tr(sc.tr(s))))
    case _:
      IO.pure(sc.S, s)

# History -------------------------------------------------------------------------
#
# $MUGEN_DIR/history: an entry a line, as rlwrap kept it; one of many lines
# (or starting with a quote) as a JSON string.

def sc.hist.of(m: Maybe<&2, J.Json>, +l: String) -> String:
  match m:
    case Some{J.JStr{s}}:
      s
    case _:
      l

def sc.hist.line(+l: String) -> String:
  Bool.pick(String, String.starts_with(l, "\""), sc.hist.of(J.js.read(l), l), l)

def sc.hist.lines(ls: List<&2, String>, +acc: List<&2, String>) -> List<&2, String>:
  match ls:
    case []:
      acc
    case +l <> rest:
      sc.hist.lines(rest, Bool.pick(List<&2, String>, String.is_empty(l), acc, sc.hist.line(l) <> acc))

def sc.hist.got(r: Result<&1, &1, U32 & String, String>) -> List<&2, String>:
  match r:
    case Done{t}:
      List.take(&2, String, sc.hist.lines(String.lines(t), []), 2000n)
    case Fail{e}:
      []

def sc.hist.load(+path: String) -> IO(List<&2, String>):
  IO.bind(Result<&1, &1, U32 & String, String>, List<&2, String>, S.mu.read_file(path), r => IO.pure(List<&2, String>, sc.hist.got(r)))

def sc.hist.enc(+t: String) -> String:
  Bool.pick(String, Bool.or(String.contains(t, "\n"), String.starts_with(t, "\"")), J.js.write(J.JStr{t}), t)

# Keys --------------------------------------------------------------------------

def sc.send(+s: sc.S, +text: String) -> IO(Unit):
  E.ev.send(sc.hub(s), E.ev.Line{text})

# what the room for the chat is, about (for a page's scroll)
def sc.page(+s: sc.S) -> U32:
  +h = sc.h(s)
  +low = sc.tm.low(sc.tm(s))
  U32.max(1, Bool.pick(U32, U32.is_gt(h, (low + 2 : U32)), ((h - low : U32) - 2 : U32), 1))

# the most rows scrolled up (the top, whatever the chat's length: the
# drawing adds the screen's rows to it, which must not wrap a U32)
def sc.top() -> U32:
  1073741824

def sc.scroll(+s: sc.S, +up: Bool, +n: U32) -> sc.S:
  +o = sc.off(s)
  sc.dirty(sc.with.off(s, Bool.pick(U32, up, U32.min(sc.top(), Bool.pick(U32, U32.is_gt(o, (4294967295 - n : U32)), o, (o + n : U32))), (o - U32.min(o, n) : U32))), 2)

# leaving: asked of the hub, which says Bye once all is cut
def sc.quit(+s: sc.S) -> IO(sc.S):
  Bool.pick(IO(sc.S), sc.u.quit(sc.u(s)), IO.pure(sc.S, s),
    IO.bind(Unit, sc.S, sc.send(s, "/quit"), u => IO.pure(sc.S, sc.dirty(sc.with.hint(sc.with.quit(s), "leaving \u{2026}"), 1))))

# after an edit: the word the mouse pointed at forgotten (the box follows
# the cursor), the box Esc closed kept closed only while on the same word
# (the words are found again only when a box was closed: with none, 0, the
# answer is 0 whatever the word; finding them at each key was the whole
# input spellchecked a key, quadratic in a burst)
def sc.sp.shut.next(shut: Nat, +s: sc.S) -> Nat:
  match shut:
    case 0n:
      0n
    case 1n+p:
      +e = sc.ed(s)
      +k = Sp.sp.key.of(Sp.sp.target(sc.flags(s), String.length(D.ed.pre(e)), 0n))
      Bool.pick(Nat, Nat.is_eq(k, 1n+p), k, 0n)

def sc.sp.moved(+s: sc.S) -> sc.S:
  +sp = sc.sp(s)
  sc.with.sp(s, Sp.sp.with.shut(Sp.sp.with.mx(sp, 0n), sc.sp.shut.next(Sp.sp.shut(sp), s)))

# what an edit says under the chat: the mark set, a C-x waiting, else nothing
def sc.edit.say(+e: D.ed.Ed, +key: K.ky.Key) -> String:
  Bool.pick(String, D.ed.cx(e), P.pp.paint("2", "C-x- \u{b7} C-x C-x: the mark and the cursor swapped \u{b7} h: all of it the region \u{b7} u: undo \u{b7} C-g: none"),
    Bool.pick(String, Bool.and(D.ed.region.on(e), K.ky.is.ctrl(key, 64)), P.pp.paint("2", "mark set \u{b7} C-w cuts the region, M-w copies it, C-g: the mark off"), ""))

def sc.edit(+s: sc.S, +key: K.ky.Key) -> sc.S:
  +e = D.ed.key(sc.ed(s), key)
  sc.dirty(sc.with.hint(sc.sp.moved(sc.with.ed(s, e)), sc.edit.say(e, key)), 1)


def sc.mouse.say(on: Bool) -> String:
  match on:
    case True{}:
      "\u{1B}[?1000h\u{1B}[?1002h\u{1B}[?1003h\u{1B}[?1006h"
    case False{}:
      "\u{1B}[?1006l\u{1B}[?1003l\u{1B}[?1002l\u{1B}[?1000l"

# /mouse: the mouse's reports off (the terminal selects text) or on
def sc.mouse(+s: sc.S) -> IO(sc.S):
  +m = sc.tm(s)
  +on = Bool.not(sc.tm.mouse(m))
  do IO<sc.S>:
    Unit <- IO.write(sc.mouse.say(on))
    return sc.dirty(sc.with.hint(sc.with.tm(s, sc.Tm{sc.tm.w(m), sc.tm.h(m), sc.tm.draw(m), on, sc.tm.low(m)}),
      Bool.pick(String, on, "the mouse scrolls, opens blocks and copies what it drags over (/mouse gives it to the terminal)", "the terminal has the mouse now (/mouse for mugen's back)")), 1)

def sc.cmd.word(+t: String) -> String:
  Maybe.default(&2, String, List.get(&2, String, String.split(String.trim(t), ' '), 0n), "")

# a message or a command, sent: kept in the history; a command shown, a
# message once the hub logs it (it holds one sent while mugen works, which
# Up can take back). The chat stays where it is: at its end it follows the
# end, scrolled up it holds what is read (the user, 11-28: "have mugen
# respect the position I'm at (so no moving me to the end when I write
# something)"); M-> or End goes to the end.
def sc.sent(+s: sc.S, +t: String) -> IO(sc.S):
  +cmd = String.starts_with(String.trim(t), "/")
  +s1 = sc.with.hint(sc.with.ed(s, D.ed.sent(sc.ed(s))), "")
  do IO<sc.S>:
    Unit <- sc.send(s, t)
    a : Result<&1, &1, U32 & String, Nat> <- S.mu.append(sc.cf.hfile(sc.cf(s)), sc.hist.enc(t) ++ "\n", 0)
    return Bool.pick(sc.S, cmd, sc.add(s1, "", "say", "\u{203a} " ++ String.trim(t), False{}), sc.dirty(s1, 1))

# /image [path] on the draft's last line: the image (or the clipboard's)
# kept in the mugen dir (Pic.bend), a line naming it in its place, for the
# message being written to take; the rest of the draft kept
def sc.last.line(+t: String) -> String:
  Maybe.default(&2, String, List.get(&2, String, List.reverse(&2, String, String.lines(t)), 0n), "")

def sc.before.last(+t: String) -> String:
  +ls = String.lines(t)
  String.join(List.take(&2, String, ls, Nat.sub(List.length(&2, String, ls), 1n)), "\n")

def sc.img.is(+t: String) -> Bool:
  +l = String.trim(sc.last.line(t))
  Bool.or(String.eq(l, "/image"), String.starts_with(l, "/image "))

def sc.img.got(+s: sc.S, +t: String, +g: Pc.pc.Got) -> sc.S:
  +n = Pc.pc.got.name(g)
  +b = sc.before.last(t)
  +d = Bool.pick(String, String.is_empty(n), t, b ++ Bool.pick(String, String.is_empty(b), "", "\n") ++ Pc.pc.line(n) ++ "\n")
  sc.dirty(sc.with.hint(sc.with.ed(s, D.ed.set(sc.ed(s), d)), Pc.pc.got.note(g)), 1)

def sc.img.attach(+s: sc.S) -> IO(sc.S):
  +t = D.ed.text(sc.ed(s))
  IO.bind(Pc.pc.Got, sc.S, Pc.pc.attach(sc.mugen(s), sc.cf.home(sc.cf(s)), String.drop(String.trim(sc.last.line(t)), 6n)), g => IO.pure(sc.S, sc.img.got(s, t, g)))

# Your words -----------------------------------------------------------------------
#
# M-a (or a click on the box's + add row) on a word: added to your words
# (Spell.bend sp.dict, ~/.hunspell_en_US), or, one of yours already, taken
# out. /words lists them; /words add WORD... and /words rm WORD... change
# them. The file is read at each, and written whole (by a rename); the
# words changed are forgotten, so the next tick asks hunspell anew.

# the words file read: whether it was (or is not there: no words yet), its
# text, why not
type sc.Dr is Data:
  sc.Dr{ok: Bool, text: String, why: String}

def sc.dr.ok(d: sc.Dr) -> Bool:
  match d:
    case sc.Dr{o, t, w}:
      o

def sc.dr.text(d: sc.Dr) -> String:
  match d:
    case sc.Dr{o, t, w}:
      t

def sc.dr.why(d: sc.Dr) -> String:
  match d:
    case sc.Dr{o, t, w}:
      w

def sc.dict.path(+s: sc.S) -> String:
  sc.home(s) ++ Sp.sp.dict.file()

# an effect's error said: its text, or its number
def sc.why(+code: U32, +text: String) -> String:
  Bool.pick(String, String.is_empty(text), "error " ++ U32.show(code), text)

# the file not there (ENOENT) is no words yet
def sc.dr.fail(+code: U32, +text: String) -> sc.Dr:
  sc.Dr{U32.is_eq(code, 2), "", sc.why(code, text)}

def sc.dict.got(r: Result<&1, &1, U32 & String, String>) -> sc.Dr:
  match r:
    case Done{t}:
      sc.Dr{True{}, t, ""}
    case Fail{(code, text)}:
      sc.dr.fail(code, text)

def sc.dict.lines(+d: sc.Dr) -> List<&2, String>:
  Sp.sp.dict.lines(sc.dr.text(d))

def sc.say(+s: sc.S, +hint: String) -> sc.S:
  sc.dirty(sc.with.hint(s, hint), 1)

# a change written: the words it changed forgotten (asked anew), and said
def sc.words.saved(r: Result<&1, &1, U32 & String, Unit>, +s: sc.S, +x: Sp.sp.Dx, +say: String) -> sc.S:
  match r:
    case Done{u}:
      sc.say(sc.with.sp(s, Sp.sp.forget.all(Sp.sp.dx.done(x), sc.sp(s))), say)
    case Fail{(code, text)}:
      sc.say(s, "your words are as they were: ~/.hunspell_en_US can't be written (" ++ sc.why(code, text) ++ ")")

def sc.words.save(+s: sc.S, +x: Sp.sp.Dx, +say: String) -> IO(sc.S):
  IO.bind(Result<&1, &1, U32 & String, Unit>, sc.S, S.mu.save(sc.dict.path(s), Sp.sp.dict.text(Sp.sp.dx.lines(x)), 0), r => IO.pure(sc.S, sc.words.saved(r, s, x, say)))

def sc.quote(+w: String) -> String:
  "\u{ab}" ++ w ++ "\u{bb}"

# what M-a does: 0 adds the word, 1 takes it out, 2 nothing (the dictionary
# has it), 3 nothing (the file can't be read)
def sc.words.toggle.go(k: Nat, +s: sc.S, +w: String, +f: String, +ls: List<&2, String>, +why: String) -> IO(sc.S):
  match k:
    case 0n:
      sc.words.save(s, Sp.sp.dict.add([w], Sp.sp.dx.new(ls)), "\u{2713} " ++ sc.quote(f) ++ " added to your words \u{b7} M-a again takes it out")
    case 1n:
      sc.words.save(s, Sp.sp.dict.rm([w], Sp.sp.dx.new(ls)), sc.quote(f) ++ " taken out of your words \u{b7} M-a puts it back")
    case 2n:
      IO.pure(sc.S, sc.say(s, sc.quote(w) ++ " is in the dictionary already (M-a adds and takes out words of yours)"))
    case _:
      IO.pure(sc.S, sc.say(s, "~/.hunspell_en_US can't be read (" ++ why ++ "), so it is left as it is"))

def sc.words.toggle(+s: sc.S, +w: String, +dr: sc.Dr) -> IO(sc.S):
  +ls = sc.dict.lines(dr)
  +f = Sp.sp.dict.form(w)
  +mine = Sp.sp.dict.has(ls, f)
  +known = Sp.sp.known(sc.sp(s), w)
  +k = Bool.pick(Nat, Bool.not(sc.dr.ok(dr)), 3n, Bool.pick(Nat, mine, 1n, Bool.pick(Nat, known, 2n, 0n)))
  sc.words.toggle.go(k, s, w, f, ls, sc.dr.why(dr))

def sc.dict.w.text(m: Maybe<&2, Sp.sp.W>) -> Maybe<&2, String>:
  match m:
    case Some{w}:
      Some{Sp.sp.w.text(w)}
    case None{}:
      None{}

def sc.dict.word.of(m: Maybe<&2, Sp.sp.F>, +t: String, +cur: Nat) -> Maybe<&2, String>:
  match m:
    case Some{f}:
      Some{Sp.sp.f.text(f)}
    case None{}:
      sc.dict.w.text(Sp.sp.cur.word(t, cur))

# the word M-a is for: the red one the box is for (the mouse's, else the
# cursor's), else any the cursor is in or just after
def sc.dict.word(+s: sc.S) -> Maybe<&2, String>:
  +e = sc.ed(s)
  sc.dict.word.of(sc.sl.tgt(sc.low.sl(sc.low(s))), D.ed.text(e), String.length(D.ed.pre(e)))

def sc.words.key.go(m: Maybe<&2, String>, +s: sc.S) -> IO(sc.S):
  match m:
    case None{}:
      IO.pure(sc.S, sc.say(s, "M-a: put the cursor on a word (or the mouse on a red one) to add it to your words, or take it out"))
    case Some{+w}:
      IO.bind(Result<&1, &1, U32 & String, String>, sc.S, S.mu.read_file(sc.dict.path(s)), r => sc.words.toggle(s, w, sc.dict.got(r)))

# M-a, or a click on the box's + add row
def sc.words.key(+s: sc.S) -> IO(sc.S):
  sc.words.key.go(sc.dict.word(s), s)

# what a change said: the words changed, those left
def sc.words.said(+x: Sp.sp.Dx, +did: String, +left: String) -> String:
  +d = Sp.sp.dx.done(x)
  +l = Sp.sp.dx.left(x)
  +a = Bool.pick(String, List.is_empty(&2, String, d), "", did ++ String.join(d, ", "))
  +b = Bool.pick(String, List.is_empty(&2, String, l), "", Bool.pick(String, List.is_empty(&2, String, d), "", " \u{b7} ") ++ left ++ String.join(l, ", "))
  a ++ b

def sc.words.change(none: Bool, +s: sc.S, +x: Sp.sp.Dx, +say: String) -> IO(sc.S):
  match none:
    case True{}:
      IO.pure(sc.S, sc.say(s, say))
    case False{}:
      sc.words.save(s, x, say)

def sc.words.apply(+s: sc.S, +x: Sp.sp.Dx, +say: String) -> IO(sc.S):
  sc.words.change(List.is_empty(&2, String, Sp.sp.dx.done(x)), s, x, say)

# a change made, if the file was read (else none: it would be lost)
def sc.words.edit(ok: Bool, +s: sc.S, +x: Sp.sp.Dx, +say: String, +why: String) -> IO(sc.S):
  match ok:
    case True{}:
      sc.words.apply(s, x, say)
    case False{}:
      IO.pure(sc.S, sc.say(s, "~/.hunspell_en_US can't be read (" ++ why ++ "), so it is left as it is"))

# /words's page: your words, or how to have some
def sc.words.page(+dr: sc.Dr) -> String:
  +ws = Sp.sp.dict.words(sc.dict.lines(dr))
  +n = List.length(&2, String, ws)
  Bool.pick(String, Bool.not(sc.dr.ok(dr)), "Your words: `~/.hunspell_en_US` can't be read (" ++ sc.dr.why(dr) ++ ").",
    Bool.pick(String, Nat.is_eq(n, 0n), "No words of yours yet. `M-a` on a red word adds it, `/words add WORD\u{2026}` any word; they go in `~/.hunspell_en_US`.",
      "## Your words (" ++ Nat.show(n) ++ ", in ~/.hunspell_en_US)\n" ++ String.join(ws, ", ") ++ "\n\n`M-a` on one of them takes it out, as `/words rm WORD\u{2026}` does."))

# /words: 0 the list, 1 add, 2 rm, 3 neither
def sc.words.cmd.go(k: Nat, +s: sc.S, +ws: List<&2, String>, +dr: sc.Dr) -> IO(sc.S):
  match k:
    case 0n:
      IO.pure(sc.S, sc.add(s, "", "help", sc.words.page(dr), False{}))
    case 1n:
      +x = Sp.sp.dict.add(ws, Sp.sp.dx.new(sc.dict.lines(dr)))
      sc.words.edit(sc.dr.ok(dr), s, x, sc.words.said(x, "\u{2713} added to your words: ", "already yours (or no word): "), sc.dr.why(dr))
    case 2n:
      +x = Sp.sp.dict.rm(ws, Sp.sp.dx.new(sc.dict.lines(dr)))
      sc.words.edit(sc.dr.ok(dr), s, x, sc.words.said(x, "taken out of your words: ", "not yours: "), sc.dr.why(dr))
    case _:
      IO.pure(sc.S, sc.say(s, "/words alone lists your words; /words add WORD\u{2026} and /words rm WORD\u{2026} change them"))

def sc.nonempty(xs: List<&2, String>) -> List<&2, String>:
  match xs:
    case []:
      []
    case +x <> rest:
      List.append(&2, String, Bool.pick(List<&2, String>, String.is_empty(x), [], [x]), sc.nonempty(rest))

# /words [add|rm WORD...]
def sc.words.cmd(+s: sc.S, +arg: String) -> IO(sc.S):
  +ts = sc.nonempty(String.split(arg, ' '))
  +verb = Maybe.default(&2, String, List.get(&2, String, ts, 0n), "")
  +ws = List.drop(&2, String, ts, 1n)
  +some = Bool.not(List.is_empty(&2, String, ws))
  +k = Bool.pick(Nat, List.is_empty(&2, String, ts), 0n, Bool.pick(Nat, Bool.and(some, String.eq(verb, "add")), 1n, Bool.pick(Nat, Bool.and(some, String.eq(verb, "rm")), 2n, 3n)))
  IO.bind(Result<&1, &1, U32 & String, String>, sc.S, S.mu.read_file(sc.dict.path(s)), r => sc.words.cmd.go(k, s, ws, sc.dict.got(r)))

# Enter: a "\" before the cursor at the text's end is a new line; an empty
# text, nothing; /mouse, /image, /spell, /words and /model alone are the
# screen's; else sent
def sc.enter.k(+s: sc.S) -> Nat:
  +e = sc.ed(s)
  +t = D.ed.text(e)
  +tr = String.trim(t)
  Bool.pick(Nat, Bool.and(String.is_empty(D.ed.post(e)), String.starts_with(D.ed.pre(e), "\\")), 0n,
    Bool.pick(Nat, String.is_empty(tr), 1n, Bool.pick(Nat, String.eq(tr, "/mouse"), 2n, Bool.pick(Nat, sc.img.is(t), 4n,
      Bool.pick(Nat, String.eq(sc.cmd.word(t), "/spell"), 5n, Bool.pick(Nat, String.eq(sc.cmd.word(t), "/words"), 6n,
        Bool.pick(Nat, String.eq(tr, "/model"), 7n,
          Bool.pick(Nat, Bool.or(String.eq(tr, "/compactor"), String.eq(tr, "/summaries")), 8n, 3n))))))))

# /spell [on|off]: the spellcheck on or off (alone: switched)
def sc.spell.cmd(+s: sc.S, +arg: String) -> sc.S:
  +sp = sc.sp(s)
  +on = Bool.pick(Bool, String.eq(arg, "on"), True{}, Bool.pick(Bool, String.eq(arg, "off"), False{}, Bool.not(Sp.sp.on(sp))))
  +ok = Bool.or(String.is_empty(arg), Bool.or(String.eq(arg, "on"), String.eq(arg, "off")))
  +say = Bool.pick(String, on, "spellcheck on: point at a red-underlined word, or put the cursor on it, for suggestions \u{b7} M-s fixes it, M-S all, M-a adds it to your words", "spellcheck off (/spell on brings it back)")
  Bool.pick(sc.S, ok, sc.dirty(sc.with.hint(sc.with.sp(s, Sp.sp.with.on(sp, on)), say), 2), sc.dirty(sc.with.hint(s, "/spell takes on or off"), 1))

def sc.enter(k: Nat, +s: sc.S) -> IO(sc.S):
  match k:
    case 0n:
      +e = sc.ed(s)
      IO.pure(sc.S, sc.dirty(sc.with.ed(s, D.ed.with(e, "\n" ++ D.ed.tail(D.ed.pre(e)), "")), 1))
    case 1n:
      IO.pure(sc.S, s)
    case 2n:
      sc.mouse(sc.with.ed(s, D.ed.sent(sc.ed(s))))
    case 4n:
      sc.img.attach(s)
    case 5n:
      +t = String.trim(D.ed.text(sc.ed(s)))
      IO.pure(sc.S, sc.spell.cmd(sc.with.ed(s, D.ed.sent(sc.ed(s))), String.trim(String.drop(t, 6n))))
    case 6n:
      +t = String.trim(D.ed.text(sc.ed(s)))
      sc.words.cmd(sc.with.ed(s, D.ed.sent(sc.ed(s))), String.trim(String.drop(t, 6n)))
    case 7n:
      IO.pure(sc.S, sc.dirty(sc.with.hint(sc.with.md(sc.with.ed(s, D.ed.sent(sc.ed(s))), Nat.add(1n, Em.em.model.index(sc.st.model(sc.st(s))))), ""), 2))
    case 8n:
      IO.pure(sc.S, sc.dirty(sc.with.hint(sc.with.md(sc.with.ed(s, D.ed.sent(sc.ed(s))), Nat.add(100n, Em.em.compactor.index(sc.st.compactor(sc.st(s))))), ""), 2))
    case _:
      sc.sent(s, D.ed.text(sc.ed(s)))

# C-c: the input cleared (C-y brings it back), or, empty, leaving
def sc.ctrl.c(+s: sc.S) -> IO(sc.S):
  +e = sc.ed(s)
  Bool.pick(IO(sc.S), D.ed.is.empty(e), sc.quit(s),
    IO.pure(sc.S, sc.dirty(sc.with.hint(sc.with.ed(s, D.ed.cut.with(e, "", "", D.ed.text(e))), "cleared (C-y brings it back) \u{b7} C-c again leaves"), 1)))

# Esc: twice within 0.8 s leaves
def sc.esc(+s: sc.S) -> IO(sc.S):
  +now = sc.now(s)
  +last = sc.u.esc(sc.u(s))
  Bool.pick(IO(sc.S), Bool.and(Nat.is_gt(last, 0n), Nat.is_le(Nat.sub(now, last), 800n)), sc.quit(s),
    IO.pure(sc.S, sc.dirty(sc.with.hint(sc.with.esc(s, now), "Esc again leaves mugen"), 1)))

def sc.tab(+s: sc.S) -> sc.S:
  +e = D.ed.complete(sc.ed(s))
  +ms = D.ed.matches(e)
  sc.dirty(sc.with.hint(sc.with.ed(s, e), Bool.pick(String, Nat.is_gt(List.length(&2, String, ms), 1n), String.join(ms, "  "), "")), 1)

# Tab after /words rm: a word of yours completed (the text's last word)
def sc.tab.words(+s: sc.S, +ws: List<&2, String>) -> sc.S:
  +e = sc.ed(s)
  +t = D.ed.text(e)
  +p = Maybe.default(&2, String, List.get(&2, String, List.reverse(&2, String, String.split(t, ' ')), 0n), "")
  +head = String.take(t, Nat.sub(String.length(t), String.length(p)))
  +ms = D.ed.starting(ws, p)
  +n = List.length(&2, String, ms)
  +first = Maybe.default(&2, String, List.get(&2, String, ms, 0n), p)
  +t2 = Bool.pick(String, Nat.is_eq(n, 0n), t, head ++ Bool.pick(String, Nat.is_eq(n, 1n), first ++ " ", D.ed.prefix(ms, first)))
  +say = Bool.pick(String, Nat.is_gt(n, 1n), String.join(ms, "  "), Bool.pick(String, Nat.is_eq(n, 0n), "no word of yours starts with " ++ sc.quote(p), ""))
  sc.say(sc.with.ed(s, D.ed.set(e, t2)), say)

# Tab: 1 after /words rm (the file read), 0 any other
def sc.tab.k(+s: sc.S) -> Nat:
  Bool.pick(Nat, String.starts_with(D.ed.text(sc.ed(s)), "/words rm "), 1n, 0n)

def sc.tab.go(k: Nat, +s: sc.S) -> IO(sc.S):
  match k:
    case 1n:
      IO.bind(Result<&1, &1, U32 & String, String>, sc.S, S.mu.read_file(sc.dict.path(s)), r => IO.pure(sc.S, sc.tab.words(s, Sp.sp.dict.words(sc.dict.lines(sc.dict.got(r))))))
    case _:
      IO.pure(sc.S, sc.tab(s))

def sc.blk.n.of(bs: List<&2, sc.Blk>, +id: U32) -> U32:
  match bs:
    case []:
      0
    case +b <> rest:
      Bool.pick(U32, U32.is_eq(sc.blk.id(b), id), sc.blk.n(b), sc.blk.n.of(rest, id))

def sc.newest(bs: List<&2, sc.Blk>) -> U32:
  match bs:
    case []:
      0
    case +b <> rest:
      sc.blk.id(b)

# a click on a block's row opens it, or folds it. Its header stays where it
# is on the screen (the rows scrolled up grow or shrink with it), unless it
# is the last block and the chat follows its end.
def sc.click(+s: sc.S, +y: U32) -> sc.S:
  +ids = sc.tr.ids(sc.tr(s))
  +m = List.get(&2, U32, ids, U32.to_nat((y - 1 : U32)))
  +id = Maybe.default(&2, U32, m, 0)
  +bs = sc.vw(s)
  +bs2 = sc.toggle(bs, sc.toggle.v(bs, id), id, sc.w(s), sc.home(s))
  +n0 = sc.blk.n.of(bs, id)
  +n1 = sc.blk.n.of(bs2, id)
  +o = sc.off(s)
  +follow = Bool.and(U32.is_eq(o, 0), U32.is_eq(sc.newest(bs), id))
  +o2 = Bool.pick(U32, follow, 0, Bool.pick(U32, U32.is_ge(n1, n0), (o + (n1 - n0 : U32) : U32), (o - U32.min(o, (n0 - n1 : U32)) : U32)))
  Bool.pick(sc.S, Bool.or(U32.is_eq(y, 0), Maybe.is_none(&2, U32, m)), s, sc.dirty(sc.with.off(sc.with.vw(s, bs2), o2), 2))

def sc.all(+s: sc.S) -> sc.S:
  +bs = sc.vw(s)
  sc.dirty(sc.with.vw(s, sc.open.all(bs, sc.any.closed(bs), sc.w(s), sc.home(s))), 2)

# what a key does: 0 an edit, 1 Enter, 2 C-c, 3 C-d, 4 C-g, 5 C-s, 6 M-o (or C-o,
# tmux's prefix where it is set so),
# 7 C-l, 8 Esc, 9 Tab, 10 PgUp, 11 PgDn, 12 M-< or Home on an empty input,
# 13 M-> or End on an empty input, 14 the wheel up, 15 down, 16 a press, 17
# nothing, 18 a drag, 19 a let go, 20 Up on an empty input with messages
# waiting, 21 M-Left and 22 M-Right with tabs shown, 23 M-s, 24 M-S, 25 M-1
# to M-9 (the spellcheck's), 27 Shift-Tab (the speed, round), 28 the mouse moved
# (no button held), 29 M-a (a word to your words, or out), 30 M-? (/help),
# 31 M-Up, M-p or M-{ (mugen's answer before), 32 M-Down, M-n or M-} (the
# one after), 35 M-m (plan or auto), 36 M-e (emacs mode on or off); 37 is
# a key of the input's while an Emacs writes it (sc.em.gate); 39 C-SPC on an
# empty input, or C-x o: copy mode (see Copy mode).
# While searching, Enter, C-g, Esc and Shift-Tab are the search's.
#
# Emacs's (2026-11-12): with the mark set, C-g sets it off (it stops mugen
# with none), 33 C-w cuts the region and 34 M-w copies it (to the clipboard
# too, as a drag's copy); M-< and M-> go to the input's start and end, and
# to the chat's top and end only on an empty input; after C-x, every key is
# the input's (C-x C-x, C-x h, C-x u).
def sc.key.k(key: K.ky.Key, +find: Bool, +empty: Bool, +back: Bool, +tabs: Bool, +mk: Bool) -> Nat:
  match key:
    case K.ky.Nav{1, 2}:
      31n
    case K.ky.Nav{2, 2}:
      32n
    case K.ky.Nav{1, m}:
      Bool.pick(Nat, Bool.and(back, Bool.and(empty, Bool.not(find))), 20n, 0n)
    case K.ky.Nav{4, 2}:
      Bool.pick(Nat, tabs, 21n, 0n)
    case K.ky.Nav{3, 2}:
      Bool.pick(Nat, tabs, 22n, 0n)
    case K.ky.Enter{}:
      Bool.pick(Nat, find, 0n, 1n)
    case K.ky.Ctrl{99}:
      2n
    case K.ky.Ctrl{100}:
      Bool.pick(Nat, empty, 3n, 0n)
    case K.ky.Ctrl{103}:
      Bool.pick(Nat, Bool.or(find, mk), 0n, 4n)
    case K.ky.Ctrl{119}:
      Bool.pick(Nat, mk, 33n, 0n)
    case K.ky.Meta{119}:
      Bool.pick(Nat, mk, 34n, 0n)
    case K.ky.Ctrl{115}:
      5n
    case K.ky.Ctrl{111}:
      6n
    case K.ky.Meta{111}:
      6n
    case K.ky.Ctrl{108}:
      7n
    case K.ky.Esc{}:
      Bool.pick(Nat, find, 0n, 8n)
    case K.ky.Tab{}:
      9n
    case K.ky.Nav{7, m}:
      10n
    case K.ky.Nav{8, m}:
      11n
    case K.ky.Meta{60}:
      Bool.pick(Nat, empty, 12n, 0n)
    case K.ky.Meta{62}:
      Bool.pick(Nat, empty, 13n, 0n)
    case K.ky.Nav{6, m}:
      Bool.pick(Nat, empty, 13n, 0n)
    case K.ky.Nav{5, m}:
      Bool.pick(Nat, empty, 12n, 0n)
    case K.ky.BackTab{}:
      Bool.pick(Nat, find, 0n, 27n)
    case K.ky.Meta{115}:
      23n
    case K.ky.Meta{83}:
      24n
    case K.ky.Meta{97}:
      29n
    case K.ky.Meta{63}:
      30n
    case K.ky.Meta{112}:
      31n
    case K.ky.Meta{110}:
      32n
    case K.ky.Meta{123}:
      31n
    case K.ky.Meta{125}:
      32n
    case K.ky.Meta{109}:
      35n
    case K.ky.Meta{101}:
      36n
    case K.ky.Meta{113}:
      40n
    case K.ky.Ctrl{64}:
      Bool.pick(Nat, Bool.and(empty, Bool.not(find)), 39n, 0n)
    case K.ky.Meta{+c}:
      Bool.pick(Nat, P.pp.in(c, 49, 57), 25n, 0n)
    case K.ky.Mouse{35, x, y, up}:
      28n
    case K.ky.Mouse{64, x, y, up}:
      14n
    case K.ky.Mouse{65, x, y, up}:
      15n
    case K.ky.Mouse{0, x, y, False{}}:
      16n
    case K.ky.Mouse{0, x, y, True{}}:
      19n
    case K.ky.Mouse{32, x, y, up}:
      18n
    case K.ky.Mouse{b, x, y, up}:
      17n
    case K.ky.Focus{on}:
      17n
    case K.ky.Other{}:
      17n
    case _:
      0n

def sc.mouse.y(key: K.ky.Key) -> U32:
  match key:
    case K.ky.Mouse{b, x, y, up}:
      y
    case _:
      0

def sc.mouse.x(key: K.ky.Key) -> U32:
  match key:
    case K.ky.Mouse{b, x, y, up}:
      x
    case _:
      0

# a drag: the selection grows (drawn anew); none begun, nothing
def sc.drag(+s: sc.S, +x: U32, +y: U32) -> sc.S:
  +z = sc.z(s)
  Bool.pick(sc.S, sc.sel.on(z), sc.dirty(sc.with.z(s, sc.sel.drag(z, x, y)), 2), s)

# what a let go does: 0 nothing (no press), 1 a click, 2 a copy
def sc.up.k(+z: sc.Sel) -> Nat:
  Bool.pick(Nat, sc.sel.on(z), Bool.pick(Nat, sc.sel.moved(z), 2n, 1n), 0n)

# the room for the chat, as last drawn
def sc.cp.room(+s: sc.S) -> U32:
  +h = sc.h(s)
  +l = sc.tm.low(sc.tm(s))
  Bool.pick(U32, U32.is_gt(h, l), (h - l : U32), 1)

# Questions -----------------------------------------------------------------------
#
# mugen's questions in its answers, quoted into the input to be answered
# under, as mugen-app does (the user, 12-05: "In mugen (terminal version) I
# want to be able to navigate to a question (either with point or a mouse
# click) and have that question be quoted in the edit text box for an easy
# copy-paste substitute. Similar to what mugen-app already does."; Ask.bend
# finds them, and what an answer does to the input). A click on a line of a
# question puts its quote in the input ("> " and the question, mugen-app's),
# the cursor on the line under it, where the answer goes; a click on an
# answer it offers (an item of the list under it) puts the quote and that
# answer, and the same click again takes them back out. In copy mode the
# point does it: M-p and M-n (M-Up, M-Down, M-{, M-}) take it to the
# question before and after, Enter (with no region) or > quotes the one it
# is on (or puts the answer it is on), 1 to 9 put the answer of that number,
# 0 the quote alone; each leaves copy mode, for the answer to be written.
# M-q goes into copy mode on the nearest question above.

# the ids of the blocks on the copy's rows
def sc.cp.ids(c: sc.Cp) -> List<&2, U32>:
  match c:
    case sc.Cp{on, rs, n, tp, py, px, gx, mk, my, mx, dr, dy, ci}:
      ci

# the block of this id, if the chat has it (a loop, the first kept)
def sc.blk.by(bs: List<&2, sc.Blk>, +id: U32, +got: Maybe<&2, sc.Blk>) -> Maybe<&2, sc.Blk>:
  match bs:
    case []:
      got
    case +b <> rest:
      sc.blk.by(rest, id, Bool.pick(Maybe<&2, sc.Blk>, Bool.and(Maybe.is_none(&2, sc.Blk, got), U32.is_eq(sc.blk.id(b), id)), Some{b}, got))

# whether it is an answer (mugen's, or an agent's): where questions are
def sc.ak.ans(m: Maybe<&2, sc.Blk>) -> Bool:
  match m:
    case None{}:
      False{}
    case Some{b}:
      String.eq(sc.blk.kind(b), "mugen")

# a row's wrap (sc.wrap.go): 0 a line of its own, else it goes on the row before
def sc.ak.wk(r: String) -> Nat:
  sc.wr.k(sc.wrap.go(r, ""))

def sc.ak.id1(ds: List<&2, U32>) -> U32:
  match ds:
    case []:
      0
    case i <> t:
      i

# how many rows up from row r its line began (rs and is from row r up: on,
# still in the line)
def sc.ak.up(rs: List<&2, String>, ds: List<&2, U32>, on: Bool, +id: U32, +c: Nat) -> Nat:
  match rs ds on:
    case Con{x, t} Con{i, +u} True{}:
      +go = Bool.and(Bool.not(Nat.is_eq(sc.ak.wk(x), 0n)), U32.is_eq(sc.ak.id1(u), id))
      sc.ak.up(t, u, go, id, Bool.pick(Nat, go, 1n+c, c))
    case _ _ _:
      c

# a row's text as the line has it: past the prefix of a row it wrapped onto
def sc.ak.piece(+r: String) -> String:
  P.pp.snd(P.pp.take(P.pp.clean(r), sc.wr.pw(sc.wrap.go(r, ""))))

# whether the next row goes on the line: it wraps, and is of its block
def sc.ak.goes(rs: List<&2, String>, ds: List<&2, U32>, +id: U32) -> Bool:
  match rs ds:
    case Con{x, t} Con{i, u}:
      Bool.and(Bool.not(Nat.is_eq(sc.ak.wk(x), 0n)), U32.is_eq(i, id))
    case _ _:
      False{}

# the line from its first row down, its rows joined (on: still in it)
def sc.ak.down(rs: List<&2, String>, ds: List<&2, U32>, on: Bool, +id: U32, +acc: String) -> String:
  match rs ds on:
    case Con{x, +t} Con{i, +u} True{}:
      sc.ak.down(t, u, sc.ak.goes(t, u, id), id, acc ++ " " ++ sc.ak.piece(x))
    case _ _ _:
      acc

# a line of the chat: its block's id, its rows joined
type sc.Ln is Data:
  sc.Ln{id: U32, text: String}

def sc.ak.line.text(l: sc.Ln) -> String:
  match l:
    case sc.Ln{id, t}:
      t

# the line row r (from 0) is on, of the rows (top down) and their blocks' ids
def sc.ak.line(+rs: List<&2, String>, +ds: List<&2, U32>, +r: Nat) -> sc.Ln:
  +id = Maybe.default(&2, U32, List.get(&2, U32, ds, r), 0)
  +k = Nat.add(r, 1n)
  +up = sc.ak.up(List.reverse(&2, String, List.take(&2, String, rs, k)), List.reverse(&2, U32, List.take(&2, U32, ds, k)), True{}, id, 0n)
  +s0 = Nat.sub(r, up)
  sc.Ln{id, sc.ak.down(List.drop(&2, String, rs, s0), List.drop(&2, U32, ds, s0), True{}, id, "")}

def sc.ak.hit.in(ans: Bool, m: Maybe<&2, sc.Blk>, +line: String) -> Maybe<&2, Ak.ak.Hit>:
  match ans m:
    case True{} Some{+b}:
      Ak.ak.find(sc.blk.text(b), sc.blk.who(b), line)
    case _ _:
      None{}

# the question a line of the chat is of, or offers, if any
def sc.ak.hit(ln: sc.Ln, +bs: List<&2, sc.Blk>) -> Maybe<&2, Ak.ak.Hit>:
  match ln:
    case sc.Ln{id, +text}:
      +m = sc.blk.by(bs, id, None{})
      sc.ak.hit.in(sc.ak.ans(m), m, text)

def sc.ak.hit.k(m: Maybe<&2, Ak.ak.Hit>) -> Nat:
  match m:
    case None{}:
      10n
    case Some{h}:
      Ak.ak.hit.k(h)

# the input set as an answer leaves it (C-/ undoes it, as one change)
def sc.ak.set(+s: sc.S, +x: Ak.ak.Ed) -> sc.S:
  +e0 = sc.ed(s)
  +t = Ak.ak.ed.text(x)
  +at = Ak.ak.ed.at(x)
  sc.with.ed(s, D.ed.changed.on(True{}, e0, D.ed.with(e0, String.reverse(String.take(t, at)), String.drop(t, at)), 0n, False{}))

# what an answer put in says under the chat
def sc.ak.said(+a: String, +q: String, +t: String) -> String:
  Bool.pick(String, String.is_empty(a), P.pp.paint("1;36", "quoted") ++ P.pp.paint("2", " \u{b7} write your answer under the quote, Enter sends it"),
    Bool.pick(String, String.contains(t, q), P.pp.paint("1;36", "answered \u{ab}" ++ a ++ "\u{bb}") ++ P.pp.paint("2", " \u{b7} under its quote; Enter sends it"),
      P.pp.paint("2", "\u{ab}" ++ a ++ "\u{bb} taken back, and its quote")))

def sc.ak.give(m: Maybe<&2, String>, +s: sc.S, +h: Ak.ak.Hit, +k: Nat) -> sc.S:
  match m:
    case None{}:
      sc.dirty(sc.with.hint(s, P.pp.paint("1;33", "the question offers no answer " ++ Nat.show(k))), 1)
    case Some{+a}:
      +q = Ak.ak.hit.quote(h)
      +x = Ak.ak.answer(q, a, D.ed.text(sc.ed(s)))
      sc.dirty(sc.with.hint(sc.ak.set(s, x), sc.ak.said(a, q, Ak.ak.ed.text(x))), 2)

def sc.ak.put.go(em: Bool, +s: sc.S, +h: Ak.ak.Hit, +k: Nat) -> sc.S:
  match em:
    case True{}:
      sc.dirty(sc.with.hint(s, P.pp.paint("1;33", "Emacs writes the input now: M-e takes it back, then quote")), 1)
    case False{}:
      sc.ak.give(Ak.ak.pick(h, k), s, h, k)

# a question's answer (k from 1; 0 the quote alone) put in the input
def sc.ak.put(+s: sc.S, +h: Ak.ak.Hit, +k: Nat) -> sc.S:
  sc.ak.put.go(sc.emacs(s), s, h, k)

# A click on the chat's row y: on a question's line, or an answer's it
# offers, in an answer of mugen's, its quote (and that answer) into the
# input; else as ever (a block opened or folded). The chat's rows are
# gathered whole, as copy mode does, so a line wrapped past the screen's
# edge is read whole.
def sc.click.ask.at(m: Maybe<&2, Ak.ak.Hit>, +s: sc.S, +y: U32) -> sc.S:
  match m:
    case None{}:
      sc.click(s, y)
    case Some{+h}:
      sc.ak.put(s, h, Ak.ak.hit.k(h))

def sc.click.ask.on(on: Bool, +s: sc.S, +y: U32) -> sc.S:
  match on:
    case False{}:
      sc.click(s, y)
    case True{}:
      +focus = sc.focus(s)
      +g = sc.gather(sc.vw(s), True{}, sc.shows.head(sc.vw(s), focus), sc.top(), 0, [], [], sc.w(s), sc.home(s), focus)
      +t = sc.cp.room(s)
      +r = sc.cp.at.y(sc.cp.begin.of(g, sc.off(s), t), y, t)
      +bs = sc.g.bs(g)
      sc.click.ask.at(sc.ak.hit(sc.ak.line(sc.g.rows(g), sc.g.ids(g), U32.to_nat(r)), bs), sc.with.vw(s, bs), y)

def sc.click.ask(+s: sc.S, +y: U32) -> sc.S:
  +id = Maybe.default(&2, U32, List.get(&2, U32, sc.tr.ids(sc.tr(s)), U32.to_nat((y - U32.min(y, 1) : U32))), 0)
  +on = Bool.and(Bool.and(U32.is_gt(y, 0), U32.is_le(y, sc.cp.room(s))), sc.ak.ans(sc.blk.by(sc.vw(s), id, None{})))
  sc.click.ask.on(on, s, y)

# a click: on the pinned prompt (1) it scrolls there; on a question of
# mugen's, it is quoted in the input (see Questions); else it folds
def sc.click.at(k: Nat, +s: sc.S, +y: U32) -> sc.S:
  match k:
    case 1n:
      sc.to.pin(s)
    case _:
      sc.click.ask(s, y)

# what a copy says under the chat, from where sc.clip put it (x X's
# clipboard, t tmux's buffer, o the terminal's by OSC 52, none nowhere; v
# the terminal is VTE's, which drops OSC 52: then tmux's buffer is all)
def sc.copied(+n: Nat, +to: String) -> String:
  +what = Nat.show(n) ++ Bool.pick(String, Nat.is_eq(n, 1n), " line", " lines")
  +x = String.contains(to, "x")
  +t = String.contains(to, "t")
  +o = String.contains(to, "o")
  +v = String.contains(to, "v")
  +vte : String = "this terminal (VTE's: GNOME Terminal, Tilix...) drops OSC 52, and there is no X display for xclip"
  Bool.pick(String, x, P.pp.paint("1;32", "\u{2713} copied " ++ what ++ " to the clipboard"),
    Bool.pick(String, Bool.and(t, v), P.pp.paint("1;33", "! " ++ what ++ " in tmux's buffer only (C-b ] pastes it), not the clipboard: " ++ vte),
      Bool.pick(String, t, P.pp.paint("1;32", "\u{2713} copied " ++ what ++ " to tmux's buffer (the terminal's clipboard too, if it takes OSC 52)"),
        Bool.pick(String, Bool.and(o, Bool.not(v)), P.pp.paint("1;32", "\u{2713} sent " ++ what ++ " to the terminal's clipboard (by OSC 52, if it takes it)"),
          P.pp.paint("1;31", Bool.pick(String, o, "\u{2717} not copied: " ++ vte, "\u{2717} not copied: no X display for xclip, no tmux, no terminal"))))))
    ++ P.pp.paint("2", " \u{b7} Shift-drag selects with the terminal")

def sc.copied.of(o: S.mu.Out, +n: Nat) -> String:
  match o:
    case S.mu.Out{status, out, err}:
      sc.copied(n, out)

# C-w (cut) and M-w (copy) with the mark set: the region as emacs does it,
# and onto the clipboard too, as a drag's copy (sc.clip)
def sc.kill.copy(+s: sc.S, +key: K.ky.Key) -> IO(sc.S):
  +text = D.ed.region.text(sc.ed(s))
  +s1 = sc.edit(s, key)
  do IO<sc.S>:
    o : S.mu.Out <- S.mu.run("sh", ["-c", sc.clip()], text, 4096, 5000)
    return sc.dirty(sc.with.hint(s1, sc.copied.of(o, List.length(&2, String, P.pp.split(text)))), 1)

# the tabs: a click on one (column x, from 1), or M-Left / M-Right
def sc.tab.click(+s: sc.S, +x: U32) -> sc.S:
  +ags = sc.st.agents(sc.st(s))
  +ts = sc.tabs(ags, sc.focus(s))
  +x0 = (P.pp.vis(sc.status.base(s)) + 3 : U32)
  +c = (x - U32.min(x, 1) : U32)
  +m = Bool.pick(Maybe<&2, String>, U32.is_lt(c, x0), None{}, sc.tab.at(ts, (c - x0 : U32), ags))
  Bool.pick(sc.S, Maybe.is_none(&2, String, m), s, sc.with.focus(s, Maybe.default(&2, String, m, "all")))

def sc.tab.step(+s: sc.S, +fwd: Bool) -> sc.S:
  +ts = sc.tabs(sc.st.agents(sc.st(s)), sc.focus(s))
  +n = List.length(&2, String, ts)
  +i = sc.tab.index(ts, sc.tab.of(sc.focus(s)), 0n)
  +j = Bool.pick(Nat, fwd, Bool.pick(Nat, Nat.is_ge(Nat.add(i, 1n), n), 0n, Nat.add(i, 1n)), Bool.pick(Nat, Nat.is_eq(i, 0n), Nat.sub(n, 1n), Nat.sub(i, 1n)))
  Bool.pick(sc.S, Nat.is_eq(n, 0n), s, sc.with.focus(s, Maybe.default(&2, String, List.get(&2, String, ts, j), "all")))

# the screen row (from 1) of the status line, as drawn now
def sc.status.y(+s: sc.S) -> U32:
  +low = sc.low(s)
  +nl = U32.from_nat(List.length(&2, String, sc.low.rows(low)))
  +h = sc.h(s)
  +t = Bool.pick(U32, U32.is_gt(h, nl), (h - nl : U32), 0)
  (t + (sc.low.stat(low) + 1 : U32) : U32)

# the input set to a fix's text and cursor (the mouse's word forgotten)
def sc.sp.set(+s: sc.S, +x: Sp.sp.Ed, +hint: String) -> sc.S:
  +t = Sp.sp.ed.text(x)
  +c = Sp.sp.ed.cur(x)
  +e = sc.ed(s)
  sc.dirty(sc.with.hint(sc.with.sp(sc.with.ed(s, D.ed.with(e, String.reverse(String.take(t, c)), String.drop(t, c))), Sp.sp.with.shut(Sp.sp.with.mx(sc.sp(s), 0n), 0n)), hint), 1)

# the text and the cursor, for Spell's fixes
def sc.sp.ed(+s: sc.S) -> Sp.sp.Ed:
  +e = sc.ed(s)
  Sp.sp.Ed{D.ed.text(e), String.length(D.ed.pre(e))}

def sc.fix.one(m: Maybe<&2, String>, +s: sc.S, +f: Sp.sp.F, +i: Nat) -> sc.S:
  match m:
    case Some{r}:
      sc.sp.set(s, Sp.sp.fix(sc.sp.ed(s), f, i), "")
    case None{}:
      sc.dirty(sc.with.hint(s, "no suggestion " ++ Nat.show(Nat.add(i, 1n)) ++ " for \u{ab}" ++ Sp.sp.f.text(f) ++ "\u{bb}"), 1)

def sc.fix.go(m: Maybe<&2, Sp.sp.F>, +s: sc.S, +i: Nat) -> sc.S:
  match m:
    case Some{+f}:
      sc.fix.one(List.get(&2, String, Sp.sp.f.sugg(f), i), s, f, i)
    case None{}:
      sc.dirty(sc.with.hint(s, Bool.pick(String, Sp.sp.on(sc.sp(s)), "no misspelled word under the mouse or the cursor", "spellcheck off (/spell on)")), 1)

def sc.word.of(m: Maybe<&2, Nat>, +fs: List<&2, Sp.sp.F>) -> Nat:
  match m:
    case Some{+at}:
      Sp.sp.key.of(Sp.sp.over(fs, at))
    case None{}:
      0n

# the misspelled word at column x, row y of the screen: where it starts,
# plus 1 (0 none). The input's text starts at column 3, after the lambda.
def sc.word.at(+sl: sc.Sl, +x: U32, +y: U32) -> Nat:
  +y0 = sc.sl.y0(sl)
  +in = Bool.and(Bool.and(U32.is_ge(y, y0), U32.is_lt(y, (y0 + sc.sl.n(sl) : U32))), U32.is_ge(x, 3))
  +i = (sc.sl.top(sl) + (y - U32.min(y, y0) : U32) : U32)
  +m = Sp.sp.spot(sc.sl.rows(sl), sc.sl.sts(sl), i, (x - U32.min(x, 3) : U32))
  Bool.pick(Nat, in, sc.word.of(m, sc.sl.fs(sl)), 0n)

def sc.click.go(k: Nat, +s: sc.S, +sl: sc.Sl, +x: U32, +y: U32) -> IO(sc.S):
  match k:
    case 1n:
      IO.pure(sc.S, sc.fix.go(sc.sl.tgt(sl), s, U32.to_nat((y - U32.min(y, sc.bx.y(sc.sl.box(sl))) : U32))))
    case 2n:
      IO.pure(sc.S, sc.dirty(sc.with.sp(s, Sp.sp.with.shut(Sp.sp.with.mx(sc.sp(s), sc.word.at(sl, x, y)), 0n)), 1))
    case 3n:
      IO.pure(sc.S, s)
    case 4n:
      sc.words.key(s)
    case _:
      Bool.pick(IO(sc.S), U32.is_eq(y, sc.status.y(s)), IO.pure(sc.S, sc.dirty(sc.tab.click(s, x), 2)),
        IO.pure(sc.S, sc.click.at(Bool.pick(Nat, Bool.and(U32.is_eq(y, 1), Bool.not(U32.is_eq(sc.sel.pin(sc.z(s)), 0))), 1n, 0n), s, y)))

# what a click is: 1 on a suggestion in the box, 2 on a misspelled word
# of the input (its box opens: a phone has no pointer), 3 on the box's
# keys (nothing), 4 on its + add row (M-a), 0 any other (sc.up)
def sc.click.k(+sl: sc.Sl, +x: U32, +y: U32) -> Nat:
  +b = sc.sl.box(sl)
  +i = (y - U32.min(y, sc.bx.y(b)) : U32)
  +n = sc.bx.n(b)
  Bool.pick(Nat, sc.bx.on(b, x, y), Bool.pick(Nat, U32.is_lt((i + 2 : U32), n), 1n, Bool.pick(Nat, U32.is_eq((i + 2 : U32), n), 4n, 3n)),
    Bool.pick(Nat, Nat.is_eq(sc.word.at(sl, x, y), 0n), 0n, 2n))

def sc.up(k: Nat, +s: sc.S, +x: U32, +y: U32) -> IO(sc.S):
  match k:
    case 0n:
      IO.pure(sc.S, s)
    case 1n:
      +s1 = sc.with.z(s, sc.sel.off(sc.z(s)))
      +sl = sc.low.sl(sc.low(s1))
      sc.click.go(sc.click.k(sl, x, y), s1, sl, x, y)
    case _:
      +z = sc.z(s)
      +text = sc.sel.text(z)
      do IO<sc.S>:
        o : S.mu.Out <- S.mu.run("sh", ["-c", sc.clip()], text, 4096, 5000)
        return sc.dirty(sc.with.hint(sc.with.z(s, sc.sel.off(z)), sc.copied.of(o, List.length(&2, String, P.pp.split(text)))), 2)

# Esc with the box open closes it (and is no first Esc of two that leave)
def sc.esc.or(open: Bool, +s: sc.S) -> IO(sc.S):
  match open:
    case True{}:
      +tgt = sc.sl.tgt(sc.low.sl(sc.low(s)))
      IO.pure(sc.S, sc.dirty(sc.with.sp(s, Sp.sp.with.shut(sc.sp(s), Sp.sp.key.of(tgt))), 1))
    case False{}:
      sc.esc(s)

# M-s (i 0), M-1 to M-9: the word the box is for replaced by suggestion i
def sc.fix(+s: sc.S, +i: Nat) -> sc.S:
  sc.fix.go(sc.sl.tgt(sc.low.sl(sc.low(s))), s, i)

# M-S: every misspelled word of the input replaced by its first suggestion
def sc.fix.every(+s: sc.S) -> sc.S:
  +fs = sc.flags(s)
  +n = Sp.sp.fixable(fs)
  Bool.pick(sc.S, Nat.is_eq(n, 0n), sc.dirty(sc.with.hint(s, "no misspelled word with a suggestion"), 1),
    sc.sp.set(s, Sp.sp.fix.all(fs, sc.sp.ed(s)), "fixed " ++ Nat.show(n) ++ Bool.pick(String, Nat.is_eq(n, 1n), " word", " words")))

def sc.meta.c(key: K.ky.Key) -> U32:
  match key:
    case K.ky.Meta{c}:
      c
    case _:
      0

# M-m: plan mode, or back to auto (the hub's /plan and /auto); Shift-Tab
# did it till 0.24.0 (as in Claude Code, whose Alt-M does it too). The mode
# shows at once, the hub's state says it after.
def sc.mode.flip(+s: sc.S) -> IO(sc.S):
  +st = sc.st(s)
  +plan = Bool.not(sc.st.plan(st))
  +say = Bool.pick(String, plan, P.pp.paint("1;33", "plan mode") ++ P.pp.paint("2", ": mugen reads and proposes, changing nothing \u{b7} M-m: auto"),
    P.pp.paint("1;32", "auto mode") ++ P.pp.paint("2", ": mugen runs its tools as it needs them \u{b7} M-m: plan"))
  do IO<sc.S>:
    Unit <- sc.send(s, Bool.pick(String, plan, "/plan", "/auto"))
    return sc.dirty(sc.with.hint(sc.with.st(s, sc.st.with.plan(st, plan)), say), 1)

# Shift-Tab: the speed, round (Emacs.bend em.speed.next; from an Emacs,
# the one it names): slow, fast (the API's fast mode), slow, by the hub's
# /speed; the effort stays (/effort changes it). Till 0.25.0 Shift-Tab
# went round the effort. It shows at once (the status line's words after
# the model: "xhigh fast"), the hub's state says it after.
def sc.speed.say(+e: String, +sp: String) -> String:
  P.pp.paint("1;36", e ++ " " ++ sp) ++ P.pp.paint("2", ": " ++ Em.em.speed.feel(sp) ++ " \u{b7} Shift-Tab: " ++ e ++ " " ++ Em.em.speed.next(sp))

def sc.speed.to(ok: Bool, +s: sc.S, +sp: String) -> IO(sc.S):
  match ok:
    case True{}:
      +st = sc.st(s)
      do IO<sc.S>:
        Unit <- sc.send(s, "/speed " ++ sp)
        return sc.dirty(sc.with.hint(sc.with.st(s, sc.st.with.speed(st, sp)), sc.speed.say(sc.st.effort(st), sp)), 1)
    case False{}:
      IO.pure(sc.S, sc.dirty(sc.with.hint(s, "no speed " ++ sp ++ "; one of " ++ String.join(Em.em.speeds(), ", ")), 1))

def sc.speed(+s: sc.S, +to: String) -> IO(sc.S):
  +sp = Bool.pick(String, String.is_empty(to), Em.em.speed.next(sc.st.speed(sc.st(s))), to)
  Bool.pick(IO(sc.S), Em.em.gemini(sc.st.model(sc.st(s))),
    IO.pure(sc.S, sc.dirty(sc.with.hint(s, "Gemini has no fast mode (slow/fast is Claude's) \u{b7} /effort sets how long it thinks"), 1)),
    sc.speed.to(Em.em.known(Em.em.speeds(), sp), s, sp))

# Emacs --------------------------------------------------------------------------
#
# An Emacs (emacs/mugen.el, M-x mugen) asks through run/emacs/in
# (Emacs.bend); the hub hands each ask here as an sc.Emacs. Its messages are
# sent as the input's are (the history keeps them, a /command shows as one
# typed), whatever the input holds. In emacs mode (its drive on, or M-e
# once it said hello) it writes the input: the input shows its text as it
# comes (its drafts), the user's own kept aside. M-e, a key here that
# would change the input (sc.em.gate: typing takes it back, so mugen-web's
# typing is never lost either), the Emacs's drive off, its bye, or its
# process gone (looked at each tick) end it, and the user's text is back.
# While one drives, run/emacs/driven says "pid N".

# the input as the Emacs has it: its text, the cursor at
def sc.em.ed(+t: String, +at: Nat) -> D.ed.Ed:
  D.ed.with(D.ed.new([]), String.reverse(String.take(t, at)), String.drop(t, at))

def sc.em.with.pid(m: sc.Em, +p2: U32) -> sc.Em:
  match m:
    case sc.Em{p, o, w, t, a}:
      sc.Em{p2, o, w, t, a}

def sc.em.keep(m: sc.Em, +t2: String, +a2: Nat) -> sc.Em:
  match m:
    case sc.Em{p, o, w, t, a}:
      sc.Em{p, o, w, t2, a2}

# run/emacs/driven written (on) or gone
def sc.em.mark(on: Bool, +dir: String, +pid: U32) -> IO(Unit):
  match on:
    case True{}:
      IO.bind(Result<&1, &1, U32 & String, Unit>, Unit, S.mu.save(Em.em.driven(dir), "pid " ++ U32.show(pid) ++ "\n", 0), r => IO.pure(Unit, Unit{}))
    case False{}:
      IO.bind(Result<&1, &1, U32 & String, Unit>, Unit, S.mu.unlink(Em.em.driven(dir)), r => IO.pure(Unit, Unit{}))

def sc.em.say.on(+pid: U32) -> String:
  P.pp.paint("1;36", "emacs mode") ++ P.pp.paint("2", ": Emacs (pid " ++ U32.show(pid) ++ ") writes the input, C-c C-c there sends \u{b7} M-e takes it back")

# emacs mode on (was: it already is), for the Emacs of pid: the input its
# text, the user's kept aside; or off: the user's back. As it is, nothing.
def sc.em.go(on: Bool, was: Bool, +s: sc.S, +pid: U32) -> IO(sc.S):
  match on was:
    case True{} False{}:
      +m = sc.em(s)
      +s1 = sc.with.ed(sc.with.em(s, sc.Em{pid, True{}, sc.ed(s), sc.em.text(m), sc.em.at(m)}), sc.em.ed(sc.em.text(m), sc.em.at(m)))
      IO.bind(Unit, sc.S, sc.em.mark(True{}, sc.dir(s), pid), u => IO.pure(sc.S, sc.dirty(sc.with.hint(s1, sc.em.say.on(pid)), 2)))
    case False{} True{}:
      +m = sc.em(s)
      +s1 = sc.with.ed(sc.with.em(s, sc.Em{sc.em.pid(m), False{}, D.ed.new([]), sc.em.text(m), sc.em.at(m)}), sc.em.own(m))
      IO.bind(Unit, sc.S, sc.em.mark(False{}, sc.dir(s), 0), u => IO.pure(sc.S, sc.dirty(sc.with.hint(s1, "emacs mode off: the input is yours again"), 2)))
    case _ _:
      IO.pure(sc.S, s)

# M-e: emacs mode off, or on for the Emacs that came
def sc.em.toggle(+s: sc.S) -> IO(sc.S):
  +m = sc.em(s)
  +on = sc.em.on(m)
  +pid = sc.em.pid(m)
  Bool.pick(IO(sc.S), Bool.or(on, U32.is_gt(pid, 0)), sc.em.go(Bool.not(on), on, s, pid),
    IO.pure(sc.S, sc.dirty(sc.with.hint(s, "no Emacs is here: in Emacs, M-x mugen; then C-c C-e there (or M-e here) lets it write the input"), 1)))

# an Emacs gone (its bye, or its process ended): emacs mode off, if it
# was on, and no Emacs known
def sc.em.left(+s: sc.S, +why: String) -> IO(sc.S):
  do IO<sc.S>:
    +s1 : sc.S <- sc.em.go(False{}, sc.emacs(s), s, 0)
    return sc.dirty(sc.with.hint(sc.with.em(s1, sc.em.with.pid(sc.em(s1), 0)), why), 1)

def sc.em.bye(same: Bool, +s: sc.S, +pid: U32) -> IO(sc.S):
  match same:
    case True{}:
      sc.em.left(s, "Emacs (pid " ++ U32.show(pid) ++ ") left: the input is mugen's")
    case False{}:
      IO.pure(sc.S, s)

# each tick, the Emacs that came looked for (signal 0): gone without a bye
# (Emacs killed), it is let go
def sc.em.gone(alive: Bool, +s: sc.S, +pid: U32) -> IO(sc.S):
  match alive:
    case True{}:
      IO.pure(sc.S, s)
    case False{}:
      sc.em.left(s, "Emacs (pid " ++ U32.show(pid) ++ ") is gone: the input is mugen's")

def sc.em.look(+s: sc.S) -> IO(sc.S):
  +pid = sc.em.pid(sc.em(s))
  Bool.pick(IO(sc.S), U32.is_eq(pid, 0), IO.pure(sc.S, s), IO.bind(U32, sc.S, S.mu.kill(pid, 0, 0), r => sc.em.gone(U32.is_eq(r, 0), s, pid)))

# its draft: kept, and shown as the input while it drives
def sc.em.draft(on: Bool, +s: sc.S, +t: String, +at: Nat) -> sc.S:
  match on:
    case True{}:
      sc.dirty(sc.with.ed(sc.with.em(s, sc.em.keep(sc.em(s), t, at)), sc.em.ed(t, at)), 1)
    case False{}:
      sc.with.em(s, sc.em.keep(sc.em(s), t, at))

# a message of its: the history's newest (the user's own input's, kept
# aside or not, as it is); while it drives, the input it showed is empty
def sc.em.remember(on: Bool, +s: sc.S, +t: String) -> sc.S:
  match on:
    case True{}:
      +m = sc.em(s)
      sc.with.ed(sc.with.em(s, sc.Em{sc.em.pid(m), True{}, D.ed.remember(sc.em.own(m), t), "", 0n}), D.ed.new([]))
    case False{}:
      sc.with.ed(s, D.ed.remember(sc.ed(s), t))

# a message of its sent, as Enter sends the input's (the history file
# keeps it; a /command shows as one typed), the user's own input as it was
def sc.em.send(empty: Bool, +s: sc.S, +t: String) -> IO(sc.S):
  match empty:
    case True{}:
      IO.pure(sc.S, s)
    case False{}:
      +cmd = String.starts_with(String.trim(t), "/")
      +s1 = sc.em.remember(sc.emacs(s), s, t)
      do IO<sc.S>:
        Unit <- sc.send(s, t)
        a : Result<&1, &1, U32 & String, Nat> <- S.mu.append(sc.cf.hfile(sc.cf(s)), sc.hist.enc(t) ++ "\n", 0)
        return Bool.pick(sc.S, cmd, sc.add(s1, "", "say", "\u{203a} " ++ String.trim(t), False{}), sc.dirty(s1, 1))

# what an Emacs asks (Emacs.bend em.Ask)
def sc.em.ask(+s: sc.S, a: Em.em.Ask) -> IO(sc.S):
  match a:
    case Em.em.Hello{+pid}:
      IO.pure(sc.S, sc.dirty(sc.with.hint(sc.with.em(s, sc.em.with.pid(sc.em(s), pid)), "Emacs (pid " ++ U32.show(pid) ++ ") is here: its messages come as yours \u{b7} M-e (or C-c C-e there) lets it write the input"), 1))
    case Em.em.Bye{+pid}:
      sc.em.bye(U32.is_eq(pid, sc.em.pid(sc.em(s))), s, pid)
    case Em.em.Drive{on, +pid}:
      sc.em.go(on, sc.emacs(s), s, pid)
    case Em.em.Draft{+t, +at}:
      IO.pure(sc.S, sc.em.draft(sc.emacs(s), s, t, at))
    case Em.em.Send{+t}:
      sc.em.send(String.is_empty(String.trim(t)), s, t)
    case Em.em.Stop{}:
      IO.bind(Unit, sc.S, sc.send(s, "/stop"), u => IO.pure(sc.S, s))
    case Em.em.Now{}:
      IO.bind(Unit, sc.S, sc.send(s, "/now"), u => IO.pure(sc.S, s))
    case Em.em.Velocity{+to}:
      sc.speed(s, to)
    case Em.em.Bad{+w}:
      IO.pure(sc.S, sc.dirty(sc.with.hint(s, "Emacs asked what this mugen doesn't know: " ++ w), 1))

# In emacs mode a key that would change the input (an edit, Enter, Tab, Up's
# take-back, the spellcheck's fixes and your words, the region's cut and
# copy) takes the input back from Emacs, and is then the input's (37): so
# typing here (or mugen-web, which types into this pane) is never lost.
# C-c on a text only takes it back (38); the mouse's moves open no box (17).
# Every other key is as ever.
def sc.em.gate.k(k: Nat, +empty: Bool) -> Nat:
  match k:
    case 0n:
      37n
    case 1n:
      37n
    case 2n:
      Bool.pick(Nat, empty, 2n, 38n)
    case 9n:
      37n
    case 20n:
      37n
    case 23n:
      37n
    case 24n:
      37n
    case 25n:
      37n
    case 28n:
      17n
    case 29n:
      37n
    case 33n:
      37n
    case 34n:
      37n
    case _:
      k

def sc.em.gate(on: Bool, k: Nat, +empty: Bool) -> Nat:
  match on:
    case True{}:
      sc.em.gate.k(k, empty)
    case False{}:
      k

def sc.em.took() -> String:
  "emacs mode off: typing here took the input back (M-e gives it to Emacs again)"

# Copy mode's keys and mouse (see Copy mode) ------------------------------------

def sc.sel.x0(z: sc.Sel) -> U32:
  match z:
    case sc.Sel{on, mv, x0, y0, x1, y1, rs, pn}:
      x0

def sc.sel.y0(z: sc.Sel) -> U32:
  match z:
    case sc.Sel{on, mv, x0, y0, x1, y1, rs, pn}:
      y0

# copy mode begun: the chat's rows, all of them drawn (the blocks drawn on
# the way kept so), as the screen shows them now
def sc.cp.begin(+s: sc.S) -> sc.S:
  +focus = sc.focus(s)
  +g = sc.gather(sc.vw(s), True{}, sc.shows.head(sc.vw(s), focus), sc.top(), 0, [], [], sc.w(s), sc.home(s), focus)
  +c = sc.cp.begin.of(g, sc.off(s), sc.cp.room(s))
  Bool.pick(sc.S, U32.is_eq(sc.cp.n(c), 0), sc.dirty(sc.with.hint(s, "the chat is empty: nothing to copy"), 1),
    sc.dirty(sc.with.hint(sc.with.cp(sc.with.vw(s, sc.g.bs(g)), c), sc.cp.hint()), 2))

# C-x o (the key after C-x given to the input, which only ends the C-x) or
# C-SPC on an empty input (the input's mark left as it was)
def sc.cp.enter(key: K.ky.Key, +s: sc.S) -> sc.S:
  match key:
    case K.ky.Char{111}:
      sc.cp.begin(sc.edit(s, key))
    case _:
      sc.cp.begin(s)

# leaving: the chat scrolled where the copy's view was
def sc.cp.leave(+s: sc.S) -> sc.S:
  +c = sc.cp(s)
  +n = sc.cp.n(c)
  +off = (n - U32.min(n, (sc.cp.top(c) + sc.cp.room(s) : U32)) : U32)
  sc.dirty(sc.with.hint(sc.with.off(sc.with.cp(s, sc.cp.none()), off), ""), 2)

def sc.cp.copied(leave: Bool, +s: sc.S, +h: String) -> sc.S:
  match leave:
    case True{}:
      sc.with.hint(sc.cp.leave(s), h)
    case False{}:
      sc.dirty(sc.with.hint(s, h), 2)

# M-w (or the mouse's let go): the region onto the clipboard, as a drag's
# copy, and copy mode left (leave: else it stays)
def sc.cp.copy(+s: sc.S, +leave: Bool) -> IO(sc.S):
  +text = sc.cp.text(sc.cp(s))
  Bool.pick(IO(sc.S), sc.cp.empty(sc.cp(s)), IO.pure(sc.S, sc.dirty(sc.with.hint(s, P.pp.paint("1;33", "no region: C-SPC sets the mark, then move the point")), 1)),
    IO.bind(S.mu.Out, sc.S, S.mu.run("sh", ["-c", sc.clip()], text, 4096, 5000), o => IO.pure(sc.S, sc.cp.copied(leave, s, sc.copied.of(o, List.length(&2, String, P.pp.split(text)))))))

# a press on the chat: the point there, and the mark (a drag makes the
# region); under the chat, nothing
def sc.cp.press(+s: sc.S, +x: U32, +y: U32) -> sc.S:
  +c = sc.cp(s)
  +t = sc.cp.room(s)
  +r = sc.cp.at.y(c, y, t)
  +col = U32.min((x - U32.min(x, 1) : U32), sc.cp.wd(c, r))
  Bool.pick(sc.S, U32.is_gt(y, t), s, sc.dirty(sc.with.cp(s, sc.cp.with.held(sc.cp.with.mark(sc.cp.to(c, r, col, col), True{}, r, col), True{}, y)), 2))

# a drag, the button held: the point after the character under the pointer
def sc.cp.drag.to(+s: sc.S, +x: U32, +y: U32) -> sc.S:
  +c = sc.cp(s)
  +r = sc.cp.at.y(c, y, sc.cp.room(s))
  +col = U32.min(x, sc.cp.wd(c, r))
  Bool.pick(sc.S, sc.cp.held(c), sc.dirty(sc.with.cp(s, sc.cp.with.held(sc.cp.to(c, r, col, col), True{}, y)), 2), s)

# the let go: a region copied, and copy mode left (as tmux's does); none (a
# click), the point moved there, the mark off
def sc.cp.up(+s: sc.S) -> IO(sc.S):
  +c = sc.cp(s)
  +c2 = sc.cp.with.held(c, False{}, 0)
  Bool.pick(IO(sc.S), Bool.not(sc.cp.held(c)), IO.pure(sc.S, s),
    Bool.pick(IO(sc.S), sc.cp.empty(c), IO.pure(sc.S, sc.dirty(sc.with.cp(s, sc.cp.with.mark(c2, False{}, 0, 0)), 2)), sc.cp.copy(sc.with.cp(s, c2), True{})))

# a tick, the button held on the chat's top row or under its last: it scrolls
def sc.cp.edge(+s: sc.S) -> sc.S:
  +c = sc.cp(s)
  Bool.pick(sc.S, Bool.and(sc.cp.on(c), sc.cp.held(c)), sc.dirty(sc.with.cp(s, sc.cp.edge.of(c, sc.cp.room(s))), 2), s)

def sc.cp.wheel(+s: sc.S, +up: Bool) -> sc.S:
  sc.dirty(sc.with.cp(s, sc.cp.wheel.of(sc.cp(s), up, sc.cp.room(s))), 2)

# a drag over the chat (out of copy mode) held on its top row or under its
# last: copy mode, the selection so far its region (the mark where the
# press was, the point under the pointer), the button still held (a tick
# scrolls)
def sc.cp.from.sel(+s: sc.S, +z: sc.Sel, +x: U32, +y: U32) -> sc.S:
  +t = sc.cp.room(s)
  +s1 = sc.cp.begin(sc.with.z(s, sc.sel.off(z)))
  +c = sc.cp(s1)
  +my = sc.cp.at.y(c, sc.sel.y0(z), t)
  +mx = U32.min((sc.sel.x0(z) - U32.min(sc.sel.x0(z), 1) : U32), sc.cp.wd(c, my))
  +r = sc.cp.at.y(c, y, t)
  +col = U32.min(x, sc.cp.wd(c, r))
  Bool.pick(sc.S, sc.cp.on(c), sc.dirty(sc.with.cp(s1, sc.cp.with.held(sc.cp.with.mark(sc.cp.to(c, r, col, col), True{}, my, mx), True{}, y)), 2), s1)

def sc.drag.out(+s: sc.S, +x: U32, +y: U32) -> sc.S:
  +z = sc.z(s)
  +out = Bool.and(sc.sel.on(z), Bool.or(U32.is_le(y, 1), U32.is_gt(y, sc.cp.room(s))))
  Bool.pick(sc.S, out, sc.cp.from.sel(s, z, x, y), sc.drag(s, x, y))

# Questions in copy mode (see Questions) ----------------------------------------

# copy mode: the question of the point's line, if any
def sc.cp.ak(+s: sc.S) -> Maybe<&2, Ak.ak.Hit>:
  +c = sc.cp(s)
  sc.ak.hit(sc.ak.line(sc.cp.rows(c), sc.cp.ids(c), U32.to_nat(sc.cp.py(c))), sc.vw(s))

# Enter or > (own: the line's own, the quote or the answer it is) or a
# digit k, on the point's line: put in, and copy mode left; on no question,
# copy mode stays, and says so
def sc.cp.ak.go(m: Maybe<&2, Ak.ak.Hit>, +s: sc.S, +k: Nat, +own: Bool) -> sc.S:
  match m:
    case None{}:
      sc.dirty(sc.with.hint(s, P.pp.paint("1;33", "no question of mugen's at the point") ++ P.pp.paint("2", " \u{b7} M-p and M-n go to one")), 1)
    case Some{+h}:
      sc.ak.put(sc.cp.leave(s), h, Bool.pick(Nat, own, Ak.ak.hit.k(h), k))

def sc.cp.ak.key(+s: sc.S, +k: Nat, +own: Bool) -> sc.S:
  sc.cp.ak.go(sc.cp.ak(s), s, k, own)

# Enter in copy mode: the region copied; none, the point's question quoted
def sc.cp.ak.enter(empty: Bool, +s: sc.S) -> IO(sc.S):
  match empty:
    case True{}:
      IO.pure(sc.S, sc.cp.ak.key(s, 0n, True{}))
    case False{}:
      sc.cp.copy(s, True{})

# a key's character (0 none)
def sc.key.char(key: K.ky.Key) -> U32:
  match key:
    case K.ky.Char{c}:
      c
    case _:
      0

def sc.ak.none() -> U32:
  4294967295

# a line read that may be one: where it begins, if it is a question's (and
# not an answer it offers)
def sc.ak.judge(on: Bool, +bs: List<&2, sc.Blk>, +at: U32, +id: U32, +text: String, +got: U32) -> U32:
  match on:
    case True{}:
      Bool.pick(U32, Nat.is_eq(sc.ak.hit.k(sc.ak.hit(sc.Ln{id, text}, bs)), 0n), at, got)
    case False{}:
      got

# M-n's walk down the copy's rows from the one after the point's, a line at
# a time (the line being read: its first row at, its block, its text so
# far; the point's own line, begun at py, never counts): the first row of
# the first question's line, none (sc.ak.none) if none. Only the rows
# between the point and the question are read.
def sc.ak.scan(rs: List<&2, String>, ds: List<&2, U32>, go: Bool, +bs: List<&2, sc.Blk>, +py: U32, +r: U32, +at: U32, +id: U32, +text: String, +got: U32) -> U32:
  match rs ds go:
    case Con{+x, t} Con{+i, u} True{}:
      +cont = Bool.and(Bool.not(Nat.is_eq(sc.ak.wk(x), 0n)), U32.is_eq(i, id))
      +g2 = sc.ak.judge(Bool.and(Bool.not(cont), Bool.and(U32.is_gt(at, py), Ak.ak.asks(text))), bs, at, id, text, got)
      +p = sc.ak.piece(x)
      +at2 = Bool.pick(U32, cont, at, r)
      sc.ak.scan(t, u, U32.is_eq(g2, sc.ak.none()), bs, py, (r + 1 : U32), at2, i, Bool.pick(String, cont, text ++ " " ++ p, p), g2)
    case Con{x, t} Con{i, u} False{}:
      got
    case _ _ True{}:
      sc.ak.judge(Bool.and(U32.is_gt(at, py), Ak.ak.asks(text)), bs, at, id, text, got)
    case _ _ _:
      got

# M-p's walk up the copy's rows from the last of the point's line, a line at
# a time (its rows met last first: text, those below the one met, joined):
# the first row of the nearest question's line begun above the point, none
# if none. Only the rows between the question and the point are read.
def sc.ak.back(rs: List<&2, String>, ds: List<&2, U32>, go: Bool, +bs: List<&2, sc.Blk>, +py: U32, +r: U32, +text: String, +got: U32) -> U32:
  match rs ds go:
    case Con{+x, t} Con{+i, +u} True{}:
      +line = sc.ak.piece(x) ++ " " ++ text
      +first = Bool.not(Bool.and(Bool.not(Nat.is_eq(sc.ak.wk(x), 0n)), U32.is_eq(sc.ak.id1(u), i)))
      +g2 = sc.ak.judge(Bool.and(first, Bool.and(U32.is_lt(r, py), Ak.ak.asks(line))), bs, r, i, line, got)
      sc.ak.back(t, u, U32.is_eq(g2, sc.ak.none()), bs, py, (r - U32.min(r, 1) : U32), Bool.pick(String, first, "", line), g2)
    case _ _ _:
      got

# how many rows after the point's go on its line (from the next: on, still
# in it)
def sc.ak.tail(rs: List<&2, String>, ds: List<&2, U32>, on: Bool, +id: U32, +c: Nat) -> Nat:
  match rs ds on:
    case Con{x, t} Con{i, u} True{}:
      +go = Bool.and(Bool.not(Nat.is_eq(sc.ak.wk(x), 0n)), U32.is_eq(i, id))
      sc.ak.tail(t, u, go, id, Bool.pick(Nat, go, 1n+c, c))
    case _ _ _:
      c

def sc.ak.near.go(up: Bool, +rs: List<&2, String>, +ds: List<&2, U32>, +bs: List<&2, sc.Blk>, +py: U32, +k: Nat, +e: Nat, +id: U32) -> U32:
  match up:
    case True{}:
      sc.ak.back(List.reverse(&2, String, List.take(&2, String, rs, e)), List.reverse(&2, U32, List.take(&2, U32, ds, e)), True{}, bs, py, U32.from_nat(Nat.sub(e, 1n)), "", sc.ak.none())
    case False{}:
      sc.ak.scan(List.drop(&2, String, rs, k), List.drop(&2, U32, ds, k), True{}, bs, py, U32.from_nat(k), py, id, "", sc.ak.none())

# the question before row py (up) or after it, of the rows (top down) and
# their blocks' ids: its line's first row, none if none (py past the last
# row: up, any)
def sc.ak.near(+rs: List<&2, String>, +ds: List<&2, U32>, +bs: List<&2, sc.Blk>, +up: Bool, +py: U32) -> U32:
  +n = List.length(&2, String, rs)
  +k = Nat.add(U32.to_nat(py), 1n)
  +id = Maybe.default(&2, U32, List.get(&2, U32, ds, U32.to_nat(py)), 0)
  +e = Nat.add(k, sc.ak.tail(List.drop(&2, String, rs, k), List.drop(&2, U32, ds, k), True{}, id, 0n))
  sc.ak.near.go(up, rs, ds, bs, py, k, Bool.pick(Nat, Nat.is_lt(e, n), e, n), id)

def sc.ak.cp.hint() -> String:
  P.pp.paint("1;36", "a question") ++ P.pp.paint("2", " \u{b7} Enter or > quotes it into the input, 1 to 9 put the answer it offers of that number, 0 the quote alone \u{b7} M-p M-n the one before, after \u{b7} q leaves")

# M-p (up) and M-n in copy mode: the point to the first row of the question
# before or after the row py (of a question of many lines, its last line's),
# the view following; none, it stays, and says so
def sc.cp.ak.step.at(+s: sc.S, +up: Bool, +py: U32) -> sc.S:
  +c = sc.cp(s)
  +r = sc.ak.near(sc.cp.rows(c), sc.cp.ids(c), sc.vw(s), up, py)
  Bool.pick(sc.S, U32.is_eq(r, sc.ak.none()), sc.dirty(sc.with.hint(s, P.pp.paint("1;33", Bool.pick(String, up, "no question of mugen's above", "no question of mugen's below"))), 1),
    sc.dirty(sc.with.hint(sc.with.cp(s, sc.cp.view(sc.cp.to(c, r, 0, 0), sc.cp.room(s))), sc.ak.cp.hint()), 2))

def sc.cp.ak.step(+s: sc.S, +up: Bool) -> sc.S:
  sc.cp.ak.step.at(s, up, sc.cp.py(sc.cp(s)))

# M-q: copy mode, the point on the nearest question, at or above the last row
# shown
def sc.cp.ak.first(+s: sc.S) -> sc.S:
  +s1 = sc.cp.begin(s)
  Bool.pick(sc.S, sc.cp.on(sc.cp(s1)), sc.cp.ak.step.at(s1, True{}, (sc.cp.py(sc.cp(s1)) + 1 : U32)), s1)

# a key in copy mode: 1 to 12 a move (sc.cp.move), 13 C-SPC, 14 M-w (C-w,
# y), 15 C-g, 16 q or Esc, 17 the wheel up, 18 down, 19 a press, 20 a
# drag, 21 a let go, 22 C-l, 23 Enter (the region copied, else the point's
# question quoted), 24 > (the point's question quoted), 25 0 to 9 (an
# answer it offers), 26 M-p, M-Up or M-{ (the question before), 27 M-n,
# M-Down or M-} (after), 0 any other (nothing)
def sc.cp.key.k(key: K.ky.Key) -> Nat:
  match key:
    case K.ky.Nav{1, 2}:
      26n
    case K.ky.Nav{2, 2}:
      27n
    case K.ky.Meta{112}:
      26n
    case K.ky.Meta{110}:
      27n
    case K.ky.Meta{123}:
      26n
    case K.ky.Meta{125}:
      27n
    case K.ky.Char{62}:
      24n
    case K.ky.Ctrl{102}:
      1n
    case K.ky.Nav{3, m}:
      1n
    case K.ky.Ctrl{98}:
      2n
    case K.ky.Nav{4, m}:
      2n
    case K.ky.Ctrl{110}:
      3n
    case K.ky.Nav{2, m}:
      3n
    case K.ky.Ctrl{112}:
      4n
    case K.ky.Nav{1, m}:
      4n
    case K.ky.Ctrl{97}:
      5n
    case K.ky.Nav{5, m}:
      5n
    case K.ky.Ctrl{101}:
      6n
    case K.ky.Nav{6, m}:
      6n
    case K.ky.Meta{102}:
      7n
    case K.ky.Meta{98}:
      8n
    case K.ky.Ctrl{118}:
      9n
    case K.ky.Nav{8, m}:
      9n
    case K.ky.Meta{118}:
      10n
    case K.ky.Nav{7, m}:
      10n
    case K.ky.Meta{60}:
      11n
    case K.ky.Meta{62}:
      12n
    case K.ky.Ctrl{64}:
      13n
    case K.ky.Meta{119}:
      14n
    case K.ky.Ctrl{119}:
      14n
    case K.ky.Enter{}:
      23n
    case K.ky.Char{121}:
      14n
    case K.ky.Ctrl{103}:
      15n
    case K.ky.Char{113}:
      16n
    case K.ky.Char{+c}:
      Bool.pick(Nat, P.pp.in(c, 48, 57), 25n, 0n)
    case K.ky.Esc{}:
      16n
    case K.ky.Mouse{64, x, y, up}:
      17n
    case K.ky.Mouse{65, x, y, up}:
      18n
    case K.ky.Mouse{0, x, y, False{}}:
      19n
    case K.ky.Mouse{32, x, y, up}:
      20n
    case K.ky.Mouse{0, x, y, True{}}:
      21n
    case K.ky.Ctrl{108}:
      22n
    case _:
      0n

def sc.cp.key.go(k: Nat, +s: sc.S, +key: K.ky.Key) -> IO(sc.S):
  match k:
    case 0n:
      IO.pure(sc.S, s)
    case 13n:
      IO.pure(sc.S, sc.dirty(sc.with.cp(s, sc.cp.mark(sc.cp(s))), 2))
    case 14n:
      sc.cp.copy(s, True{})
    case 15n:
      IO.pure(sc.S, Bool.pick(sc.S, sc.cp.mk(sc.cp(s)), sc.dirty(sc.with.cp(s, sc.cp.with.mark(sc.cp(s), False{}, 0, 0)), 2), sc.cp.leave(s)))
    case 16n:
      IO.pure(sc.S, sc.cp.leave(s))
    case 17n:
      IO.pure(sc.S, sc.cp.wheel(s, True{}))
    case 18n:
      IO.pure(sc.S, sc.cp.wheel(s, False{}))
    case 19n:
      IO.pure(sc.S, sc.cp.press(s, sc.mouse.x(key), sc.mouse.y(key)))
    case 20n:
      IO.pure(sc.S, sc.cp.drag.to(s, sc.mouse.x(key), sc.mouse.y(key)))
    case 21n:
      sc.cp.up(s)
    case 22n:
      IO.pure(sc.S, sc.dirty(s, 2))
    case 23n:
      sc.cp.ak.enter(sc.cp.empty(sc.cp(s)), s)
    case 24n:
      IO.pure(sc.S, sc.cp.ak.key(s, 0n, True{}))
    case 25n:
      IO.pure(sc.S, sc.cp.ak.key(s, U32.to_nat((sc.key.char(key) - 48 : U32)), False{}))
    case 26n:
      IO.pure(sc.S, sc.cp.ak.step(s, True{}))
    case 27n:
      IO.pure(sc.S, sc.cp.ak.step(s, False{}))
    case _:
      IO.pure(sc.S, sc.dirty(sc.with.cp(s, sc.cp.move(k, sc.cp(s), sc.cp.room(s))), 2))

# Events ------------------------------------------------------------------------

# the mouse moved (mode 1003, no button held): over a misspelled word of the
# input, its box opens; off it, the box closes; on the box, it stays
def sc.hover(+s: sc.S, +x: U32, +y: U32) -> sc.S:
  +sp = sc.sp(s)
  +sl = sc.low.sl(sc.low(s))
  +mx = Bool.pick(Nat, sc.bx.on(sc.sl.box(sl), x, y), Sp.sp.mx(sp), sc.word.at(sl, x, y))
  Bool.pick(sc.S, Nat.is_eq(mx, Sp.sp.mx(sp)), s, sc.dirty(sc.with.sp(s, Sp.sp.with.mx(sp, mx)), 1))

def sc.key.go(k: Nat, +s: sc.S, +key: K.ky.Key) -> IO(sc.S):
  match k:
    case 0n:
      IO.pure(sc.S, sc.edit(s, key))
    case 1n:
      sc.enter(sc.enter.k(s), s)
    case 2n:
      sc.ctrl.c(s)
    case 3n:
      sc.quit(s)
    case 4n:
      IO.bind(Unit, sc.S, sc.send(s, "/stop"), u => IO.pure(sc.S, sc.dirty(sc.with.hint(s, ""), 1)))
    case 5n:
      IO.bind(Unit, sc.S, sc.send(s, "/now"), u => IO.pure(sc.S, sc.dirty(sc.with.hint(s, ""), 1)))
    case 6n:
      IO.pure(sc.S, sc.all(s))
    case 7n:
      IO.pure(sc.S, sc.dirty(s, 2))
    case 8n:
      sc.esc.or(Bool.not(List.is_empty(&2, String, sc.bx.rows(sc.low.box(sc.low(s))))), s)
    case 9n:
      sc.tab.go(sc.tab.k(s), s)
    case 10n:
      IO.pure(sc.S, sc.scroll(s, True{}, sc.page(s)))
    case 11n:
      IO.pure(sc.S, sc.scroll(s, False{}, sc.page(s)))
    case 12n:
      IO.pure(sc.S, sc.scroll(s, True{}, sc.top()))
    case 13n:
      IO.pure(sc.S, sc.dirty(sc.with.off(s, 0), 2))
    case 14n:
      IO.pure(sc.S, sc.scroll(s, True{}, 3))
    case 15n:
      IO.pure(sc.S, sc.scroll(s, False{}, 3))
    case 16n:
      IO.pure(sc.S, sc.with.z(s, sc.sel.press(sc.z(s), sc.mouse.x(key), sc.mouse.y(key))))
    case 18n:
      IO.pure(sc.S, sc.drag.out(s, sc.mouse.x(key), sc.mouse.y(key)))
    case 19n:
      sc.up(sc.up.k(sc.z(s)), s, sc.mouse.x(key), sc.mouse.y(key))
    case 20n:
      IO.bind(Unit, sc.S, sc.send(s, "/back"), u => IO.pure(sc.S, s))
    case 21n:
      IO.pure(sc.S, sc.tab.step(s, False{}))
    case 22n:
      IO.pure(sc.S, sc.tab.step(s, True{}))
    case 23n:
      IO.pure(sc.S, sc.fix(s, 0n))
    case 24n:
      IO.pure(sc.S, sc.fix.every(s))
    case 25n:
      IO.pure(sc.S, sc.fix(s, Nat.sub(U32.to_nat(sc.meta.c(key)), 49n)))
    case 27n:
      sc.speed(s, "")
    case 28n:
      IO.pure(sc.S, sc.hover(s, sc.mouse.x(key), sc.mouse.y(key)))
    case 29n:
      sc.words.key(s)
    case 30n:
      IO.bind(Unit, sc.S, sc.send(s, "/help"), u => IO.pure(sc.S, sc.dirty(sc.with.off(sc.with.hint(s, ""), 0), 2)))
    case 31n:
      sc.to.ans.up(s)
    case 32n:
      IO.pure(sc.S, sc.to.ans(s, False{}))
    case 33n:
      sc.kill.copy(s, key)
    case 34n:
      sc.kill.copy(s, key)
    case 35n:
      sc.mode.flip(s)
    case 36n:
      sc.em.toggle(s)
    case 39n:
      IO.pure(sc.S, sc.cp.enter(key, s))
    case 40n:
      IO.pure(sc.S, sc.cp.ak.first(s))
    case _:
      IO.pure(sc.S, s)

# a key after C-x: the input's (the mouse as ever), but o: copy mode (39)
def sc.key.cx.k(key: K.ky.Key) -> Nat:
  match key:
    case K.ky.Mouse{b, x, y, up}:
      17n
    case K.ky.Char{111}:
      39n
    case _:
      0n

def sc.key.of(cx: Bool, +key: K.ky.Key, +find: Bool, +empty: Bool, +back: Bool, +tabs: Bool, +mk: Bool) -> Nat:
  match cx:
    case True{}:
      sc.key.cx.k(key)
    case False{}:
      sc.key.k(key, find, empty, back, tabs, mk)

def sc.key.k.of(+s: sc.S, +key: K.ky.Key) -> Nat:
  +e = sc.ed(s)
  +back = Bool.not(List.is_empty(&2, String, sc.st.wait(sc.st(s))))
  +tabs = Bool.not(List.is_empty(&2, String, sc.tabs(sc.st.agents(sc.st(s)), sc.focus(s))))
  sc.key.of(D.ed.cx(e), key, Maybe.is_some(&2, String, D.ed.find(e)), D.ed.is.empty(e), back, tabs, D.ed.region.on(e))

def sc.key.do(+k: Nat, +s: sc.S, +key: K.ky.Key) -> IO(sc.S):
  +s1 = Bool.pick(sc.S, Bool.or(Nat.is_eq(k, 8n), Nat.is_eq(k, 28n)), s, sc.with.esc(s, 0n))
  sc.key.go(k, s1, key)

# in emacs mode (sc.em.gate): a key that would change the input takes it
# back first, then is the input's as ever (37); C-c on a text only takes it
# back (38)
def sc.key.take(k: Nat, +s: sc.S, +key: K.ky.Key) -> IO(sc.S):
  match k:
    case 37n:
      IO.bind(sc.S, sc.S, sc.em.go(False{}, True{}, s, 0), +s2 => IO.bind(sc.S, sc.S, sc.key.do(sc.key.k.of(s2, key), s2, key), s3 => IO.pure(sc.S, sc.dirty(sc.with.hint(s3, sc.em.took()), 1))))
    case 38n:
      IO.bind(sc.S, sc.S, sc.em.go(False{}, True{}, s, 0), s2 => IO.pure(sc.S, sc.dirty(sc.with.hint(s2, sc.em.took()), 1)))
    case _:
      sc.key.do(k, s, key)

def sc.key.plain(+s: sc.S, +key: K.ky.Key) -> IO(sc.S):
  sc.key.take(sc.em.gate(sc.emacs(s), sc.key.k.of(s, key), D.ed.is.empty(sc.ed(s))), s, key)

# a key while the chat is searched: 1 a character, 2 Backspace, 3 C-r, 4 C-s,
# 5 Enter, 6 C-g or Esc, 7 a paste; 8 what says nothing of the search (the
# mouse, the terminal's focus), a key as ever; 0 any other, which ends it and
# is then a key of its own
def sc.fd.key.k(key: K.ky.Key) -> Nat:
  match key:
    case K.ky.Char{c}:
      1n
    case K.ky.Back{}:
      2n
    case K.ky.Ctrl{114}:
      3n
    case K.ky.Ctrl{115}:
      4n
    case K.ky.Enter{}:
      5n
    case K.ky.Ctrl{103}:
      6n
    case K.ky.Esc{}:
      6n
    case K.ky.Paste{t}:
      7n
    case K.ky.Mouse{b, x, y, up}:
      8n
    case K.ky.Focus{on}:
      8n
    case K.ky.Other{}:
      8n
    case _:
      0n

def sc.fd.key.text(key: K.ky.Key) -> String:
  match key:
    case K.ky.Char{+c}:
      SCon{Chr{c}, ""}
    case K.ky.Paste{+t}:
      t
    case _:
      ""

def sc.fd.key.go(k: Nat, +s: sc.S, +key: K.ky.Key) -> IO(sc.S):
  match k:
    case 1n:
      sc.fd.grow(s, sc.fd.key.text(key))
    case 2n:
      sc.fd.shrink(s)
    case 3n:
      sc.fd.next(s, True{})
    case 4n:
      sc.fd.next(s, False{})
    case 5n:
      IO.pure(sc.S, sc.fd.end(s, False{}))
    case 6n:
      IO.pure(sc.S, sc.fd.end(s, True{}))
    case 7n:
      sc.fd.grow(s, sc.fd.key.text(key))
    case 8n:
      sc.key.plain(s, key)
    case _:
      sc.key.plain(sc.fd.end(s, False{}), key)

# a search begins: C-r (1), unless the input's history is being searched; C-s
# (2), unless there are messages for it to send now (now); 0 no
def sc.fd.start(key: K.ky.Key, +find: Bool, +now: Bool) -> Nat:
  match key:
    case K.ky.Ctrl{114}:
      Bool.pick(Nat, find, 0n, 1n)
    case K.ky.Ctrl{115}:
      Bool.pick(Nat, Bool.or(find, now), 0n, 2n)
    case _:
      0n

def sc.key.idle(k: Nat, +s: sc.S, +key: K.ky.Key) -> IO(sc.S):
  match k:
    case 1n:
      sc.fd.begin(s, True{})
    case 2n:
      sc.fd.begin(s, False{})
    case _:
      sc.key.plain(s, key)

def sc.key.on(on: Bool, +s: sc.S, +key: K.ky.Key) -> IO(sc.S):
  match on:
    case True{}:
      sc.fd.key.go(sc.fd.key.k(key), s, key)
    case False{}:
      +st = sc.st(s)
      +now = Bool.not(Bool.and(List.is_empty(&2, String, sc.st.wait(st)), List.is_empty(&2, String, sc.st.sent(st))))
      sc.key.idle(sc.fd.start(key, Maybe.is_some(&2, String, D.ed.find(sc.ed(s))), now), s, key)

# /model and /compactor picker: Up/Down (C-p/C-n, j/k, Tab, wheel) moves,
# Enter or 1-9 (or a click on a row) picks, Esc or C-g or q closes
def sc.md.move(+s: sc.S, +up: Bool) -> sc.S:
  +comp = sc.md.is.comp(s)
  +base = sc.md.base(comp)
  +n = List.length(&2, Em.em.Md, sc.md.list(comp))
  +i = Nat.sub(sc.md(s), base)
  +j = Bool.pick(Nat, up, Bool.pick(Nat, Nat.is_eq(i, 0n), Nat.sub(n, 1n), Nat.sub(i, 1n)),
    Bool.pick(Nat, Nat.is_ge(Nat.add(i, 1n), n), 0n, Nat.add(i, 1n)))
  sc.dirty(sc.with.md(s, Nat.add(base, j)), 1)

def sc.md.pick.at(comp: Bool, m: Maybe<&2, Em.em.Md>, +s: sc.S) -> IO(sc.S):
  match m:
    case Some{+x}:
      +cmd = Bool.pick(String, comp, "/compactor ", "/model ")
      sc.sent(sc.dirty(sc.with.md(s, 0n), 2), cmd ++ Em.em.md.id(x))
    case None{}:
      IO.pure(sc.S, sc.dirty(sc.with.md(s, 0n), 2))

def sc.md.pick(+s: sc.S, +i: Nat) -> IO(sc.S):
  +comp = sc.md.is.comp(s)
  sc.md.pick.at(comp, List.get(&2, Em.em.Md, sc.md.list(comp), i), s)

def sc.md.close(+s: sc.S) -> sc.S:
  +comp = sc.md.is.comp(s)
  +cur = Bool.pick(String, comp, sc.st.compactor(sc.st(s)), sc.st.model(sc.st(s)))
  +lbl = Bool.pick(String, comp, "summaries kept: ", "model kept: ")
  sc.dirty(sc.with.hint(sc.with.md(s, 0n), Bool.pick(String, String.is_empty(cur), "", lbl ++ cur)), 2)

def sc.md.char(key: K.ky.Key) -> U32:
  match key:
    case K.ky.Char{c}:
      c
    case _:
      0

def sc.md.click(+s: sc.S, +y: U32) -> IO(sc.S):
  +sy = sc.status.y(s)
  +n = U32.from_nat(List.length(&2, Em.em.Md, sc.md.list(sc.md.is.comp(s))))
  +y0 = (sy - U32.min(sy, n) : U32)
  Bool.pick(IO(sc.S), Bool.and(U32.is_ge(y, y0), U32.is_lt(y, sy)), sc.md.pick(s, U32.to_nat((y - y0 : U32))), IO.pure(sc.S, sc.md.close(s)))

def sc.md.key.k(key: K.ky.Key) -> Nat:
  match key:
    case K.ky.Nav{1, m}:
      1n
    case K.ky.Ctrl{112}:
      1n
    case K.ky.Char{107}:
      1n
    case K.ky.BackTab{}:
      1n
    case K.ky.Mouse{64, x, y, up}:
      1n
    case K.ky.Nav{2, m}:
      2n
    case K.ky.Ctrl{110}:
      2n
    case K.ky.Char{106}:
      2n
    case K.ky.Tab{}:
      2n
    case K.ky.Mouse{65, x, y, up}:
      2n
    case K.ky.Enter{}:
      3n
    case K.ky.Esc{}:
      5n
    case K.ky.Ctrl{103}:
      5n
    case K.ky.Ctrl{99}:
      5n
    case K.ky.Char{113}:
      5n
    case K.ky.Ctrl{108}:
      6n
    case K.ky.Mouse{0, x, y, False{}}:
      7n
    case K.ky.Char{+c}:
      Bool.pick(Nat, P.pp.in(c, 49, 57), 4n, 0n)
    case _:
      0n

def sc.md.key.go(k: Nat, +s: sc.S, +key: K.ky.Key) -> IO(sc.S):
  match k:
    case 1n:
      IO.pure(sc.S, sc.md.move(s, True{}))
    case 2n:
      IO.pure(sc.S, sc.md.move(s, False{}))
    case 3n:
      sc.md.pick(s, Nat.sub(sc.md(s), sc.md.base(sc.md.is.comp(s))))
    case 4n:
      sc.md.pick(s, Nat.sub(U32.to_nat(sc.md.char(key)), 49n))
    case 5n:
      IO.pure(sc.S, sc.md.close(s))
    case 6n:
      IO.pure(sc.S, sc.dirty(s, 2))
    case 7n:
      sc.md.click(s, sc.mouse.y(key))
    case _:
      IO.pure(sc.S, s)

def sc.key.md(on: Bool, +s: sc.S, +key: K.ky.Key) -> IO(sc.S):
  match on:
    case True{}:
      sc.md.key.go(sc.md.key.k(key), s, key)
    case False{}:
      sc.key.on(sc.fd.on(sc.fd(s)), s, key)

def sc.key.cp(on: Bool, +s: sc.S, +key: K.ky.Key) -> IO(sc.S):
  match on:
    case True{}:
      sc.cp.key.go(sc.cp.key.k(key), s, key)
    case False{}:
      sc.key.md(Nat.is_gt(sc.md(s), 0n), s, key)

# a key: copy mode's, if it is on (see Copy mode); else the search's, if
# one is on; else as ever
def sc.key(+s: sc.S, +key: K.ky.Key) -> IO(sc.S):
  sc.key.cp(sc.cp.on(sc.cp(s)), s, key)

# The spellcheck ------------------------------------------------------------------
#
# Spell.bend has the words and the answers; here they are asked (a call to
# hunspell at a time, on a tick, its answer an sc.Spelt), shown (sc.low:
# the underline, the box) and fixed (M-s, M-1 to M-9, a click in the box,
# M-S).

# what the spellcheck looked at last: the text and the cursor
def sc.spell.key(+s: sc.S) -> String:
  +e = sc.ed(s)
  D.ed.text(e) ++ "\u{0}" ++ Nat.show(String.length(D.ed.pre(e)))

# what the hub says (sent, whatever came of it)
def sc.tell(+me: Chan(sc.In), +x: sc.In) -> IO(Unit):
  IO.bind(Result<&1, &1, sc.In, Unit>, Unit, Chan.send(sc.In, me, x), r => IO.pure(Unit, Unit{}))

def sc.spell.job(+me: Chan(sc.In), +ws: List<&2, String>) -> IO(Unit):
  do IO<Unit>:
    o : S.mu.Out <- S.mu.run("hunspell", Sp.sp.args(), Sp.sp.ask(ws), 1048576, 10000)
    sc.tell(me, sc.Spelt{ws, o})

def sc.spell.ask(none: Bool, +s: sc.S, +key: String, +ws: List<&2, String>) -> IO(sc.S):
  match none:
    case True{}:
      IO.pure(sc.S, sc.with.sp(s, Sp.sp.with.last(sc.sp(s), key)))
    case False{}:
      do IO<sc.S>:
        Unit <- IO.spawn(Unit, sc.spell.job(sc.cf.me(sc.cf(s)), ws))
        return sc.with.sp(s, Sp.sp.with.asking(sc.sp(s), key))

def sc.spell.look(go: Bool, +s: sc.S, +key: String) -> IO(sc.S):
  match go:
    case False{}:
      IO.pure(sc.S, s)
    case True{}:
      +e = sc.ed(s)
      +ws = Sp.sp.fresh(Sp.sp.words(D.ed.text(e), String.length(D.ed.pre(e))), Sp.sp.seen(sc.sp(s)), [])
      sc.spell.ask(List.is_empty(&2, String, ws), s, key, ws)

# at a tick: once the text or the cursor moved, the words not asked about
# yet asked of hunspell (none while a call is under way)
def sc.spell(+s: sc.S) -> IO(sc.S):
  +sp = sc.sp(s)
  +key = sc.spell.key(s)
  sc.spell.look(Bool.and(Bool.and(Sp.sp.on(sp), Bool.not(Sp.sp.busy(sp))), Bool.not(String.eq(key, Sp.sp.last(sp)))), s, key)

# hunspell's answer kept; it did not run: the spellcheck off, said once
def sc.spelt.go(ran: Bool, +s: sc.S, +ws: List<&2, String>, +out: String, +err: String) -> sc.S:
  match ran:
    case True{}:
      sc.dirty(sc.with.sp(s, Sp.sp.with.got(sc.sp(s), ws, Sp.sp.parse(out, ws))), 1)
    case False{}:
      +why = Maybe.default(&2, String, List.get(&2, String, String.lines(String.trim(err)), 0n), "")
      sc.add(sc.with.sp(s, Sp.sp.with.on(sc.sp(s), False{})), "", "info", "spellcheck off: hunspell (en_US) did not run" ++ Bool.pick(String, String.is_empty(why), "", " (" ++ why ++ ")") ++ "; /spell on tries again", False{})

def sc.spelt(+s: sc.S, +ws: List<&2, String>, o: S.mu.Out) -> sc.S:
  match o:
    case S.mu.Out{+status, +out, +err}:
      sc.spelt.go(Sp.sp.ran(status, out), s, ws, out, err)

# A new size: every block of the chat (and of an agent's tab) laid out again
# at the new width at once, so that what walks the chat (M-Up and M-Down,
# the search, the held view, a click on the pinned prompt) finds each block
# laid out already (sc.blk.fresh a no-op). Those walks lay out what isn't and
# keep nothing, so after a width change (a phone's client and a desktop's
# taking turns on tmux) each M-Up laid out every block it passed again: 5.4 s
# of the one loop a press for 300 tool blocks, the keys and the hub waiting
# (the user, 12-01: "I had to kill mugen because it became unresponsive").
# The blocks are split in halves over the cores (a parallel call each),
# depth 5: 32 tasks.
def sc.fresh.seq(bs: List<&2, sc.Blk>, +w: U32, +home: String) -> List<&2, sc.Blk>:
  match bs:
    case []:
      []
    case +b <> rest:
      sc.blk.fresh(b, w, home) <> sc.fresh.seq(rest, w, home)

def sc.fresh.par(d: Nat, +bs: List<&2, sc.Blk>, +w: U32, +home: String) -> List<&2, sc.Blk>:
  match d:
    case 0n:
      sc.fresh.seq(bs, w, home)
    case 1n+(+p):
      +k = Nat.div(List.length(&2, sc.Blk, bs), 2n)
      +l = List.take(&2, sc.Blk, bs, k)
      +r = List.drop(&2, sc.Blk, bs, k)
      a b = sc.fresh.par(p, l, w, home) sc.fresh.par(p, r, w, home)
      List.append(&2, sc.Blk, a, b)

def sc.tr.fresh(t: sc.Tr, +w: U32, +home: String) -> sc.Tr:
  match t:
    case sc.Tr{b, n, o, i, a, g, x, d}:
      sc.Tr{sc.fresh.par(5n, b, w, home), n, o, i, a, g, sc.fresh.par(5n, x, w, home), d}

# (a match, not Bool.pick: the layout only when the size changed)
def sc.size.go(same: Bool, +s: sc.S, +w: U32, +h: U32) -> sc.S:
  match same:
    case True{}:
      s
    case False{}:
      +m = sc.tm(s)
      +s1 = sc.with.tm(s, sc.Tm{w, h, 2, sc.tm.mouse(m), sc.tm.low(m)})
      sc.with.tr(s1, sc.tr.fresh(sc.tr(s1), w, sc.home(s1)))

def sc.size(+s: sc.S, +ws: U32) -> sc.S:
  +m = sc.tm(s)
  +w = U32.max(20, U32.and(ws, 65535))
  +h = U32.max(6, U32.shrn(ws, 16n))
  sc.size.go(Bool.or(U32.is_eq(ws, 0), Bool.and(U32.is_eq(w, sc.tm.w(m)), U32.is_eq(h, sc.tm.h(m)))), s, w, h)

# A phone noticed. Conduit (on xterm.dart) answers no XTVERSION, so tmux
# knows no type for its client (#{client_termtype} empty), where VTE, xterm,
# kitty and the like each give theirs. There a swipe is the wheel (buttons
# 68 and 69, Keys.bend), so it scrolls the chat while mugen has the mouse;
# Conduit's own tmux-scrollback key scrolls tmux instead. Asked when mugen
# starts and when the width changes (a client of another size took over).
def sc.phone.ask() -> String:
  "[ -n \"$TMUX\" ] && tmux display-message -p '#{client_termtype}|#{client_termname}' 2>/dev/null"

def sc.phone.hint(+mouse: Bool) -> String:
  P.pp.paint("1;36", Bool.pick(String, mouse, "Conduit noticed: swipe to scroll", "Conduit noticed: /mouse, then swipe to scroll"))
    ++ P.pp.paint("2", " \u{b7} not its tmux-scroll key")

def sc.phone.got(o: S.mu.Out, +s: sc.S) -> sc.S:
  match o:
    case S.mu.Out{status, out, err}:
      Bool.pick(sc.S, String.starts_with(out, "|xterm"), sc.dirty(sc.with.hint(s, sc.phone.hint(sc.tm.mouse(sc.tm(s)))), 1), s)

def sc.phone(go: Bool, +s: sc.S) -> IO(sc.S):
  match go:
    case True{}:
      IO.bind(S.mu.Out, sc.S, S.mu.run("sh", ["-c", sc.phone.ask()], "", 4096, 2000), o => IO.pure(sc.S, sc.phone.got(o, s)))
    case False{}:
      IO.pure(sc.S, s)

# a tick: the size checked (a new width: a phone?); the spinner and the
# times on, if anything runs; the input's new words asked of hunspell
def sc.tick(+s: sc.S) -> IO(sc.S):
  do IO<sc.S>:
    now : Nat <- IO.now()
    ws : U32 <- S.mu.winsize()
    +s1 : sc.S = sc.cp.edge(sc.size(sc.with.now(s, now), ws))
    +live : Bool = Bool.or(Bool.or(sc.st.busy(sc.st(s1)), Maybe.is_some(&2, sc.Blk, sc.running(sc.blks(s1)))), Bool.not(List.is_empty(&2, String, sc.st.agents(sc.st(s1)))))
    +s2 : sc.S <- sc.phone(Bool.not(U32.is_eq(sc.w(s), sc.w(s1))), Bool.pick(sc.S, live, sc.dirty(s1, 1), s1))
    +s3 : sc.S <- sc.em.look(s2)
    sc.spell(s3)

# the hub leaves: the terminal as it was, the hub told
def sc.bye(+s: sc.S, +done: Chan(Unit)) -> IO(sc.S):
  do IO<sc.S>:
    r : U32 <- S.mu.raw(0, sc.back())
    Unit <- Chan.close(sc.In, sc.cf.me(sc.cf(s)))
    x : Result<&1, &1, Unit, Unit> <- Chan.send(Unit, done, Unit{})
    return sc.with.done(s)

# a read's keys (sc.Keys), each as its own sc.Key was, in order, till one
# ends the screen
def sc.keys.go(ks: List<&2, K.ky.Key>, done: Bool, +s: sc.S) -> IO(sc.S):
  match ks done:
    case _ True{}:
      IO.pure(sc.S, s)
    case [] False{}:
      IO.pure(sc.S, s)
    case k <> rest False{}:
      IO.bind(sc.S, sc.S, sc.key(s, k), +s1 => sc.keys.go(rest, sc.u.done(sc.u(s1)), s1))

def sc.keys.on(ks: List<&2, K.ky.Key>, +s: sc.S) -> IO(sc.S):
  sc.keys.go(ks, sc.u.done(sc.u(s)), s)

def sc.on(+s: sc.S, m: Maybe<&1, sc.In>) -> IO(sc.S):
  match m:
    case None{}:
      IO.pure(sc.S, sc.with.done(s))
    case Some{sc.Key{+key, +at}}:
      sc.key(sc.with.now(s, at), key)
    case Some{sc.Keys{ks, +at}}:
      sc.keys.on(ks, sc.with.now(s, at))
    case Some{sc.Put{+who, +kind, +text}}:
      sc.put(sc.put.k(kind), s, who, kind, text, 0n)
    case Some{sc.PutAt{+who, +kind, +text, +at}}:
      sc.put(sc.put.k(kind), s, who, kind, text, at)
    case Some{sc.State{+st}}:
      IO.pure(sc.S, sc.dirty(sc.with.st(s, st), 1))
    case Some{sc.Tick{}}:
      sc.tick(s)
    case Some{sc.Eof{}}:
      sc.quit(s)
    case Some{sc.Bye{+done}}:
      sc.bye(s, done)
    case Some{sc.Spelt{+ws, +o}}:
      IO.pure(sc.S, sc.spelt(s, ws, o))
    case Some{sc.Back{+text}}:
      IO.pure(sc.S, sc.dirty(sc.with.hint(sc.with.ed(s, D.ed.taken(sc.ed(s), text)), "taken back from the queue: edit it, Enter sends it"), 1))
    case Some{sc.Since{+from}}:
      IO.pure(sc.S, sc.with.tr(s, sc.tr.with.old(sc.tr(s), from)))
    case Some{sc.Fresh{+from}}:
      IO.pure(sc.S, sc.dirty(sc.with.tr(s, sc.Tr{[], 16777216, 0, [], sc.An{0, 0, 0}, [], [], from}), 2))
    case Some{sc.Old{+before, +from, ms}}:
      sc.old.got(s, before, from, ms)
    case Some{sc.Emacs{a}}:
      sc.em.ask(s, a)
    case Some{sc.AgRest{+name, +gen, +rs}}:
      IO.pure(sc.S, sc.ag.rest.got(s, name, gen, rs))
    case Some{sc.Join{id, out, count, hello}}:
      IO.pure(sc.S, s)
    case Some{sc.Gone{id}}:
      IO.pure(sc.S, s)
    case Some{sc.Return{id, text}}:
      IO.pure(sc.S, s)

# what more came meanwhile, taken before drawing
def sc.drain(n: Nat, p: Poll<&1, &1, Maybe<&1, sc.In>, Unit>, +s: sc.S) -> IO(sc.S):
  match n p:
    case 1n+f Ready{Some{+x}}:
      do IO<sc.S>:
        +s1 : sc.S <- sc.on(s, Some{x})
        p2 : Poll<&1, &1, Maybe<&1, sc.In>, Unit> <- Bool.pick(IO(Poll<&1, &1, Maybe<&1, sc.In>, Unit>), sc.u.done(sc.u(s1)), IO.pure(Poll<&1, &1, Maybe<&1, sc.In>, Unit>, Wait{Unit{}}), Chan.try_recv(sc.In, sc.cf.me(sc.cf(s1)), 0))
        sc.drain(f, p2, s1)
    case _ _:
      IO.pure(sc.S, s)

def sc.loop(n: Nat, go: Bool, +s: sc.S) -> IO(Unit):
  match n go:
    case 1n+f True{}:
      do IO<Unit>:
        m : Maybe<&1, sc.In> <- Chan.recv(sc.In, sc.cf.me(sc.cf(s)))
        +s1 : sc.S <- sc.on(s, m)
        p : Poll<&1, &1, Maybe<&1, sc.In>, Unit> <- Bool.pick(IO(Poll<&1, &1, Maybe<&1, sc.In>, Unit>), sc.u.done(sc.u(s1)), IO.pure(Poll<&1, &1, Maybe<&1, sc.In>, Unit>, Wait{Unit{}}), Chan.try_recv(sc.In, sc.cf.me(sc.cf(s1)), 0))
        +s2 : sc.S <- sc.drain(256n, p, s1)
        +s2a : sc.S <- sc.ag.load(sc.ag.want(s2), s2)
        +s3 : sc.S <- sc.draw(s2a)
        sc.loop(f, Bool.not(sc.u.done(sc.u(s3))), s3)
    case _ _:
      IO.pure(Unit, Unit{})

# Reading the keys ---------------------------------------------------------------

# A read's keys go to the screen as one message (sc.Keys), taken in order
# before the screen is drawn once: a burst typed or pasted without the
# terminal's paste marks (tmux send-keys, a terminal without bracketed
# paste) was a message a key, and a draw a key (the input laid out and
# spellchecked whole each time: quadratic, 6.9 s of the one loop for 4000
# characters, 11-27)
def sc.keys(ks: List<&2, K.ky.Key>, +at: Nat, +me: Chan(sc.In)) -> IO(Unit):
  match ks:
    case []:
      IO.pure(Unit, Unit{})
    case ks:
      IO.bind(Result<&1, &1, sc.In, Unit>, Unit, Chan.send(sc.In, me, sc.Keys{ks, at}), r => IO.pure(Unit, Unit{}))

# after a read failed: 0 the end, 1 read again, 2 read again in a while.
# The terminal held by another process group (a shell with job control that
# took it, as dash's `set -m` does) or a read cut short (EINTR, EAGAIN) is
# no end: only a terminal gone is (mu.fg 3), or a failure while ours (0)
def sc.read.k(+fg: U32, +code: U32) -> Nat:
  Bool.pick(Nat, U32.is_eq(fg, 1), 1n,
    Bool.pick(Nat, Bool.or(U32.is_eq(fg, 2), Bool.and(U32.is_eq(fg, 0), Bool.or(U32.is_eq(code, 4), U32.is_eq(code, 11)))), 2n, 0n))

# the read after a failed one (k as sc.read.k gives it): an empty one, the
# end, for 0
def sc.read.again(k: Nat, file: File) -> IO(File & Result<&1, &1, U32 & String, String>):
  match k:
    case 0n:
      IO.pure(File & Result<&1, &1, U32 & String, String>, (file, Done{""}))
    case 1n:
      File.read(file, 65536)
    case _:
      IO.bind(Unit, File & Result<&1, &1, U32 & String, String>, IO.sleep(100), u => File.read(file, 65536))

def sc.read(fuel: Nat, +me: Chan(sc.In), st: K.ky.St, r: File & Result<&1, &1, U32 & String, String>) -> IO(Unit):
  match fuel r:
    case 1n+f Tuple{file, Done{SCon{h, t}}}:
      +o = K.ky.feed(st, SCon{h, t})
      do IO<Unit>:
        now : Nat <- IO.now()
        Unit <- sc.keys(K.ky.out.keys(o), now, me)
        r2 : File & Result<&1, &1, U32 & String, String> <- File.read(file, 65536)
        sc.read(f, me, K.ky.out.st(o), r2)
    case 1n+f Tuple{file, Fail{(code, text)}}:
      do IO<Unit>:
        v : U32 <- S.mu.fg()
        r2 : File & Result<&1, &1, U32 & String, String> <- sc.read.again(sc.read.k(v, code), file)
        sc.read(f, me, st, r2)
    case _ Tuple{file, _}:
      do IO<Unit>:
        x : Result<&1, &1, sc.In, Unit> <- Chan.send(sc.In, me, sc.Eof{})
        File.close(file)

def sc.reader.got(+me: Chan(sc.In), r: Result<&1, &1, U32 & String, File>) -> IO(Unit):
  match r:
    case Done{file}:
      IO.bind(File & Result<&1, &1, U32 & String, String>, Unit, File.read(file, 65536), r2 => sc.read(sc.fuel(), me, K.ky.start(), r2))
    case Fail{e}:
      IO.bind(Result<&1, &1, sc.In, Unit>, Unit, Chan.send(sc.In, me, sc.Eof{}), x => IO.pure(Unit, Unit{}))

def sc.reader(+me: Chan(sc.In)) -> IO(Unit):
  IO.bind(Result<&1, &1, U32 & String, File>, Unit, File.open("/dev/stdin", "r"), r => sc.reader.got(me, r))

# five ticks a second, till the screen closes its inbox
def sc.ticker(n: Nat, +me: Chan(sc.In), r: Result<&1, &1, sc.In, Unit>) -> IO(Unit):
  match n r:
    case 1n+f Done{u}:
      do IO<Unit>:
        Unit <- IO.sleep(200)
        r2 : Result<&1, &1, sc.In, Unit> <- Chan.send(sc.In, me, sc.Tick{})
        sc.ticker(f, me, r2)
    case _ _:
      IO.pure(Unit, Unit{})

# Starting -----------------------------------------------------------------------

# the screen, run till the hub says Bye: hub its inbox, me ours, home (~ in
# paths), the history's file, the data dir
def sc.run(+hub: Chan(E.ev.Ev), +me: Chan(sc.In), +home: String, +hfile: String, +dir: String) -> IO(Unit):
  do IO<Unit>:
    r : U32 <- S.mu.raw(1, sc.back())
    Unit <- IO.write(sc.init())
    ws : U32 <- S.mu.winsize()
    hist : List<&2, String> <- sc.hist.load(hfile)
    now : Nat <- IO.now()
    +s0 : sc.S = sc.size(sc.S{sc.Cf{hub, me, home, hfile, dir}, D.ed.new(hist), sc.Tr{[], 16777216, 0, [], sc.An{0, 0, 0}, [], [], 0}, sc.Tm{80, 24, 2, True{}, 0}, sc.idle(), sc.U{now, 0n, "", False{}, False{}, "", sc.fd.none(), 0n}, sc.sel.none([]), Sp.sp.new(), sc.em.none(), sc.cp.none()}, ws)
    Unit <- IO.spawn(Unit, sc.reader(me))
    Unit <- IO.spawn(Unit, sc.ticker(sc.fuel(), me, Done{Unit{}}))
    +s0p : sc.S <- sc.phone(True{}, s0)
    +s1 : sc.S <- sc.draw(sc.dirty(s0p, 2))
    sc.loop(sc.fuel(), True{}, s1)
