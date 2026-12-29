
import Base
import ./Sys.bend as S
import ./Text.bend as T
import ./Json.bend as J
import ./Clock.bend as C
import ./IMap.bend as I
import ./Tree.bend as R
import ./View.bend as V
import ./Store.bend as St
import ./Memory.bend as M
import ./Api.bend as A
import ./Compact.bend as P
import ./Ev.bend as E
import ./Tools.bend as L
import ./Agent.bend as G
import ./Prompts.bend as Pr
import ./Term.bend as Tm
import ./Help.bend as Hl
import ./Export.bend as X
import ./Code.bend as Cc
import ./Pic.bend as Pc
import ./Screen.bend as Sc
import ./Session.bend as Sn
import ./Peer.bend as Pe
import ./Pretty.bend as Pp
import ./Emacs.bend as Em
import ./Remind.bend as Rd
import ./Usage.bend as Us
import ./Meta.bend as Mt
import ./Codex.bend as Cx
import ./Compactor.bend as Cm
import ./Agy.bend as Ay
import ./Restrict.bend as Rx

# Hub: the chat (the original's Server.ts Chat, for one user in one process). One
# computation owns the memory and all of the chat's state; everything else
# tells it what happened on its inbox (Ev.bend), and it answers, logs, prints
# and starts what comes next, one event at a time.
#
# One turn at a time. A message is logged as it comes; the running call takes
# it between tool calls if it goes whole beside its view, else the next call
# does. A call waits till every message before it is summarized (settle); its
# blocks are the view to its first message, the devices, the agents at work,
# then "Turn: the user's new message:" and the messages. A turn that ends well
# with a goal set asks whether it is met; unmet, the user's nudge goes on,
# with the next step the check names; waiting on the user, or stalled (two
# nudged turns without progress), a note and nothing more till their next
# message. An
# agent's report is a message of its own that starts a turn. What runs (the
# turn, the agents) is kept in view.json, and a start goes on with it, told so.
#
# Every def is prefixed `hb.` (a program's defs share one namespace).

def hb.turn.name() -> String:
  "mugen's turn"

def hb.searches() -> U32:
  10

# Settings: the API's, the data dir, the work dir, this device's name, the
# user's shell, their instructions (MUGEN_RULES' text), the compactor,
# whether this is a terminal (stdin and stdout), the jobs at once, fsync,
# home, the account, whether the terminal is a full screen (Screen.bend).
type hb.Cfg is Data:
  hb.Cfg{api: A.ap.Cfg, dir: String, work: String, host: String, shell: String, rules: String, compactor: Maybe<&2, A.ap.Pick>, tty: Bool, jobs: U32, sync: U32, home: String, acct: String, screen: Bool, version: String, access: Cm.cm.Access, epoch: Nat}

# a message logged: its pages [id, end), and a line of it for the screen
type hb.Msg is Data:
  hb.Msg{id: U32, end: U32, peek: String}

# an agent: its name, its effort ("" the chat's), its call's channel if one
# runs, whether a stop cut it, its replies so far, the view its calls get, its
# log's length, whether it is fresh (a clean start: no view, no user's
# instructions, only what its task hands it; spawn's `fresh`, /fresh)
type hb.Ag is Data:
  hb.Ag{name: String, effort: String, says: Maybe<&2, Chan(E.ev.Say)>, stop: Bool, replies: List<&2, String>, view: List<&2, V.vw.B>, n: U32, clean: Bool}

# the turn: none; waiting on summaries; its call running; its goal check
type hb.T is Data:
  hb.Idle{}
  hb.Settle{}
  hb.Call{says: Chan(E.ev.Say), wire: Nat}
  hb.Check{goal: String}

# a spawn or tell waiting on summaries
type hb.W is Data:
  hb.W{who: String, name: String, input: J.Json, reply: Chan(E.ev.Out)}

# The state: settings, the memory, the inbox, a channel nobody reads (the
# compactions' busy notes go there), the chat's pick; the turn, the messages
# waiting for it, those its call took, why it was stopped ("" not); the
# agents; the requests waiting; stdin ended; leaving; the status last shown.
# What the terminal shows besides the chat: the mode (0 auto: mugen runs its
# tools as it needs them; 1 plan: it reads and proposes, changing nothing),
# whether a prompt is due (shown once the hub is idle), and whether tmux was
# last told mugen works. On a full screen (Screen.bend): its inbox, whether a
# stop is to send the messages waiting at once (/now), what mugen was last
# said to do and since when (IO.now), how many messages its call started
# with or has taken since (the rest it was handed as it ran, the screen's
# "handed to mugen"), and the user's messages held,
# not logged yet, while mugen works (Up takes the newest back to edit).
# Whether the user's `!command` runs, and, while one runs in a tmux window
# of its own for a password, the status line's word of where ("" none).
# What /now last said of messages waiting on summaries, keyed by the first
# of them (said once, not on every press: hb.now.wait).
type hb.Ui is Data:
  hb.Ui{mode: U32, due: Bool, busy: Bool, scr: Maybe<&2, Chan(Sc.sc.In)>, force: Bool, what: String, t0: Nat, lead: U32, held: List<&2, Pe.pe.Held>, bang: Bool, term: String, late: Nat, said: String, pick: Nat}

type hb.S is Data:
  hb.S{cfg: hb.Cfg, mem: M.me.Mem, inbox: Chan(E.ev.Ev), junk: Chan(String), pick: A.ap.Pick, turn: hb.T, wait: List<&2, hb.Msg>, sent: List<&2, hb.Msg>, halt: String, agents: List<&2, hb.Ag>, reqs: List<&2, hb.W>, eof: Bool, quit: Bool, shown: String, ui: hb.Ui}

# Fields ---------------------------------------------------------------------

def hb.cfg(s: hb.S) -> hb.Cfg:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      c

def hb.mem(s: hb.S) -> M.me.Mem:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      m

def hb.inbox(s: hb.S) -> Chan(E.ev.Ev):
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      ib

def hb.junk(s: hb.S) -> Chan(String):
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      jk

def hb.pick(s: hb.S) -> A.ap.Pick:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      pk

def hb.turn(s: hb.S) -> hb.T:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      tu

def hb.wait(s: hb.S) -> List<&2, hb.Msg>:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      wa

def hb.halt(s: hb.S) -> String:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      ha

def hb.agents(s: hb.S) -> List<&2, hb.Ag>:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      ag

def hb.reqs(s: hb.S) -> List<&2, hb.W>:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      rq

def hb.with.cfg(s: hb.S, c2: hb.Cfg) -> hb.S:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      hb.S{c2, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}

def hb.with.mem(s: hb.S, m2: M.me.Mem) -> hb.S:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      hb.S{c, m2, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}

def hb.with.pick(s: hb.S, pk2: A.ap.Pick) -> hb.S:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      hb.S{c, m, ib, jk, pk2, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}

def hb.with.turn(s: hb.S, tu2: hb.T) -> hb.S:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      hb.S{c, m, ib, jk, pk, tu2, wa, se, ha, ag, rq, eo, qu, sh, ui}

def hb.with.wait(s: hb.S, wa2: List<&2, hb.Msg>) -> hb.S:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      hb.S{c, m, ib, jk, pk, tu, wa2, se, ha, ag, rq, eo, qu, sh, ui}

def hb.with.sent(s: hb.S, se2: List<&2, hb.Msg>) -> hb.S:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      hb.S{c, m, ib, jk, pk, tu, wa, se2, ha, ag, rq, eo, qu, sh, ui}

def hb.sent(s: hb.S) -> List<&2, hb.Msg>:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      se

def hb.with.halt(s: hb.S, ha2: String) -> hb.S:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      hb.S{c, m, ib, jk, pk, tu, wa, se, ha2, ag, rq, eo, qu, sh, ui}

def hb.with.agents(s: hb.S, ag2: List<&2, hb.Ag>) -> hb.S:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag2, rq, eo, qu, sh, ui}

def hb.with.reqs(s: hb.S, rq2: List<&2, hb.W>) -> hb.S:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq2, eo, qu, sh, ui}

def hb.eof(s: hb.S) -> Bool:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      eo

def hb.with.eof(s: hb.S) -> hb.S:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, True{}, qu, sh, ui}

def hb.quit(s: hb.S) -> Bool:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      qu

def hb.with.quit(s: hb.S) -> hb.S:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, True{}, sh, ui}

def hb.shown(s: hb.S) -> String:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      sh

def hb.with.shown(s: hb.S, sh2: String) -> hb.S:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh2, ui}

def hb.ui(s: hb.S) -> hb.Ui:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      ui

def hb.with.ui(s: hb.S, ui2: hb.Ui) -> hb.S:
  match s:
    case hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui}:
      hb.S{c, m, ib, jk, pk, tu, wa, se, ha, ag, rq, eo, qu, sh, ui2}

def hb.ui.mode(u: hb.Ui) -> U32:
  match u:
    case hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, lt, sd, pk}:
      m

def hb.ui.due(u: hb.Ui) -> Bool:
  match u:
    case hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, lt, sd, pk}:
      d

def hb.ui.busy(u: hb.Ui) -> Bool:
  match u:
    case hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, lt, sd, pk}:
      b

def hb.ui.scr(u: hb.Ui) -> Maybe<&2, Chan(Sc.sc.In)>:
  match u:
    case hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, lt, sd, pk}:
      sc

def hb.ui.force(u: hb.Ui) -> Bool:
  match u:
    case hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, lt, sd, pk}:
      fo

def hb.ui.what(u: hb.Ui) -> String:
  match u:
    case hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, lt, sd, pk}:
      wh

def hb.ui.t0(u: hb.Ui) -> Nat:
  match u:
    case hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, lt, sd, pk}:
      t0

def hb.ui.set(u: hb.Ui, +k: Nat, +m2: U32, +b2: Bool, +wh2: String, +t2: Nat) -> hb.Ui:
  match u:
    case hb.Ui{+m, +d, +b, sc, +fo, +wh, +t0, +ld, +hd, +bg, +tw, +lt, +sd, +pk}:
      hb.Ui{Bool.pick(U32, Nat.is_eq(k, 0n), m2, m), Bool.pick(Bool, Nat.is_eq(k, 1n), b2, d), Bool.pick(Bool, Nat.is_eq(k, 2n), b2, b), sc,
        Bool.pick(Bool, Nat.is_eq(k, 3n), b2, fo), Bool.pick(String, Nat.is_eq(k, 4n), wh2, wh), Bool.pick(Nat, Nat.is_eq(k, 4n), t2, t0), Bool.pick(U32, Nat.is_eq(k, 5n), m2, ld), hd,
        Bool.pick(Bool, Nat.is_eq(k, 6n), b2, bg), Bool.pick(String, Nat.is_eq(k, 7n), wh2, tw), lt, sd, Bool.pick(Nat, Nat.is_eq(k, 8n), t2, pk)}

def hb.ui.lead(u: hb.Ui) -> U32:
  match u:
    case hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, lt, sd, pk}:
      ld

def hb.with.lead(+s: hb.S, +n: U32) -> hb.S:
  hb.with.ui(s, hb.ui.set(hb.ui(s), 5n, n, False{}, "", 0n))

def hb.ui.held(u: hb.Ui) -> List<&2, Pe.pe.Held>:
  match u:
    case hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, lt, sd, pk}:
      hd

def hb.ui.with.held(u: hb.Ui, +h2: List<&2, Pe.pe.Held>) -> hb.Ui:
  match u:
    case hb.Ui{+m, +d, +b, sc, +fo, +wh, +t0, +ld, hd, +bg, +tw, +lt, +sd, +pk}:
      hb.Ui{m, d, b, sc, fo, wh, t0, ld, h2, bg, tw, lt, sd, pk}

def hb.held(+s: hb.S) -> List<&2, Pe.pe.Held>:
  hb.ui.held(hb.ui(s))

# whether the user's own shell command (`!command`) runs
def hb.ui.bang(u: hb.Ui) -> Bool:
  match u:
    case hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, lt, sd, pk}:
      bg

def hb.bang.on(+s: hb.S) -> Bool:
  hb.ui.bang(hb.ui(s))

def hb.with.bang(+s: hb.S, +b: Bool) -> hb.S:
  hb.with.ui(s, hb.ui.set(hb.ui(s), 6n, 0, b, "", 0n))

# the status line's word of a `!command` waiting in a window of its own
def hb.ui.term(u: hb.Ui) -> String:
  match u:
    case hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, lt, sd, pk}:
      tw

def hb.with.term(+s: hb.S, +t: String) -> hb.S:
  hb.with.ui(s, hb.ui.set(hb.ui(s), 7n, 0, False{}, t, 0n))

def hb.with.held(+s: hb.S, +h: List<&2, Pe.pe.Held>) -> hb.S:
  hb.with.ui(s, hb.ui.with.held(hb.ui(s), h))

# since when (IO.now) a message of the user's waits for mugen's call to read
# it, 0 if none does (the section Late messages)
def hb.ui.late(u: hb.Ui) -> Nat:
  match u:
    case hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, lt, sd, pk}:
      lt

def hb.ui.with.late(u: hb.Ui, +l2: Nat) -> hb.Ui:
  match u:
    case hb.Ui{+m, +d, +b, sc, +fo, +wh, +t0, +ld, +hd, +bg, +tw, lt, +sd, +pk}:
      hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, l2, sd, pk}

def hb.late(+s: hb.S) -> Nat:
  hb.ui.late(hb.ui(s))

def hb.with.late(+s: hb.S, +l: Nat) -> hb.S:
  hb.with.ui(s, hb.ui.with.late(hb.ui(s), l))

def hb.ui.said(u: hb.Ui) -> String:
  match u:
    case hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, lt, sd, pk}:
      sd

def hb.ui.with.said(u: hb.Ui, +s2: String) -> hb.Ui:
  match u:
    case hb.Ui{+m, +d, +b, sc, +fo, +wh, +t0, +ld, +hd, +bg, +tw, +lt, sd, +pk}:
      hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, lt, s2, pk}

def hb.now.said(+s: hb.S) -> String:
  hb.ui.said(hb.ui(s))

def hb.with.now.said(+s: hb.S, +k: String) -> hb.S:
  hb.with.ui(s, hb.ui.with.said(hb.ui(s), k))

def hb.ui.pick(u: hb.Ui) -> Nat:
  match u:
    case hb.Ui{m, d, b, sc, fo, wh, t0, ld, hd, bg, tw, lt, sd, pk}:
      pk

def hb.with.pick.ask(+s: hb.S, id: Nat) -> hb.S:
  hb.with.ui(s, hb.ui.set(hb.ui(s), 8n, 0, False{}, "", id))

def hb.with.mode(+s: hb.S, +m2: U32) -> hb.S:
  hb.with.ui(s, hb.ui.set(hb.ui(s), 0n, m2, False{}, "", 0n))

def hb.with.due(+s: hb.S, +d2: Bool) -> hb.S:
  hb.with.ui(s, hb.ui.set(hb.ui(s), 1n, 0, d2, "", 0n))

def hb.with.busy(+s: hb.S, +b2: Bool) -> hb.S:
  hb.with.ui(s, hb.ui.set(hb.ui(s), 2n, 0, b2, "", 0n))

def hb.with.force(+s: hb.S, +fo2: Bool) -> hb.S:
  hb.with.ui(s, hb.ui.set(hb.ui(s), 3n, 0, fo2, "", 0n))

def hb.with.what(+s: hb.S, +wh2: String, +t2: Nat) -> hb.S:
  hb.with.ui(s, hb.ui.set(hb.ui(s), 4n, 0, False{}, wh2, t2))

def hb.scr(+s: hb.S) -> Maybe<&2, Chan(Sc.sc.In)>:
  hb.ui.scr(hb.ui(s))

def hb.on.screen(+s: hb.S) -> Bool:
  Maybe.is_some(&2, Chan(Sc.sc.In), hb.scr(s))

# Thoughts: whether a call asks for its thoughts' summaries, to show them
# dim on the screen (/thoughts on|off). Off unless the user turned them on
# (the user, 12-16: "Off by default, with /thoughts on|off to turn them back
# on, and nothing written to thoughts.jsonl"): then no call asks for any,
# so none comes. Kept with the pick in view.json ("thoughts": true), and
# carried over when the pick changes (hb.kept.pick).
def hb.thoughts.of(+j: J.Json) -> Bool:
  Maybe.default(&2, Bool, J.js.bool(j, "thoughts"), False{})

def hb.thoughts.keep(drop: Bool, kv: J.JKv, tail: List<&2, J.JKv>) -> List<&2, J.JKv>:
  match drop:
    case True{}:
      tail
    case False{}:
      kv <> tail

def hb.thoughts.rest(kvs: List<&2, J.JKv>) -> List<&2, J.JKv>:
  match kvs:
    case []:
      []
    case J.JKv{+k, v} <> rest:
      hb.thoughts.keep(String.eq(k, "thoughts"), J.JKv{k, v}, hb.thoughts.rest(rest))

def hb.thoughts.kvs(j: J.Json) -> List<&2, J.JKv>:
  match j:
    case J.JObj{kvs}:
      hb.thoughts.rest(kvs)
    case _:
      []

# a pick's record with the flag set: the key only when on
def hb.thoughts.put(j: J.Json, on: Bool) -> J.Json:
  J.JObj{List.append(&2, J.JKv, hb.thoughts.kvs(j), Bool.pick(List<&2, J.JKv>, on, [J.JKv{"thoughts", J.JBool{True{}}}], []))}

def hb.thoughts(+s: hb.S) -> Bool:
  hb.thoughts.of(M.me.kept.pick(M.me.kept(hb.mem(s))))

# plan mode: mugen reads and proposes, changing nothing
def hb.plan(+s: hb.S) -> Bool:
  U32.is_eq(hb.ui.mode(hb.ui(s)), 1)

def hb.cfg.api(c: hb.Cfg) -> A.ap.Cfg:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      a

def hb.cfg.dir(c: hb.Cfg) -> String:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      d

def hb.cfg.work(c: hb.Cfg) -> String:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      w

def hb.cfg.host(c: hb.Cfg) -> String:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      h

def hb.cfg.shell(c: hb.Cfg) -> String:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      sh

def hb.cfg.rules(c: hb.Cfg) -> String:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      r

def hb.cfg.compactor(c: hb.Cfg) -> Maybe<&2, A.ap.Pick>:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      cp

def hb.on.gem(+s: hb.S) -> Bool:
  A.ap.gemini(A.ap.pick.id(hb.pick(s)))

# the chat's model is OpenAI's (on codex, with codex's own sign-in)
def hb.on.oai(+s: hb.S) -> Bool:
  A.ap.openai(A.ap.pick.id(hb.pick(s)))

# the chat's model is another's than Claude's: nothing of Claude's plan
# (its sign-in, its limits) is its own
def hb.on.ext(+s: hb.S) -> Bool:
  Bool.or(hb.on.gem(s), hb.on.oai(s))

# whose a model is: 0 Claude, 1 Gemini (agy), 2 OpenAI (codex), 3 Gemini REST API
def hb.stack(+id: String) -> Nat:
  Cm.cm.wire(id)

def hb.to.cm(p: A.ap.Pick) -> Cm.cm.Pick:
  match p:
    case A.ap.Pick{m, e, sp}:
      Cm.cm.Pick{m, e, sp}

def hb.from.cm(p: Cm.cm.Pick) -> A.ap.Pick:
  match p:
    case Cm.cm.Pick{m, e, sp}:
      A.ap.Pick{m, e, sp}

def hb.env.cm(m: Maybe<&2, A.ap.Pick>) -> Maybe<&2, Cm.cm.Pick>:
  match m:
    case Some{p}:
      Some{hb.to.cm(p)}
    case None{}:
      None{}

def hb.comp.choice.of(au: Maybe<&2, Bool>, mo: Maybe<&2, String>, +j: J.Json) -> Cm.cm.Choice:
  match au mo:
    case Some{True{}} _:
      Cm.cm.Auto{}
    case _ Some{+m}:
      +e = Maybe.default(&2, String, J.js.str(j, "effort"), Cm.cm.default.effort(m))
      +sp = Maybe.default(&2, String, J.js.str(j, "speed"), "slow")
      Cm.cm.Set{Cm.cm.Pick{m, Em.em.effort.fit(m, e), sp}}
    case _ _:
      Cm.cm.Unset{}

def hb.comp.choice(+s: hb.S) -> Cm.cm.Choice:
  +j = M.me.kept.compactor(M.me.kept(hb.mem(s)))
  hb.comp.choice.of(J.js.bool(j, "auto"), J.js.str(j, "model"), j)

# Relay lives with the auto choice in view.json. An explicit pin replaces
# that record. A missing flag (old chat) never opts in to a new provider.
def hb.relay(+s: hb.S) -> Bool:
  +j = M.me.kept.compactor(M.me.kept(hb.mem(s)))
  Maybe.default(&2, Bool, J.js.bool(j, "auto"), False{}) && Maybe.default(&2, Bool, J.js.bool(j, "relay"), False{})

def hb.relay.live(+s: hb.S) -> Bool:
  hb.relay(s) && hb.on.ext(s)

def hb.relay.label(+s: hb.S) -> String:
  Bool.pick(String, hb.relay(s), Bool.pick(String, hb.on.oai(s), "Relay 1/3", Bool.pick(String, hb.on.gem(s), "Relay 2/3", "Relay 3/3")), "Off")

def hb.comp.pinned.of(ch: Cm.cm.Choice, env: Maybe<&2, A.ap.Pick>) -> Bool:
  match ch:
    case Cm.cm.Set{p}:
      True{}
    case Cm.cm.Auto{}:
      False{}
    case Cm.cm.Unset{}:
      Maybe.is_some(&2, A.ap.Pick, env)

def hb.comp.pinned(+s: hb.S) -> Bool:
  hb.comp.pinned.of(hb.comp.choice(s), hb.cfg.compactor(hb.cfg(s)))

def hb.cfg.access(c: hb.Cfg) -> Cm.cm.Access:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      ga

def hb.cfg.epoch(c: hb.Cfg) -> Nat:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      ep

def hb.cfg.route(c: hb.Cfg, access: Cm.cm.Access, epoch: Nat) -> hb.Cfg:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, access, epoch}

# the compactor in force now: live /compactor Set > /compactor auto >
# MUGEN_COMPACTOR env > vendor auto (Compactor.bend cm.resolve)
def hb.compactor(+s: hb.S) -> A.ap.Pick:
  +id = A.ap.pick.id(hb.pick(s))
  +w = hb.stack(id)
  +p = Cm.cm.resolve(hb.comp.choice(s), hb.env.cm(hb.cfg.compactor(hb.cfg(s))), w)
  hb.from.cm(Cm.cm.effective(hb.comp.pinned(s), w, hb.cfg.access(hb.cfg(s)), id, p))

def hb.cfg.tty(c: hb.Cfg) -> Bool:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      t

def hb.cfg.home(c: hb.Cfg) -> String:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      ho

def hb.cfg.acct(c: hb.Cfg) -> String:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      ac

def hb.cfg.with.acct(c: hb.Cfg, ac2: String) -> hb.Cfg:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac2, sr, ve, ga, ep}

def hb.cfg.version(c: hb.Cfg) -> String:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      ve

def hb.dir(+s: hb.S) -> String:
  hb.cfg.dir(hb.cfg(s))

def hb.tty(+s: hb.S) -> Bool:
  hb.cfg.tty(hb.cfg(s))

# run/<who>: a call's control files (Tools.bend tl.Env)
def hb.ctl(+s: hb.S, +who: String) -> String:
  hb.dir(s) ++ "/run/" ++ Bool.pick(String, String.is_empty(who), "main", who)

# the system prompt with the user's instructions (Tools.system)
def hb.system(+s: hb.S, +head: String) -> String:
  head ++ "\n\n" ++ hb.cfg.rules(hb.cfg(s))

# the prompts, as Prompts.bend has them
def hb.master() -> String:
  Pr.pr.master()

def hb.sub() -> String:
  Pr.pr.sub.head() ++ "\n\n" ++ Pr.pr.view.doc() ++ "\n\n" ++ Pr.pr.devices()

# a fresh agent's system prompt (spawn's `fresh`, /fresh): a new mugen with
# no chat behind it, its task all it is given; no view's doc (it has none),
# and none of the user's instructions (hb.system's): what it should know of
# them, its task says. Its first words are a subagent's, as the stand-ins
# (tools/fakeapi.ts) tell an agent's call by them.
def hb.fresh.head() -> String:
  "You are a subagent of mugen, started fresh: a new mugen, an AI agent with\nno chat behind you. Another mugen, your parent, which works for one user\nin a single chat that never ends, gave you a task, and that task is all\nyou are given: you see nothing of the parent's chat, its memories or the\nuser's instructions, only what the task says and hands you (its text, and\nthe files and paths it names). Do the task yourself, with your tools,\nfrom what it gives you alone: don't look for the parent's chat or logs\n(mugen's data dir), as they are not yours to read.\n\nYour first message holds your chat with the parent so far, its lines as\n\"i|kind: text\": what you are (note), your task (user), and later all you\ndid and were told; zoom with your own name as id gives it whole. Your\nfinal reply is your report to the parent, and joins its chat. The parent\nmay send you more messages, even while you work: answer the last.\n\n" ++ Pr.pr.devices()

# Time ---------------------------------------------------------------------------

type hb.When is Data:
  hb.When{now: Nat, day: U32}

def hb.when() -> IO(hb.When):
  do IO<hb.When>:
    +now : Nat <- S.mu.wall()
    tz : U32 <- S.mu.tzoff(now)
    return hb.When{now, C.ck.local_day(now, tz)}

# Printing -------------------------------------------------------------------------

# an entry to the screen with the local time it is logged at (Sc.sc.PutAt:
# the screen shows it on the user's messages and mugen's answers)
def hb.put.now(+c: Chan(Sc.sc.In), +who: String, +kind: String, +text: String) -> IO(Unit):
  do IO<Unit>:
    +now : Nat <- S.mu.wall()
    tz : U32 <- S.mu.tzoff(now)
    Sc.sc.tell(c, Sc.sc.PutAt{who, kind, text, C.ck.local(now, tz)})

# a logged date (ISO) as the local time (ms; 0: none)
def hb.at.go(none: Bool, +date: String) -> IO(Nat):
  match none:
    case True{}:
      IO.pure(Nat, 0n)
    case False{}:
      +t = C.ck.parse(date)
      IO.bind(U32, Nat, S.mu.tzoff(t), tz => IO.pure(Nat, C.ck.local(t, tz)))

def hb.at.of(+date: String) -> IO(Nat):
  hb.at.go(Nat.is_lt(String.length(date), 20n), date)

# an entry shown: on the full screen, to it (the user's own words it showed
# as they were sent; mugen's answers with their time); else printed (a
# tool starting only on the screen)
def hb.print.on(m: Maybe<&2, Chan(Sc.sc.In)>, +s: hb.S, +who: String, +kind: String, +text: String) -> IO(Unit):
  match m:
    case Some{+c}:
      Bool.pick(IO(Unit), Bool.and(String.eq(kind, "user"), String.is_empty(who)), IO.pure(Unit, Unit{}),
        Bool.pick(IO(Unit), String.eq(kind, "mugen"), hb.put.now(c, who, kind, text), Sc.sc.tell(c, Sc.sc.Put{who, kind, text})))
    case None{}:
      Bool.pick(IO(Unit), Bool.or(String.eq(kind, "run"), Bool.and(hb.tty(s), Bool.and(String.eq(kind, "user"), String.is_empty(who)))), IO.pure(Unit, Unit{}),
        Bool.pick(IO(Unit), String.eq(kind, "usage"), Bool.pick(IO(Unit), hb.tty(s), IO.print(Tm.tm.status(True{}, Tm.tm.who(who) ++ text)), IO.pure(Unit, Unit{})),
          IO.print(Tm.tm.render(hb.tty(s), who, kind, text))))

def hb.print(+s: hb.S, +who: String, +kind: String, +text: String) -> IO(Unit):
  hb.print.on(hb.scr(s), s, who, kind, text)

# What mugen shows only on its screen (a command's reply, /status, /help),
# for mugen-web: run/said.jsonl, a JSON line each (when, what kind, the text
# without its colors). Its thoughts are written nowhere (till 0.46.4 they
# went to run/thoughts.jsonl, 51 MB of them by 12-16: the user, "nothing
# written to thoughts.jsonl")
def hb.pub.line(+path: String, +j: J.Json) -> IO(Unit):
  IO.bind(Result<&1, &1, U32 & String, Nat>, Unit, S.mu.append(path, J.js.write(j) ++ "\n", 0), r => IO.pure(Unit, Unit{}))

def hb.said.pub(+s: hb.S, +kind: String, +text: String) -> IO(Unit):
  do IO<Unit>:
    now : Nat <- S.mu.wall()
    hb.pub.line(hb.dir(s) ++ "/run/said.jsonl", J.JObj{[J.JKv{"date", J.JStr{C.ck.iso(now)}}, J.JKv{"kind", J.JStr{kind}}, J.JKv{"text", J.JStr{Pp.pp.clean(text)}}]})

# mugen's own word to the user: a line of the screen's, else a status line
def hb.say.on(m: Maybe<&2, Chan(Sc.sc.In)>, +s: hb.S, +text: String) -> IO(Unit):
  match m:
    case Some{+c}:
      Sc.sc.tell(c, Sc.sc.Put{"", "say", text})
    case None{}:
      IO.print(Tm.tm.status(hb.tty(s), text))

def hb.say(+s: hb.S, +text: String) -> IO(Unit):
  IO.bind(Unit, Unit, hb.say.on(hb.scr(s), s, text), u => hb.said.pub(s, "say", text))

# mugen's own text (the help, the status): a block of the screen's, else written
def hb.info.on(m: Maybe<&2, Chan(Sc.sc.In)>, +text: String) -> IO(Unit):
  match m:
    case Some{+c}:
      Sc.sc.tell(c, Sc.sc.Put{"", "info", text})
    case None{}:
      IO.print(text)

def hb.info(+s: hb.S, +text: String) -> IO(Unit):
  IO.bind(Unit, Unit, hb.info.on(hb.scr(s), text), u => hb.said.pub(s, "info", text))

# a page of help (Help.bend: markdown, the screen wraps it), told the
# screen, or printed as it is
def hb.help.on(m: Maybe<&2, Chan(Sc.sc.In)>, +text: String) -> IO(Unit):
  match m:
    case Some{+c}:
      Sc.sc.tell(c, Sc.sc.Put{"", "help", text})
    case None{}:
      IO.print(text)

# the same, written as it is (no newline added) off the screen
def hb.info.w.on(m: Maybe<&2, Chan(Sc.sc.In)>, +text: String) -> IO(Unit):
  match m:
    case Some{+c}:
      Sc.sc.tell(c, Sc.sc.Put{"", "info", text})
    case None{}:
      IO.write(text)

def hb.info.w(+s: hb.S, +text: String) -> IO(Unit):
  IO.bind(Unit, Unit, hb.info.w.on(hb.scr(s), text), u => hb.said.pub(s, "info", text))

# Compactions -----------------------------------------------------------------------

def hb.compact.ctl(+dir: String, +epoch: Nat, +l: U32, +i: U32) -> String:
  dir ++ "/run/compact." ++ U32.show(l) ++ "." ++ U32.show(i) ++ "." ++ Nat.show(epoch)

def hb.compact.clean(+ctl: String) -> IO(Unit):
  do IO<Unit>:
    a : Result<&1, &1, U32 & String, Unit> <- S.mu.unlink(ctl ++ ".active")
    b : Result<&1, &1, U32 & String, Unit> <- S.mu.unlink(ctl ++ ".stop")
    c : Result<&1, &1, U32 & String, Unit> <- S.mu.unlink(ctl ++ ".once.system")
    return Unit{}

# a job run: its line told to the hub
def hb.compact.ev(o: P.cp.Outcome, epoch: Nat, l: U32, i: U32) -> E.ev.Ev:
  match o:
    case P.cp.Outcome{q, line, x}:
      E.ev.Built{epoch, l, i, q, line}

# a restriction of a call of the hub's own (a summary's, a goal check's),
# told the hub as an agent's call tells it (Agent.bend ag.rx), where it came
def hb.rx.place(m: Maybe<&2, Rx.rx.R>, +place: String) -> String:
  match m:
    case Some{r}:
      Rx.rx.text(Rx.rx.with.place(r, place))
    case None{}:
      ""

def hb.rx.tell(+inbox: Chan(E.ev.Ev), +rx: String, +place: String) -> IO(Unit):
  Bool.pick(IO(Unit), String.is_empty(rx), IO.pure(Unit, Unit{}), E.ev.send(inbox, E.ev.Entry{"", "restricted", hb.rx.place(Rx.rx.read(rx), place)}))

def hb.compact(+relay: Bool, +epoch: Nat, +api: A.ap.Cfg, +cp: A.ap.Pick, +inbox: Chan(E.ev.Ev), +junk: Chan(String), +system: String, +ctl: String, j: M.me.Job) -> IO(Unit):
  match j:
    case M.me.Job{+l, +i, b, t}:
      do IO<Unit>:
        +out : P.cp.Outcome <- P.cp.build.ctl(relay, api, cp, system, junk, ctl, M.me.Job{l, i, b, t})
        Unit <- hb.rx.tell(inbox, P.cp.out.rx(out), "a summary")
        E.ev.send(inbox, hb.compact.ev(out, epoch, l, i))

# a call's control files made fresh: no stop asked, no pid
def hb.fresh(+ctl: String) -> IO(Unit):
  do IO<Unit>:
    r : Result<&1, &1, U32 & String, Unit> <- S.mu.unlink(ctl ++ ".stop")
    r2 : Result<&1, &1, U32 & String, Unit> <- S.mu.unlink(ctl ++ ".pid")
    r3 : Result<&1, &1, U32 & String, Unit> <- S.mu.unlink(ctl ++ ".cc.pid")
    r4 : Result<&1, &1, U32 & String, Unit> <- S.mu.unlink(ctl ++ ".cut")
    return Unit{}

def hb.job.start(+s: hb.S, j: M.me.Job) -> IO(Unit):
  match j:
    case M.me.Job{+l, +i, b, t}:
      +epoch = hb.cfg.epoch(hb.cfg(s))
      +ctl = hb.compact.ctl(hb.dir(s), epoch, l, i)
      do IO<Unit>:
        Unit <- hb.fresh(ctl)
        a : Result<&1, &1, U32 & String, Unit> <- S.mu.save(ctl ++ ".active", "", 0)
        IO.spawn(Unit, hb.compact(hb.relay.live(s), epoch, hb.cfg.api(hb.cfg(s)), hb.compactor(s), hb.inbox(s), hb.junk(s), hb.system(s, hb.master()), ctl, M.me.Job{l, i, b, t}))

def hb.jobs(js: List<&2, M.me.Job>, +s: hb.S) -> IO(Unit):
  match js:
    case []:
      IO.pure(Unit, Unit{})
    case j <> t:
      do IO<Unit>:
        Unit <- hb.job.start(s, j)
        hb.jobs(t, s)

def hb.mem.jobs(+s: hb.S, r: M.me.Mem & List<&2, M.me.Job>) -> IO(hb.S):
  match r:
    case (m, js):
      IO.bind(Unit, hb.S, hb.jobs(js, s), u => IO.pure(hb.S, hb.with.mem(s, m)))

def hb.when.day(w: hb.When) -> U32:
  match w:
    case hb.When{n, d}:
      d

# a compaction's line in, the jobs it starts started
def hb.built(+s: hb.S, +l: U32, +i: U32, line: Maybe<&2, String>) -> IO(hb.S):
  match line:
    case Some{x}:
      do IO<hb.S>:
        w : hb.When <- hb.when()
        r : M.me.Mem & List<&2, M.me.Job> <- M.me.done.job(hb.mem(s), hb.when.day(w), l, i, x)
        hb.mem.jobs(s, r)
    case None{}:
      do IO<hb.S>:
        w : hb.When <- hb.when()
        r : M.me.Mem & List<&2, M.me.Job> <- M.me.pump(M.me.unbusy(hb.mem(s), R.tr.slot(l, i)), hb.when.day(w))
        r2 : M.me.Mem & List<&2, M.me.Job> <- M.me.built.fin(r)
        hb.mem.jobs(s, r2)

# Retired completions may clean up only their own control files.
def hb.complete(m: Maybe<&2, Maybe<&2, String>>, +s: hb.S, +l: U32, +i: U32) -> IO(hb.S):
  match m:
    case None{}:
      IO.pure(hb.S, s)
    case Some{line}:
      hb.built(s, l, i, line)

def hb.when.now(w: hb.When) -> Nat:
  match w:
    case hb.When{n, d}:
      n

# Logging --------------------------------------------------------------------------

# a message logged, and where it went
type hb.P is Data:
  hb.P{s: hb.S, msg: hb.Msg}

def hb.p.s(p: hb.P) -> hb.S:
  match p:
    case hb.P{s, m}:
      s

def hb.p.msg(p: hb.P) -> hb.Msg:
  match p:
    case hb.P{s, m}:
      m

def hb.first.i(rs: List<&2, St.st.Root>, +d: U32) -> U32:
  match rs:
    case []:
      d
    case r <> t:
      St.st.root.i(r)

# a line of a message, for the screen: the user's own, else its kind's too
def hb.peek(+kind: String, +text: String) -> String:
  String.take(Bool.pick(String, String.eq(kind, "user"), "", kind ++ ": ") ++ Tm.tm.first.line(text, ""), 160n)

def hb.pushed(+s: hb.S, +peek: String, r: M.me.Mem & (List<&2, St.st.Root> & List<&2, M.me.Job>)) -> IO(hb.P):
  match r:
    case (+m, (rs, js)):
      do IO<hb.P>:
        Unit <- hb.jobs(js, s)
        return hb.P{hb.with.mem(s, m), hb.Msg{hb.first.i(rs, M.me.count(m)), M.me.count(m), peek}}

# to the chat (in pages), printed
def hb.push(+s: hb.S, +kind: String, +text: String) -> IO(hb.P):
  do IO<hb.P>:
    Unit <- hb.print(s, "", kind, text)
    +w : hb.When <- hb.when()
    r : M.me.Mem & (List<&2, St.st.Root> & List<&2, M.me.Job>) <- M.me.push(hb.mem(s), hb.when.now(w), hb.when.day(w), [M.me.msg(kind, text)])
    hb.pushed(s, hb.peek(kind, text), r)

# a note in the chat, why work ended as it did
def hb.note(+s: hb.S, +text: String) -> IO(hb.S):
  IO.bind(hb.P, hb.S, hb.push(s, "note", text), p => IO.pure(hb.S, hb.p.s(p)))

# Agents' logs -------------------------------------------------------------------------

def hb.ag.name(a: hb.Ag) -> String:
  match a:
    case hb.Ag{n, e, sa, st, r, v, k, cl}:
      n

def hb.ag.n(a: hb.Ag) -> U32:
  match a:
    case hb.Ag{n, e, sa, st, r, v, k, cl}:
      k

def hb.ag.find(as: List<&2, hb.Ag>, +name: String) -> Maybe<&2, hb.Ag>:
  match as:
    case []:
      None{}
    case +a <> rest:
      Bool.pick(Maybe<&2, hb.Ag>, String.eq(hb.ag.name(a), name), Some{a}, hb.ag.find(rest, name))

def hb.ag.set(as: List<&2, hb.Ag>, +a: hb.Ag) -> List<&2, hb.Ag>:
  match as:
    case []:
      [a]
    case +b <> +rest:
      Bool.pick(List<&2, hb.Ag>, String.eq(hb.ag.name(b), hb.ag.name(a)), a <> rest, b <> hb.ag.set(rest, a))

def hb.ag.count(a: hb.Ag, +k: U32) -> hb.Ag:
  match a:
    case hb.Ag{n, e, sa, st, r, v, c, cl}:
      hb.Ag{n, e, sa, st, r, v, k, cl}

# an entry in an agent's log, printed
def hb.alog(+s: hb.S, +a: hb.Ag, +kind: String, +text: String) -> IO(hb.S):
  +name = hb.ag.name(a)
  +k = hb.ag.n(a)
  do IO<hb.S>:
    Unit <- hb.print(s, name, kind, text)
    w : hb.When <- hb.when()
    Unit <- St.st.agent.append(hb.dir(s), name, M.me.agent.root(k, kind, text, hb.when.now(w)))
    return hb.with.agents(s, hb.ag.set(hb.agents(s), hb.ag.count(a, (k + 1 : U32))))

def hb.alog.by(+s: hb.S, m: Maybe<&2, hb.Ag>, +kind: String, +text: String) -> IO(hb.S):
  match m:
    case Some{a}:
      hb.alog(s, a, kind, text)
    case None{}:
      IO.pure(hb.S, s)

# Turns ------------------------------------------------------------------------------

def hb.busy(+t: hb.T) -> Bool:
  match t:
    case hb.Idle{}:
      False{}
    case _:
      True{}

def hb.ag.running(a: hb.Ag) -> Bool:
  match a:
    case hb.Ag{n, e, Some{c}, st, r, v, k, cl}:
      True{}
    case _:
      False{}

def hb.working(as: List<&2, hb.Ag>) -> List<&2, String>:
  match as:
    case []:
      []
    case +a <> rest:
      List.append(&2, String, Bool.pick(List<&2, String>, hb.ag.running(a), [hb.ag.name(a)], []), hb.working(rest))

def hb.ag.clean(a: hb.Ag) -> Bool:
  match a:
    case hb.Ag{n, e, sa, st, r, v, k, cl}:
      cl

# the blind agents the chat knows (fresh ones: they see nothing of it), at
# work or not: the screen and mugen-web show them in a colour of their own
def hb.blind(as: List<&2, hb.Ag>) -> List<&2, String>:
  match as:
    case []:
      []
    case +a <> rest:
      List.append(&2, String, Bool.pick(List<&2, String>, hb.ag.clean(a), [hb.ag.name(a)], []), hb.blind(rest))

# what runs: mugen's turn, the agents at work (Chat.running)
def hb.running(+s: hb.S) -> List<&2, String>:
  List.append(&2, String, Bool.pick(List<&2, String>, hb.busy(hb.turn(s)), [hb.turn.name()], []), hb.working(hb.agents(s)))

# the agents at work now, at the start of each call's message (Tools.at_work)
def hb.at.work(+s: hb.S) -> String:
  +names = hb.working(hb.agents(s))
  "Agents at work now: " ++ Bool.pick(String, List.is_empty(&2, String, names), "none.", T.tx.join(names, ", ") ++ ".") ++ "\n\n"

def hb.devices(+s: hb.S) -> String:
  L.tl.devices(hb.cfg.host(hb.cfg(s)))

def hb.tools.env(+s: hb.S, +who: String) -> L.tl.Env:
  +c = hb.cfg(s)
  L.tl.Env{hb.cfg.host(c), hb.cfg.work(c), Bool.pick(String, String.is_empty(who), "main", who), hb.cfg.shell(c), hb.ctl(s, who), hb.dir(s) ++ "/run/groups"}

def hb.env(+s: hb.S, +who: String) -> G.ag.Env:
  G.ag.Env{hb.cfg.api(hb.cfg(s)), hb.inbox(s), who, String.is_empty(who), hb.tools.env(s, who)}

# the view to message `end`, in blocks (Memory.view)
def hb.view(+s: hb.S, +end: U32) -> List<&2, V.vw.B>:
  V.vw.blocks(M.me.nodes(hb.mem(s)), V.vw.parts(M.me.view(hb.mem(s))), end)

def hb.msg.end(m: hb.Msg) -> U32:
  match m:
    case hb.Msg{i, e, pk}:
      e

def hb.msg.id(m: hb.Msg) -> U32:
  match m:
    case hb.Msg{i, e, pk}:
      i

def hb.say.if(b: Bool, +s: hb.S, +a: U32, +e: U32) -> IO(String):
  match b:
    case True{}:
      M.me.say(hb.mem(s), a, e)
    case False{}:
      IO.pure(String, "")

# the texts of the messages from `from` on (Chat.call's says)
def hb.says(ms: List<&2, hb.Msg>, +s: hb.S, +from: U32) -> IO(List<&2, String>):
  match ms:
    case []:
      IO.pure(List<&2, String>, [])
    case hb.Msg{+i, +e, pk} <> rest:
      +keep = U32.is_gt(e, from)
      do IO<List<&2, String>>:
        +t : String <- hb.say.if(keep, s, U32.max(i, from), e)
        ts : List<&2, String> <- hb.says(rest, s, from)
        return List.append(&2, String, Bool.pick(List<&2, String>, keep, [t], []), ts)

# what a turn in plan mode is told, after the agents at work
def hb.plan.note() -> String:
  "Plan mode: the user wants a plan, not changes. Read what you need (zoom, read, date, web search), then answer with a plan. shell, write, edit, spawn and tell are off until the user switches back to auto mode.\n\n"

# (the images the new messages name after them, Pic.bend)
def hb.turn.ask(+s: hb.S, +from: U32, +text: String, pics: List<&2, String>) -> A.ap.Ask:
  +plan = hb.plan(s)
  A.ap.Ask{hb.pick(s), hb.system(s, hb.master()),
    List.concat(&2, V.vw.B, [hb.view(s, from), [V.vw.B{hb.devices(s), False{}}, V.vw.B{hb.at.work(s), False{}}],
      Bool.pick(List<&2, V.vw.B>, plan, [V.vw.B{hb.plan.note(), False{}}], []), [V.vw.B{Pr.pr.head() ++ text, True{}}], Pc.pc.blocks(pics)]),
    Bool.pick(List<&2, J.Json>, plan, L.tl.plan(), L.tl.main()), hb.searches(), False{}, hb.thoughts(s)}

# the turn's call started on the messages waiting, from message `from`
def hb.call(+s: hb.S, +from: U32) -> IO(hb.S):
  +msgs = hb.wait(s)
  do IO<hb.S>:
    +texts : List<&2, String> <- hb.says(msgs, s, from)
    pics : List<&2, String> <- Pc.pc.named(hb.dir(s), T.tx.join(texts, "\n"))
    +says : Chan(E.ev.Say) <- Chan.new(E.ev.Say, 256)
    Unit <- hb.fresh(hb.ctl(s, ""))
    Unit <- IO.spawn(Unit, G.ag.run(hb.env(s, ""), hb.turn.ask(s, from, T.tx.join(texts, "\n\n"), pics), says))
    return hb.with.lead(hb.with.shown(hb.with.halt(hb.with.sent(hb.with.wait(hb.with.turn(hb.with.late(s, 0n), hb.Call{says, hb.stack(A.ap.pick.id(hb.pick(s)))}), []), msgs), ""), ""), U32.from_nat(List.length(&2, hb.Msg, msgs)))

def hb.wait.first(ws: List<&2, hb.Msg>, +d: U32) -> U32:
  match ws:
    case []:
      d
    case hb.Msg{i, e, pk} <> t:
      i

def hb.first(+s: hb.S) -> U32:
  M.me.first(M.me.ready.of(hb.mem(s)), M.me.count(hb.mem(s)), 0n)

def hb.pick.model(p: A.ap.Pick) -> String:
  match p:
    case A.ap.Pick{m, e, sp}:
      m

def hb.summing(+s: hb.S, +from: U32) -> IO(hb.S):
  +text = "summarizing " ++ U32.show((from - hb.first(s) : U32)) ++ " messages before the turn (on " ++ hb.pick.model(hb.compactor(s)) ++ ")"
  Bool.pick(IO(hb.S), Bool.or(Bool.not(hb.tty(s)), String.eq(hb.shown(s), text)), IO.pure(hb.S, s),
    Bool.pick(IO(hb.S), hb.on.screen(s), IO.pure(hb.S, hb.with.shown(s, text)), IO.bind(Unit, hb.S, IO.print(Tm.tm.status(True{}, text)), u => IO.pure(hb.S, hb.with.shown(s, text)))))

# a turn waiting on summaries: its call once every message before its first
# whole one is built (Chat.call's settle)
def hb.settle(+s: hb.S) -> IO(hb.S):
  do IO<hb.S>:
    +from : U32 <- M.me.whole(hb.mem(s), hb.wait.first(hb.wait(s), M.me.count(hb.mem(s))))
    Bool.pick(IO(hb.S), U32.is_ge(hb.first(s), from), hb.call(s, from), hb.summing(s, from))

def hb.queue(+s: hb.S, +msg: hb.Msg) -> hb.S:
  hb.with.wait(s, List.append(&2, hb.Msg, hb.wait(s), [msg]))

def hb.sent.ok(+s: hb.S, +msg: hb.Msg, r: Result<&1, &1, E.ev.Say, Unit>) -> hb.S:
  match r:
    case Done{u}:
      hb.with.sent(s, List.append(&2, hb.Msg, hb.sent(s), [msg]))
    case Fail{x}:
      hb.queue(s, msg)

def hb.send.call(+s: hb.S, +says: Chan(E.ev.Say), +msg: hb.Msg) -> IO(hb.S):
  do IO<hb.S>:
    t : String <- M.me.say(hb.mem(s), hb.msg.id(msg), hb.msg.end(msg))
    r : Result<&1, &1, E.ev.Say, Unit> <- Chan.send(E.ev.Say, says, E.ev.Text{t})
    return hb.sent.ok(s, msg, r)

def hb.take.on(t: hb.T, +s: hb.S, +msg: hb.Msg) -> IO(hb.S):
  match t:
    case hb.Call{+says, wire}:
      do IO<hb.S>:
        +w : U32 <- M.me.whole(hb.mem(s), hb.msg.id(msg))
        Bool.pick(IO(hb.S), U32.is_eq(w, hb.msg.id(msg)), hb.send.call(s, says, msg), IO.pure(hb.S, hb.queue(s, msg)))
    case _:
      IO.pure(hb.S, hb.queue(s, msg))

# a message logged, to the running call if it goes whole beside its view,
# else waiting for the next (Chat.take)
def hb.take(+s: hb.S, +msg: hb.Msg) -> IO(hb.S):
  hb.take.on(hb.turn(s), s, msg)

# the turn's call took n more of the messages handed to it (E.ev.Took):
# read, they leave the screen's "handed to mugen" (the sent past the lead)
def hb.took(mine: Bool, +s: hb.S, +n: U32) -> hb.S:
  match mine:
    case True{}:
      hb.with.lead(s, (hb.ui.lead(hb.ui(s)) + n : U32))
    case False{}:
      s

# the turn ends: its stop's note, if any; nothing waits
def hb.rest(+s: hb.S) -> IO(hb.S):
  +s2 = hb.with.force(hb.with.wait(hb.with.sent(hb.with.turn(hb.with.late(s, 0n), hb.Idle{}), []), []), False{})
  Bool.pick(IO(hb.S), String.is_empty(hb.halt(s)), IO.pure(hb.S, s2), IO.bind(hb.S, hb.S, hb.note(s2, hb.halt(s)), s3 => IO.pure(hb.S, hb.with.halt(s3, ""))))

# a stop to send the messages waiting (/now): its note, and on with them
def hb.forced(+s: hb.S) -> IO(hb.S):
  IO.bind(hb.S, hb.S, hb.note(hb.with.force(hb.with.halt(s, ""), False{}), hb.halt(s)), s2 => IO.pure(hb.S, hb.with.turn(s2, hb.Settle{})))

# after a call or a check: on while messages wait (and no stop came, or one
# that was to send them)
def hb.go.on(+s: hb.S) -> IO(hb.S):
  +waits = Bool.not(List.is_empty(&2, hb.Msg, hb.wait(s)))
  Bool.pick(IO(hb.S), Bool.and(String.is_empty(hb.halt(s)), waits), IO.pure(hb.S, hb.with.turn(s, hb.Settle{})),
    Bool.pick(IO(hb.S), Bool.and(hb.ui.force(hb.ui(s)), waits), hb.forced(s), hb.rest(s)))

def hb.chop(+text: String) -> String:
  Bool.pick(String, String.ends_with(text, "."), String.reverse(String.drop(String.reverse(text), 1n)), text)

def hb.goal(+s: hb.S) -> Maybe<&2, String>:
  M.me.kept.goal(M.me.kept(hb.mem(s)))

def hb.line.of(+i: U32, m: Maybe<&2, St.st.Root>) -> String:
  match m:
    case Some{+r}:
      R.tr.line(R.tr.P{0, i}, St.st.root.kind(r) ++ ": " ++ St.st.root.text(r)) ++ "\n"
    case None{}:
      ""

# the user's goal, asked of the chat's model without tools, on the chat as it
# is now (Chat.check): the view to the messages whole, those as lines, the goal
def hb.lines(n: Nat, +s: hb.S, +i: U32, acc: List<&2, String>) -> IO(List<&2, String>):
  match n:
    case 0n:
      IO.pure(List<&2, String>, List.reverse(&2, String, acc))
    case 1n+f:
      do IO<List<&2, String>>:
        m : Maybe<&2, St.st.Root> <- St.st.message(hb.dir(s), i)
        hb.lines(f, s, (i + 1 : U32), hb.line.of(i, m) <> acc)

def hb.goal.ev(+goal: String, wire: Nat, e: P.cp.End) -> E.ev.Ev:
  match e:
    case P.cp.End{ok, text, stop, x}:
      E.ev.Goal{goal, ok, text, wire, U32.is_eq(stop, 7)}

def hb.goal.run(+c: A.ap.Cfg, +inbox: Chan(E.ev.Ev), +junk: Chan(String), +ctl: String, +a: A.ap.Ask, +goal: String) -> IO(Unit):
  do IO<Unit>:
    +s : A.ap.Step <- A.ap.step(c, a, [A.ap.User{A.ap.ask.blocks(a)}], junk, ctl)
    Unit <- hb.rx.tell(inbox, A.ap.step.rx(s), "a goal check")
    E.ev.send(inbox, hb.goal.ev(goal, hb.stack(A.ap.pick.id(A.ap.ask.pick(a))), P.cp.route(True{}, s)))

# the note of a goal that waits on the user (the check answered wait): no
# nudge, so no turn asks the same questions again; the goal stays
def hb.goal.wait.say() -> String:
  "The goal waits for you: its next step needs your answer or approval. It is checked again after your next message; /halt drops it."

def hb.check(+s: hb.S, +goal: String) -> IO(hb.S):
  do IO<hb.S>:
    +at : U32 <- M.me.whole(hb.mem(s), 0)
    tail : List<&2, String> <- hb.lines(U32.to_nat((M.me.count(hb.mem(s)) - at : U32)), s, at, [])
    +a : A.ap.Ask = A.ap.Ask{hb.pick(s), Pr.pr.goal(), List.append(&2, V.vw.B, hb.view(s, at), [V.vw.B{T.tx.concat(tail) ++ Pr.pr.goal.ask() ++ goal, True{}}]), [], 0, False{}, False{}}
    Unit <- hb.fresh(hb.ctl(s, ""))
    Unit <- IO.spawn(Unit, hb.goal.run(hb.cfg.api(hb.cfg(s)), hb.inbox(s), hb.junk(s), hb.ctl(s, ""), a, goal))
    return hb.with.turn(s, hb.Check{goal})

def hb.requeue(+sent: List<&2, hb.Msg>, +left: U32, +wait: List<&2, hb.Msg>) -> List<&2, hb.Msg>:
  List.append(&2, hb.Msg, List.drop(&2, hb.Msg, sent, Nat.sub(List.length(&2, hb.Msg, sent), U32.to_nat(left))), wait)

def hb.ended.goal(+s: hb.S, check: Bool, g: Maybe<&2, String>) -> IO(hb.S):
  match check g:
    case True{} Some{+goal}:
      hb.check(s, goal)
    case _ _:
      hb.go.on(s)

# Usage limits -------------------------------------------------------------------------
#
# A turn that stopped at a usage limit (its answer "You've hit your session
# limit · resets 3am (...)", or run/limits.json "rejected" until a time to
# come) goes on by itself: a minute after the limit resets (resetsAt), or,
# with no time known, every 30 minutes, mugen tells itself to go on, if the
# chat has had nothing since and nothing runs. A message of the user's before
# then goes on at once (and stops at the limit again if it still holds).

def hb.is.idle(t: hb.T) -> Bool:
  match t:
    case hb.Idle{}:
      True{}
    case _:
      False{}

# a local time (ms) as its hour and minute, or its date
def hb.hm(+ms: Nat, +tz: U32) -> String:
  String.take(String.drop(C.ck.show(ms, tz), 11n), 5n)

# when a limit holds until (ms), from limits.json: 0 when none does
def hb.limit.of(+j: J.Json) -> Nat:
  +info = Maybe.default(&2, J.Json, J.js.field(j, "info"), J.JObj{[]})
  +status = Maybe.default(&2, String, J.js.str(info, "status"), "")
  Bool.pick(Nat, String.eq(status, "rejected"), Nat.mul(Maybe.default(&2, Nat, J.js.num(info, "resetsAt"), 0n), 1000n), 0n)

def hb.limit.json(m: Maybe<&2, J.Json>) -> Nat:
  match m:
    case Some{+j}:
      hb.limit.of(j)
    case None{}:
      0n

def hb.limit.got(r: Result<&1, &1, U32 & String, String>) -> Nat:
  match r:
    case Done{t}:
      hb.limit.json(J.js.read(t))
    case Fail{e}:
      0n

# the turn's last answer says it hit a limit
def hb.limit.said(m: Maybe<&2, St.st.Root>) -> Bool:
  match m:
    case Some{+r}:
      Bool.and(String.eq(St.st.root.kind(r), "mugen"), String.starts_with(St.st.root.text(r), "You've hit your "))
    case None{}:
      False{}

# the chat's last message is the note that its turn stopped at a usage limit
# (hb.limited's): nothing came since
def hb.limit.noted(m: Maybe<&2, St.st.Root>) -> Bool:
  match m:
    case Some{+r}:
      Bool.and(String.eq(St.st.root.kind(r), "note"), Bool.or(
        String.starts_with(St.st.root.text(r), "Usage limit: resets at "),
        String.starts_with(St.st.root.text(r), "Usage limit: mugen goes on by itself")))
    case None{}:
      False{}

# Use the same local clock for reset and retry. Show the date whenever it
# changes, even for a one-minute wait across midnight.
def hb.limit.when(+wake: Nat, now: Nat, +tz: U32) -> String:
  +time = C.ck.show(wake, tz)
  Bool.pick(String, String.eq(String.take(time, 10n), String.take(C.ck.show(now, tz), 10n)),
    hb.hm(wake, tz), String.take(time, 16n))

def hb.limit.note(known: Bool, at: Nat, +wake: Nat, +now: Nat, +tz: U32) -> String:
  match known:
    case True{}:
      "Usage limit: resets at " ++ hb.limit.when(at, now, tz) ++ ". Mugen retries at "
        ++ hb.limit.when(wake, now, tz) ++ " (one minute later). Send a message to try sooner."
    case False{}:
      "Usage limit: mugen goes on by itself at " ++ hb.limit.when(wake, now, tz)
        ++ " (reset time unknown; retries every 30 minutes). Send a message to try sooner."

# (a computation of its own: sleeps, then tells the hub)
def hb.limit.wait(+inbox: Chan(E.ev.Ev), +at: U32, +secs: U32) -> IO(Unit):
  do IO<Unit>:
    o : S.mu.Out <- S.mu.run("sleep", [U32.show(secs)], "", 64, (secs * 1000 + 60000 : U32))
    E.ev.send(inbox, E.ev.Resume{at})

# Signed in outside the chat: while the turn waits at a limit, on Claude
# Code, a computation of its own watches for a sign-in outside the chat
# (`mugen login` or `claude auth login` in another window): who is signed in
# is asked (claude auth status) when Claude Code's credentials file changes
# (in its config dir, as Claude Code keeps it: $CLAUDE_CONFIG_DIR, else
# ~/.claude), and every 5 minutes (credentials kept elsewhere, as in macOS's
# keychain). Another account than the one at the limit is told the hub
# (ev.Signed), which goes on as after /login (hb.login.seen). The watch ends
# at the limit's wake, when the chat moves on (its log, main, changes) or
# mugen ends; a /login of the chat's own (run/login/now there, or run/login
# changed) is /login's to tell, not the watch's.

# $0 the chat's log, $1 till when (Unix s), $2 mugen's pid, $3 run/login.
# Prints seen (the credentials changed, or 5 minutes went by), else nothing
def hb.limit.look.sh() -> String:
  "l=$0 e=$1 b=$2 d=$3\nc=\"${CLAUDE_CONFIG_DIR:-$HOME/.claude}/.credentials.json\"\nmt() { stat -c '%y %s' \"$1\" 2> /dev/null || stat -f '%m %z' \"$1\" 2> /dev/null; }\nt=$(mt \"$c\") m=$(mt \"$l\") r=$(mt \"$d\") i=0\nwhile [ \"$(date +%s)\" -lt \"$e\" ]; do\n  sleep 2; i=$((i+1))\n  kill -0 \"$b\" 2> /dev/null || exit 0\n  [ \"$(mt \"$l\")\" = \"$m\" ] || exit 0\n  u=$(mt \"$c\") q=$(mt \"$d\")\n  if [ -e \"$d/now\" ] || [ \"$q\" != \"$r\" ]; then t=$u r=$q i=0; continue; fi\n  if [ \"$u\" != \"$t\" ] || [ $i -ge 150 ]; then sleep 1; echo seen; exit 0; fi\ndone\n"

def hb.limit.text(o: S.mu.Out) -> String:
  match o:
    case S.mu.Out{st, out, err}:
      out

# `claude auth status --json`, run as /login runs Claude Code (no API key)
def hb.limit.status(+prog: String) -> IO(S.mu.Out):
  S.mu.run("env", ["-u", "ANTHROPIC_API_KEY", "-u", "ANTHROPIC_AUTH_TOKEN", prog, "auth", "status", "--json"], "", 65536, 60000)

# who it says is signed in ("" no one)
def hb.limit.acct(+status: String) -> String:
  Bool.pick(String, Nat.is_eq(Cc.cc.signed(status), 2n), Cc.cc.acct(Maybe.default(&2, J.Json, J.js.read(status), J.JNull{})), "")

# what comes of a step: the watch said seen (1: ask who), or ended (3); who
# was asked: another account than `was` (2: tell), else watch again (0)
def hb.limit.saw(+out: String) -> Nat:
  Bool.pick(Nat, String.starts_with(out, "seen"), 1n, 3n)

def hb.limit.other(+status: String, +was: String) -> Nat:
  +now = hb.limit.acct(status)
  Bool.pick(Nat, Bool.and(Bool.not(String.is_empty(now)), Bool.not(String.eq(now, was))), 2n, 0n)

# (a computation of its own) step k: 4 asks who is at the limit (was); 0
# watches; 1 asks who now; 2 tells the hub (out, the status); 3 ends. n, a
# step's fuel (a watch ends in 5 minutes at most: 100000 outlast any limit)
def hb.limit.look(n: Nat, k: Nat, +out: String, +inbox: Chan(E.ev.Ev), +at: U32, +prog: String, +dir: String, +pid: U32, +end: Nat, +was: String) -> IO(Unit):
  match n k:
    case 1n+f 0n:
      IO.bind(S.mu.Out, Unit, S.mu.run("bash", ["-c", hb.limit.look.sh(), dir ++ "/main", Nat.show(end), U32.show(pid), dir ++ "/run/login"], "", 64, 2000000000),
        o => hb.limit.look(f, hb.limit.saw(hb.limit.text(o)), "", inbox, at, prog, dir, pid, end, was))
    case 1n+f 1n:
      IO.bind(S.mu.Out, Unit, hb.limit.status(prog), +st => hb.limit.look(f, hb.limit.other(hb.limit.text(st), was), hb.limit.text(st), inbox, at, prog, dir, pid, end, was))
    case _ 2n:
      E.ev.send(inbox, E.ev.Signed{at, out})
    case 1n+f 4n:
      IO.bind(S.mu.Out, Unit, hb.limit.status(prog), st => hb.limit.look(f, 0n, "", inbox, at, prog, dir, pid, end, hb.limit.acct(hb.limit.text(st))))
    case _ _:
      IO.pure(Unit, Unit{})

# the watch started, where the chat runs on Claude Code
def hb.limit.watch(on: Bool, +s: hb.S, +end: Nat) -> IO(Unit):
  match on:
    case True{}:
      IO.bind(U32, Unit, S.mu.pid(), pid => IO.spawn(Unit, hb.limit.look(100000n, 4n, "", hb.inbox(s), M.me.count(hb.mem(s)), Cc.cc.cfg.prog(A.ap.cfg.cc(hb.cfg.api(hb.cfg(s)))), hb.dir(s), pid, end, "")))
    case False{}:
      IO.pure(Unit, Unit{})

def hb.limited(+s: hb.S, +now: Nat, +tz: U32, +at: Nat) -> IO(hb.S):
  +known = Nat.is_gt(at, now)
  +wake = Bool.pick(Nat, known, Nat.add(at, 60000n), Nat.add(now, 1800000n))
  do IO<hb.S>:
    +s2 : hb.S <- hb.note(s, hb.limit.note(known, at, wake, now, tz))
    Unit <- IO.spawn(Unit, hb.limit.wait(hb.inbox(s2), M.me.count(hb.mem(s2)), U32.from_nat(Nat.div(Nat.sub(wake, now), 1000n))))
    Unit <- hb.limit.watch(Cc.cc.claude(A.ap.cfg.cc(hb.cfg.api(hb.cfg(s2)))), s2, Nat.div(wake, 1000n))
    return s2

# Refusals -----------------------------------------------------------------------------

# A turn's call the model's safeguards stopped (Agent.bend ag.cc.refusal;
# the API's stop "refusal", Api.bend) is asked once more by mugen itself: a
# new call, its message a note of mugen's that says what the user wants
# (12-16: "I do not want reasoning extraction of any kind"; "in the retry
# be explicit that it should NOT show thinking/reasoning"; "have the
# recovery message after a stoppage of this kind remind that in the
# chat"). The note is kept in the chat, so every later call reads it. A
# call that note started is not asked again: its refusal is noted, with the
# same words, and mugen waits for a message.
def hb.refusal.is(+text: String) -> Bool:
  Bool.or(String.starts_with(text, "stopped: a refusal"), String.starts_with(text, "stopped: refusal"))

def hb.refusal.rule() -> String:
  "The user wants no reasoning extraction of any kind: do NOT show, quote, restate, summarize or ask for thinking or reasoning (yours or any model's), in replies, files, tool calls or agents' tasks, and do not read or print it from session logs or transcripts. Give results, actions and short conclusions only."

def hb.refusal.head() -> String:
  "(mugen, not the user) The model's safeguards stopped the last reply"

def hb.refusal.say() -> String:
  hb.refusal.head() ++ " (a refusal). " ++ hb.refusal.rule() ++ " Continue the interrupted turn that way: check the view and the last tool results first, and do not repeat completed actions."

# whether the call's messages hold mugen's note (its peek: hb.peek)
def hb.refusal.asked(ms: List<&2, hb.Msg>) -> Bool:
  match ms:
    case []:
      False{}
    case hb.Msg{i, e, +pk} <> rest:
      Bool.or(String.starts_with(pk, "note: " ++ hb.refusal.head()), hb.refusal.asked(rest))

def hb.refusal.again(+s: hb.S, +ok: Bool, +text: String) -> Bool:
  Bool.not(ok) && String.is_empty(hb.halt(s)) && Bool.not(hb.quit(s)) && hb.refusal.is(text) && Bool.not(hb.refusal.asked(hb.sent(s)))

# the turn's call failed: at a usage limit (on Claude; never on Gemini, and
# codex's own limit is said as codex says it), mugen goes on by itself
# later; else it waits for a message (after a refusal, with what the user
# wants said again: hb.refusal.rule)
def hb.failed(+s: hb.S, +text: String) -> IO(hb.S):
  do IO<hb.S>:
    +now : Nat <- S.mu.wall()
    tz : U32 <- S.mu.tzoff(now)
    r : Result<&1, &1, U32 & String, String> <- S.mu.read_file(hb.dir(s) ++ "/run/limits.json")
    +at : Nat = Bool.pick(Nat, hb.on.ext(s), 0n, hb.limit.got(r))
    +n : U32 = M.me.count(hb.mem(s))
    m : Maybe<&2, St.st.Root> <- St.st.message(hb.dir(s), Bool.pick(U32, U32.is_eq(n, 0), 0, (n - 1 : U32)))
    +hit : Bool = Bool.and(Bool.not(hb.on.ext(s)), Bool.or(Nat.is_gt(at, now), Bool.and(Bool.not(U32.is_eq(n, 0)), hb.limit.said(m))))
    Bool.pick(IO(hb.S), hit, hb.limited(s, now, tz, at), hb.note(s, "No reply: " ++ hb.chop(text) ++ ". " ++ Bool.pick(String, hb.refusal.is(text), hb.refusal.rule() ++ " ", "") ++ "Send a message to try again."))

# what mugen says for itself when the limit has reset
def hb.limit.say() -> String:
  "(mugen, not the user) The usage limit you stopped at has reset: go on with what you were doing."

def hb.limit.go(+s: hb.S) -> IO(hb.S):
  do IO<hb.S>:
    +p : hb.P <- hb.push(s, "user", hb.limit.say())
    return hb.queue(hb.p.s(p), hb.p.msg(p))

# the limit reset: mugen goes on, with a message of its own, if the chat has
# had nothing since it stopped and nothing runs or waits
def hb.limit.over(+s: hb.S, +at: U32) -> IO(hb.S):
  +still = Bool.and(Bool.and(hb.is.idle(hb.turn(s)), U32.is_eq(M.me.count(hb.mem(s)), at)), List.is_empty(&2, hb.Msg, hb.wait(s)))
  Bool.pick(IO(hb.S), still, hb.limit.go(s), IO.pure(hb.S, s))

# the turn's call ended (Chat.ended): what it never took waits again; a
# failure noted; met its end well with a goal set and nothing waiting, the
# goal is checked
def hb.ended(+s: hb.S, +ok: Bool, +text: String, +left: U32) -> IO(hb.S):
  +s1 = hb.with.due(hb.with.sent(hb.with.wait(s, hb.requeue(hb.sent(s), left, hb.wait(s))), []), True{})
  +on = String.is_empty(hb.halt(s))
  do IO<hb.S>:
    +s2 : hb.S <- Bool.pick(IO(hb.S), Bool.and(Bool.not(ok), on), hb.failed(s1, text), IO.pure(hb.S, s1))
    hb.ended.goal(s2, Bool.and(ok, Bool.and(on, List.is_empty(&2, hb.Msg, hb.wait(s2)))), hb.goal(s2))

def hb.kept.goal(k: M.me.Kept, g: Maybe<&2, String>) -> M.me.Kept:
  match k:
    case M.me.Kept{p, c, o, w}:
      M.me.Kept{p, c, g, w}

def hb.goal.is(m: Maybe<&2, String>, +goal: String) -> Bool:
  match m:
    case Some{g}:
      String.eq(g, goal)
    case None{}:
      False{}

def hb.word(+x: U32) -> Bool:
  Bool.or(Bool.or(Bool.and(U32.is_ge(x, 48), U32.is_le(x, 57)), Bool.and(U32.is_ge(x, 65), U32.is_le(x, 90))), Bool.or(Bool.and(U32.is_ge(x, 97), U32.is_le(x, 122)), U32.is_eq(x, 95)))

def hb.lower(+x: U32) -> U32:
  Bool.pick(U32, Bool.and(U32.is_ge(x, 65), U32.is_le(x, 90)), (x + 32 : U32), x)

# "yes" then no word character: k the letters left of it, w the text of them
def hb.yes.at(w: String, s: String) -> Bool:
  match w s:
    case SNil{} SNil{}:
      True{}
    case SNil{} SCon{Chr{+c}, t}:
      Bool.not(hb.word(c))
    case SCon{Chr{+y}, wt} SCon{Chr{+c}, t}:
      Bool.and(U32.is_eq(hb.lower(c), y), hb.yes.at(wt, t))
    case _ _:
      False{}

# /^\W*w\b/i, w a lower-case word
def hb.lead(+w: String, s: String) -> Bool:
  match s:
    case SCon{Chr{+c}, +t}:
      Bool.pick(Bool, hb.word(c), hb.yes.at(w, SCon{Chr{c}, t}), hb.lead(w, t))
    case SNil{}:
      False{}

# /^\W*yes\b/i
def hb.yes(s: String) -> Bool:
  hb.lead("yes", s)

# The next step and stalls -----------------------------------------------------------
#
# A check that answers no names the next step mugen can take without the
# user's OK ("no: STEP"), and the nudge carries it. A goal stalls (the user,
# 12-29: nudged all night, a read a turn) when two of the turns after its
# nudges since the user's last message made no progress: no file written or
# edited, no commit, no new test result, at most 2 tool calls. Then no nudge:
# a note, and the goal waits, as on wait, for the user's next message. The
# chat is read back from its end to the user's last message (mugen's own
# messages, a reminder's or a limit's, are not the user's), so a restart
# keeps the count.

# the step a check's "no: STEP" names ("" none): its first line, at most 400
# characters, ending in a period
def hb.goal.unlead(s: String) -> String:
  match s:
    case SCon{Chr{+c}, +t}:
      Bool.pick(String, hb.word(c), SCon{Chr{c}, t}, hb.goal.unlead(t))
    case SNil{}:
      SNil{}

def hb.goal.skip(s: String) -> String:
  match s:
    case SCon{Chr{+c}, +t}:
      Bool.pick(String, Bool.or(Bool.or(U32.is_eq(c, 32), U32.is_eq(c, 9)), Bool.or(U32.is_eq(c, 58), Bool.or(U32.is_eq(c, 45), U32.is_eq(c, 44)))), hb.goal.skip(t), SCon{Chr{c}, t})
    case SNil{}:
      SNil{}

def hb.goal.first(ls: List<&2, String>) -> String:
  match ls:
    case []:
      ""
    case l <> r:
      l

def hb.goal.step(+text: String) -> String:
  +r = hb.chop(T.tx.trim(hb.goal.first(String.lines(String.take(hb.goal.skip(String.drop(hb.goal.unlead(text), 2n)), 400n)))))
  Bool.pick(String, Bool.or(Bool.not(hb.lead("no", text)), String.is_empty(r)), "", r ++ ".")

# the note of a stalled goal
def hb.stall.say() -> String:
  "Goal stalled: 2 turns without progress. It is checked again after your next message; /halt drops it."

# a message read back: its kind as a number (1 a nudge, 2 a tool call, 3 a
# tool's output, 4 an agent's report, 5 a note, 0 else) and what of it
# counts (a call's first 4000 characters, an output's lines that say a
# test's verdict, a note's head)
type hb.Mk is Data:
  hb.Mk{c: Nat, t: String}

def hb.mk.c(m: hb.Mk) -> Nat:
  match m:
    case hb.Mk{c, t}:
      c

def hb.mk.t(m: hb.Mk) -> String:
  match m:
    case hb.Mk{c, t}:
      t

def hb.stall.nudge(+k: String, +t: String) -> Bool:
  Bool.and(String.eq(k, "user"), String.starts_with(t, Pr.pr.goal.no.head()))

# the user's own message: a user's that is no nudge, no reminder, no limit's
def hb.stall.user(+k: String, +t: String) -> Bool:
  Bool.and(String.eq(k, "user"), Bool.not(Bool.or(String.starts_with(t, Pr.pr.goal.no.head()), String.starts_with(t, "(mugen, not the user)"))))

def hb.stall.code(+k: String, +t: String) -> Nat:
  Bool.pick(Nat, hb.stall.nudge(k, t), 1n, Bool.pick(Nat, String.eq(k, "tool"), 2n, Bool.pick(Nat, String.eq(k, "echo"), 3n, Bool.pick(Nat, String.eq(k, "work"), 4n, Bool.pick(Nat, String.eq(k, "note"), 5n, 0n)))))

def hb.stall.mark(+l: String) -> Bool:
  Bool.or(Bool.or(String.contains(l, "PASS"), String.contains(l, "FAIL")), Bool.or(Bool.or(String.contains(l, "passed"), String.contains(l, "failed")), String.contains(l, "PROOFS CHECK")))

def hb.stall.marks(ls: List<&2, String>, +acc: List<&2, String>) -> List<&2, String>:
  match ls:
    case []:
      List.reverse(&2, String, acc)
    case +l <> r:
      hb.stall.marks(r, Bool.pick(List<&2, String>, hb.stall.mark(l), l <> acc, acc))

def hb.stall.small(c: Nat, +t: String) -> String:
  match c:
    case 2n:
      String.take(t, 4000n)
    case 3n:
      String.take(T.tx.join(hb.stall.marks(String.lines(String.take(t, 20000n)), []), "\n"), 2000n)
    case 5n:
      String.take(t, 40n)
    case _:
      ""

def hb.stall.text(m: Maybe<&2, St.st.Root>) -> String:
  match m:
    case Some{r}:
      St.st.root.text(r)
    case None{}:
      ""

# the chat from message i back to the user's last message (not it), oldest
# first, at most n messages
def hb.stall.read(n: Nat, stop: Bool, +dir: String, +i: U32, +acc: List<&2, hb.Mk>) -> IO(List<&2, hb.Mk>):
  match n stop:
    case 1n+f False{}:
      do IO<List<&2, hb.Mk>>:
        +j : U32 = (i - U32.min(i, 1) : U32)
        +m : Maybe<&2, St.st.Root> <- St.st.message(dir, j)
        +k : String = M.me.kind.of(m)
        +t : String = hb.stall.text(m)
        +real : Bool = hb.stall.user(k, t)
        +c : Nat = hb.stall.code(k, t)
        hb.stall.read(f, Bool.or(real, U32.is_eq(j, 0)), dir, j, Bool.pick(List<&2, hb.Mk>, real, acc, hb.Mk{c, hb.stall.small(c, t)} <> acc))
    case _ _:
      IO.pure(List<&2, hb.Mk>, acc)

# a tool call that makes progress: a file written or edited, a commit
def hb.stall.made(c: Nat, +t: String) -> Bool:
  match c:
    case 2n:
      Bool.or(Bool.or(String.starts_with(t, "write "), String.starts_with(t, "edit ")), String.contains(t, "git commit"))
    case _:
      False{}

def hb.stall.in(xs: List<&2, String>, +k: String) -> Bool:
  match xs:
    case []:
      False{}
    case x <> r:
      Bool.or(String.eq(x, k), hb.stall.in(r, k))

# a turn after a nudge that made no progress: 1
def hb.stall.one(open: Bool, prog: Bool, +tools: U32) -> U32:
  Bool.pick(U32, Bool.and(open, Bool.and(Bool.not(prog), U32.is_le(tools, 2))), 1, 0)

def hb.stall.end(noted: Bool, +n: U32) -> Nat:
  Bool.pick(Nat, noted, 6n, Bool.pick(Nat, U32.is_ge(n, 2), 5n, 4n))

# what the turns after the nudges came to: 6 a stall noted already (nothing
# more), 5 two turns without progress (the stall's note), 4 a nudge. open: a
# nudge's turn is read; tools, prog: its calls and whether it made progress;
# seen: the test verdicts seen; n: the turns without progress; noted: a
# stall's note met
def hb.stall.go(xs: List<&2, hb.Mk>, +open: Bool, +tools: U32, +prog: Bool, +seen: List<&2, String>, +n: U32, noted: Bool) -> Nat:
  match xs:
    case []:
      hb.stall.end(noted, (n + hb.stall.one(open, prog, tools) : U32))
    case +m <> rest:
      +c = hb.mk.c(m)
      +t = hb.mk.t(m)
      +nudge = Nat.is_eq(c, 1n)
      +fresh = Bool.and(Nat.is_eq(c, 3n), Bool.and(Bool.not(String.is_empty(t)), Bool.not(hb.stall.in(seen, t))))
      +made = Bool.or(hb.stall.made(c, t), Bool.or(fresh, Nat.is_eq(c, 4n)))
      hb.stall.go(rest, Bool.or(open, nudge), Bool.pick(U32, nudge, 0, (tools + Bool.pick(U32, Nat.is_eq(c, 2n), 1, 0) : U32)), Bool.and(Bool.not(nudge), Bool.or(prog, made)), Bool.pick(List<&2, String>, fresh, t <> seen, seen), (n + Bool.pick(U32, nudge, hb.stall.one(open, prog, tools), 0) : U32), Bool.or(noted, Bool.and(Nat.is_eq(c, 5n), String.starts_with(t, "Goal stalled:"))))

# a check's no: the nudge with its step, or the stall's note, or nothing
def hb.nudge(k: Nat, +s: hb.S, +text: String) -> IO(hb.S):
  match k:
    case 5n:
      hb.note(s, hb.stall.say())
    case 6n:
      IO.pure(hb.S, s)
    case _:
      do IO<hb.S>:
        +p : hb.P <- hb.push(s, "user", Pr.pr.goal.no(hb.goal.step(text)))
        return hb.queue(hb.p.s(p), hb.p.msg(p))

def hb.checked.go(k: Nat, +s: hb.S, +text: String) -> IO(hb.S):
  match k:
    case 0n:
      IO.pure(hb.S, s)
    case 1n:
      hb.note(s, "No goal check: " ++ hb.chop(text) ++ ". The goal stays; /halt drops it.")
    case 2n:
      do IO<hb.S>:
        +m : M.me.Mem = M.me.with.kept(hb.mem(s), hb.kept.goal(M.me.kept(hb.mem(s)), None{}))
        Unit <- M.me.save(m)
        hb.note(hb.with.mem(s, m), "Goal met.")
    case 3n:
      hb.note(s, hb.goal.wait.say())
    case _:
      do IO<hb.S>:
        +at : U32 = M.me.count(hb.mem(s))
        ms : List<&2, hb.Mk> <- hb.stall.read(4000n, U32.is_eq(at, 0), hb.dir(s), at, [])
        hb.nudge(hb.stall.go(ms, False{}, 0, False{}, [], 0, False{}), s, text)

# a goal check's answer (Chat.checked): no check (a failure); met (yes): the
# goal ends; wait (the next step is the user's): a note, no nudge, the goal
# stays and is checked after the next turn; else the user's nudge goes on as
# their message, with the step the check named, unless the goal stalled
def hb.checked(+s: hb.S, +goal: String, +ok: Bool, +text: String) -> IO(hb.S):
  +on = Bool.and(String.is_empty(hb.halt(s)), Bool.and(List.is_empty(&2, hb.Msg, hb.wait(s)), hb.goal.is(hb.goal(s), goal)))
  do IO<hb.S>:
    +s2 : hb.S <- hb.checked.go(Bool.pick(Nat, Bool.not(on), 0n, Bool.pick(Nat, Bool.not(ok), 1n, Bool.pick(Nat, hb.yes(text), 2n, Bool.pick(Nat, hb.lead("wait", text), 3n, 4n)))), s, text)
    hb.go.on(s2)

def hb.kept.work(k: M.me.Kept, w2: List<&2, String>) -> M.me.Kept:
  match k:
    case M.me.Kept{p, c, g, w}:
      M.me.Kept{p, c, g, w2}

def hb.kept.pick(k: M.me.Kept, p2: J.Json) -> M.me.Kept:
  match k:
    case M.me.Kept{+p, c, g, w}:
      M.me.Kept{hb.thoughts.put(p2, hb.thoughts.of(p)), c, g, w}

def hb.kept.thoughts(k: M.me.Kept, on: Bool) -> M.me.Kept:
  match k:
    case M.me.Kept{p, c, g, w}:
      M.me.Kept{hb.thoughts.put(p, on), c, g, w}

def hb.kept.compactor(k: M.me.Kept, c2: J.Json) -> M.me.Kept:
  match k:
    case M.me.Kept{p, c, g, w}:
      M.me.Kept{p, c2, g, w}

# Agents -----------------------------------------------------------------------------

def hb.efforts() -> List<&2, String>:
  Em.em.efforts()

def hb.has(xs: List<&2, String>, +x: String) -> Bool:
  match xs:
    case []:
      False{}
    case +y <> t:
      Bool.or(String.eq(x, y), hb.has(t, x))

# a name is letters and hyphens, never a path
def hb.name.ok(s: String, +any: Bool) -> Bool:
  match s:
    case SNil{}:
      any
    case SCon{Chr{+c}, t}:
      Bool.and(Bool.or(Bool.or(Bool.and(U32.is_ge(c, 65), U32.is_le(c, 90)), Bool.and(U32.is_ge(c, 97), U32.is_le(c, 122))), U32.is_eq(c, 45)), hb.name.ok(t, True{}))

def hb.cap(+w: String) -> String:
  match w:
    case SCon{Chr{+c}, t}:
      SCon{Chr{Bool.pick(U32, Bool.and(U32.is_ge(c, 97), U32.is_le(c, 122)), (c - 32 : U32), c)}, t}
    case _:
      w

def hb.pick.word(+xs: List<&2, String>, +r: U32) -> String:
  hb.cap(Maybe.default(&2, String, List.get(&2, String, xs, U32.to_nat(U32.mod(r, U32.from_nat(List.length(&2, String, xs))))), "Agent"))

def hb.rand(r: Result<&1, &1, U32 & String, U32>) -> U32:
  match r:
    case Done{x}:
      x
    case Fail{e}:
      7

# a fresh name (Names.ts): an adjective and a noun, one no log has (taken:
# the last drawn was; this loop's verdict as a parameter)
def hb.name.new(n: Nat, taken: Bool, +s: hb.S, +name: String) -> IO(String):
  match n taken:
    case 1n+f True{}:
      do IO<String>:
        a : Result<&1, &1, U32 & String, U32> <- IO.random_u32()
        b : Result<&1, &1, U32 & String, U32> <- IO.random_u32()
        +name2 : String = hb.pick.word(Pr.pr.adjs(), hb.rand(a)) ++ hb.pick.word(Pr.pr.nouns(), hb.rand(b))
        log : Maybe<&2, List<&2, St.st.Root>> <- St.st.agent(hb.dir(s), name2)
        hb.name.new(f, Bool.or(Maybe.is_some(&2, List<&2, St.st.Root>, log), Maybe.is_some(&2, hb.Ag, hb.ag.find(hb.agents(s), name2))), s, name2)
    case _ _:
      IO.pure(String, name)

def hb.ag.view(a: hb.Ag) -> List<&2, V.vw.B>:
  match a:
    case hb.Ag{n, e, sa, st, r, v, k, cl}:
      v

def hb.ag.effort(a: hb.Ag) -> String:
  match a:
    case hb.Ag{n, e, sa, st, r, v, k, cl}:
      e

def hb.ag.stop(a: hb.Ag) -> Bool:
  match a:
    case hb.Ag{n, e, sa, st, r, v, k, cl}:
      st

def hb.ag.replies(a: hb.Ag) -> List<&2, String>:
  match a:
    case hb.Ag{n, e, sa, st, r, v, k, cl}:
      r

def hb.ag.with.says(a: hb.Ag, sa2: Maybe<&2, Chan(E.ev.Say)>) -> hb.Ag:
  match a:
    case hb.Ag{n, e, sa, st, r, v, k, cl}:
      hb.Ag{n, e, sa2, st, r, v, k, cl}

def hb.pick.effort(p: A.ap.Pick, +e: String) -> A.ap.Pick:
  match p:
    case A.ap.Pick{m, +e0, sp}:
      A.ap.Pick{m, Bool.pick(String, String.is_empty(e), e0, e), sp}

# fresh: no view kept either
def hb.ag.with.clean(a: hb.Ag, cl2: Bool) -> hb.Ag:
  match a cl2:
    case hb.Ag{n, e, sa, st, r, v, k, cl} True{}:
      hb.Ag{n, e, sa, st, r, [], k, True{}}
    case hb.Ag{n, e, sa, st, r, v, k, cl} False{}:
      hb.Ag{n, e, sa, st, r, v, k, cl}

# whether `who` is a fresh agent of the chat's (its zoom and date: its own
# chat only)
def hb.who.clean(m: Maybe<&2, hb.Ag>) -> Bool:
  match m:
    case Some{a}:
      hb.ag.clean(a)
    case None{}:
      False{}

# an agent's system prompt: a fresh one's, else a subagent's with the user's
# instructions
def hb.agent.system(clean: Bool, +s: hb.S) -> String:
  match clean:
    case True{}:
      hb.fresh.head()
    case False{}:
      hb.system(s, hb.sub())

# an agent's call's blocks: the view it was given (a fresh one, none), the
# devices, its whole log
def hb.agent.blocks(clean: Bool, +a: hb.Ag, +dev: String, +log: String) -> List<&2, V.vw.B>:
  match clean:
    case True{}:
      [V.vw.B{dev, False{}}, V.vw.B{log, True{}}]
    case False{}:
      List.append(&2, V.vw.B, hb.ag.view(a), [V.vw.B{dev, False{}}, V.vw.B{log, True{}}])

# the view an agent's call gets: the chat's as it is now; a fresh one's, none
def hb.agent.view(clean: Bool, +s: hb.S) -> List<&2, V.vw.B>:
  match clean:
    case True{}:
      []
    case False{}:
      hb.view(s, M.me.count(hb.mem(s)))

# whether a log is a fresh agent's (its first note says so): a call goes
# fresh by it too, whatever the agent kept says (one made by a stop, say)
def hb.log.clean(+log: String) -> Bool:
  String.starts_with(log, "0|note: fresh subagent")

# An agent's model: its first note's, "subagent on MODEL" (spawn's `model`,
# /fresh MODEL TASK), else "" (the chat's own). The note is kept in its log,
# so an agent of an earlier run goes on on its model too.

# the note without "fresh ": "subagent", "subagent on M", "subagent at
# effort E" or "subagent on M at effort E"
def hb.note.sub(+text: String) -> String:
  Bool.pick(String, String.starts_with(text, "fresh "), String.drop(text, 6n), text)

def hb.word.go(s: String, +acc: String) -> String:
  match s:
    case SNil{}:
      String.reverse(acc)
    case SCon{Chr{32}, t}:
      String.reverse(acc)
    case SCon{c, t}:
      hb.word.go(t, SCon{c, acc})

def hb.note.model(+t: String) -> String:
  Bool.pick(String, String.starts_with(t, "subagent on "), hb.word.go(String.drop(t, 12n), ""), "")

# its effort ("" the chat's): what follows " at effort ", past the model
def hb.note.effort(+t: String) -> String:
  +m = hb.note.model(t)
  +rest = String.drop(t, Bool.pick(Nat, String.is_empty(m), 8n, Nat.add(12n, String.length(m))))
  Bool.pick(String, String.starts_with(rest, " at effort "), String.drop(rest, 11n), "")

# whether a first note is an agent's: "subagent", then nothing, a model or
# an effort
def hb.note.is.sub(+t: String) -> Bool:
  Bool.or(String.eq(t, "subagent"), Bool.or(String.starts_with(t, "subagent at effort "), String.starts_with(t, "subagent on ")))

def hb.line.go(s: String, +acc: String) -> String:
  match s:
    case SNil{}:
      String.reverse(acc)
    case SCon{Chr{10}, t}:
      String.reverse(acc)
    case SCon{c, t}:
      hb.line.go(t, SCon{c, acc})

# the first note of a log shown ("0|note: TEXT\n...")
def hb.log.note(+log: String) -> String:
  hb.line.go(String.drop(log, 8n), "")

def hb.log.model(+log: String) -> String:
  Bool.pick(String, String.starts_with(log, "0|note: "), hb.note.model(hb.note.sub(hb.log.note(log))), "")

# a call's pick on an agent's model ("" the chat's), its effort one that
# model has
def hb.pick.on(p: A.ap.Pick, +m: String) -> A.ap.Pick:
  match p:
    case A.ap.Pick{m0, +e, sp}:
      A.ap.Pick{Bool.pick(String, String.is_empty(m), m0, m), Bool.pick(String, String.is_empty(m), e, Em.em.effort.fit(m, e)), sp}

# an agent's call: the view it was given, the devices, its whole log (Tools.ask)
def hb.agent.call(+s: hb.S, +a: hb.Ag) -> IO(hb.S):
  +name = hb.ag.name(a)
  do IO<hb.S>:
    +log : String <- M.me.agent.show(hb.dir(s), name)
    +clean : Bool = Bool.or(hb.ag.clean(a), hb.log.clean(log))
    +says : Chan(E.ev.Say) <- Chan.new(E.ev.Say, 256)
    +ask : A.ap.Ask = A.ap.Ask{hb.pick.on(hb.pick.effort(hb.pick(s), hb.ag.effort(a)), hb.log.model(log)), hb.agent.system(clean, s),
      hb.agent.blocks(clean, a, hb.devices(s), log), Bool.pick(List<&2, J.Json>, clean, L.tl.fresh(name), L.tl.sub(name)), hb.searches(), False{}, hb.thoughts(s)}
    Unit <- hb.fresh(hb.ctl(s, name))
    Unit <- S.mu.must(Unit, "mkdir work", S.mu.mkdirs(hb.cfg.work(hb.cfg(s)) ++ "/" ++ name))
    Unit <- IO.spawn(Unit, G.ag.run(hb.env(s, name), ask, says))
    return hb.with.agents(s, hb.ag.set(hb.agents(s), hb.ag.with.says(hb.ag.with.clean(a, clean), Some{says})))

# an agent's first note: what it is ("fresh " before a fresh one's), its
# model ("" the chat's) and effort
def hb.agent.note(+clean: Bool, +effort: String, +model: String) -> String:
  Bool.pick(String, clean, "fresh ", "") ++ "subagent" ++ Bool.pick(String, String.is_empty(model), "", " on " ++ model) ++ Bool.pick(String, String.is_empty(effort), "", " at effort " ++ effort)

# an agent started on a task, with the view as it is now (Tools.start); a
# fresh one with none
def hb.agent.start(+s: hb.S, +task: String, +effort: String, +model: String, +clean: Bool) -> IO(hb.P):
  do IO<hb.P>:
    +name : String <- hb.name.new(16n, True{}, s, "")
    +a : hb.Ag = hb.Ag{name, effort, None{}, False{}, [], hb.agent.view(clean, s), 0, clean}
    +s0 : hb.S = hb.with.agents(s, hb.ag.set(hb.agents(s), a))
    +s1 : hb.S <- hb.alog(s0, a, "note", hb.agent.note(clean, effort, model))
    +s2 : hb.S <- hb.alog.by(s1, hb.ag.find(hb.agents(s1), name), "user", task)
    +s3 : hb.S <- hb.agent.call(s2, Maybe.default(&2, hb.Ag, hb.ag.find(hb.agents(s2), name), a))
    return hb.P{s3, hb.Msg{0, 0, ""}}

def hb.last.name(as: List<&2, hb.Ag>, +d: String) -> String:
  match as:
    case []:
      d
    case +a <> t:
      hb.last.name(t, hb.ag.name(a))

def hb.spawn.go(ts: List<&2, J.Json>, +s: hb.S, +effort: String, +model: String, +clean: Bool, names: List<&2, String>) -> IO(hb.Sn):
  match ts:
    case []:
      IO.pure(hb.Sn, hb.Sn{s, List.reverse(&2, String, names)})
    case J.JStr{+task} <> rest:
      do IO<hb.Sn>:
        p : hb.P <- hb.agent.start(s, task, effort, model, clean)
        +s2 : hb.S = hb.p.s(p)
        hb.spawn.go(rest, s2, effort, model, clean, hb.last.name(hb.agents(s2), "") <> names)
    case x <> rest:
      hb.spawn.go(rest, s, effort, model, clean, names)

# the state and some names
type hb.Sn is Data:
  hb.Sn{s: hb.S, names: List<&2, String>}

def hb.sn.s(x: hb.Sn) -> hb.S:
  match x:
    case hb.Sn{s, n}:
      s

def hb.sn.names(x: hb.Sn) -> List<&2, String>:
  match x:
    case hb.Sn{s, n}:
      n

# Metamorphism Design (/meta, Meta.bend) ------------------------------------------------
#
# Each step's agent has its run in run/meta/NAME. When step 1's agent ends
# (hb.agent.next) and its run asks for step 2, the hub starts it if step 1
# is ready, and says so, or why not, at the end of step 1's report.

def hb.meta.file(+s: hb.S, +name: String) -> String:
  hb.dir(s) ++ "/run/meta/" ++ name

# a path's stat: whether it is there
def hb.meta.there(r: Result<&1, &1, U32 & String, Nat>) -> Bool:
  match r:
    case Done{x}:
      True{}
    case Fail{e}:
      False{}

# an agent's run kept (a failure to write it is not the chat's: the agent
# works on, and step 2 waits for /meta build)
def hb.meta.save(+s: hb.S, +name: String, +r: Mt.mt.Rec) -> IO(Unit):
  do IO<Unit>:
    a : Result<&1, &1, U32 & String, Unit> <- S.mu.mkdirs(hb.dir(s) ++ "/run/meta")
    b : Result<&1, &1, U32 & String, Unit> <- S.mu.save(hb.meta.file(s, name), Mt.mt.rec.write(r), 0)
    return Unit{}

# step 1 ready (ok): step 2's blind agent started on the same model, both
# runs kept; else why not, said
def hb.meta.build(ok: Bool, +s: hb.S, +a: hb.Ag, +r: Mt.mt.Rec, +why: String) -> IO(hb.Sn):
  match ok:
    case False{}:
      IO.pure(hb.Sn, hb.Sn{s, [Mt.mt.not.built(r, why)]})
    case True{}:
      do IO<hb.Sn>:
        p : hb.P <- hb.agent.start(s, Mt.mt.rec.task(r), "", Mt.mt.rec.model(r), True{})
        +s2 : hb.S = hb.p.s(p)
        +name : String = hb.last.name(hb.agents(s2), "")
        Unit <- hb.meta.save(s2, name, Mt.mt.rec.built(r))
        Unit <- hb.meta.save(s2, hb.ag.name(a), Mt.mt.rec.with.by(r, name))
        return hb.Sn{s2, [Mt.mt.built(r, name)]}

# a run that asks for step 2 (go): is step 1 ready?
def hb.meta.next(go: Bool, +s: hb.S, +a: hb.Ag, +r: Mt.mt.Rec) -> IO(hb.Sn):
  match go:
    case False{}:
      IO.pure(hb.Sn, hb.Sn{s, []})
    case True{}:
      do IO<hb.Sn>:
        l : Result<&1, &1, U32 & String, Nat> <- S.mu.size(Mt.mt.rec.laws(r) ++ "/LAWS.bend")
        m : Result<&1, &1, U32 & String, Nat> <- S.mu.size(Mt.mt.rec.laws(r) ++ "/README.md")
        +why : String = Mt.mt.why(hb.ag.stop(a), hb.ag.replies(a), hb.meta.there(l), hb.meta.there(m), Mt.mt.rec.laws(r))
        hb.meta.build(String.is_empty(why), s, a, r, why)

def hb.meta.rec(m: Maybe<&2, Mt.mt.Rec>, +s: hb.S, +a: hb.Ag) -> IO(hb.Sn):
  match m:
    case Some{+r}:
      hb.meta.next(String.eq(Mt.mt.rec.next(r), "build"), s, a, r)
    case None{}:
      IO.pure(hb.Sn, hb.Sn{s, []})

# an agent's end: if /meta started it and step 2 follows, step 2's start
# (or why not), as words for the end of its report (none: no /meta's)
def hb.meta.after(+s: hb.S, +a: hb.Ag) -> IO(hb.Sn):
  IO.bind(Result<&1, &1, U32 & String, String>, hb.Sn, S.mu.read_file(hb.meta.file(s, hb.ag.name(a))), r => hb.meta.rec(Mt.mt.rec.got(r), s, a))

# An agent known to the chat, or one of an earlier run taken back from its
# log, idle (Tools.agent)
def hb.agent.of(+name: String, log: Maybe<&2, List<&2, St.st.Root>>) -> Maybe<&2, hb.Ag>:
  match log:
    case Some{St.st.Root{i, +kind, +text, sz, d, l, m} <> +rest}:
      +clean = String.starts_with(text, "fresh subagent")
      +t = hb.note.sub(text)
      +sub = Bool.and(String.eq(kind, "note"), hb.note.is.sub(t))
      Bool.pick(Maybe<&2, hb.Ag>, sub, Some{hb.Ag{name, hb.note.effort(t), None{}, False{}, [], [], U32.from_nat(1n+List.length(&2, St.st.Root, rest)), clean}}, None{})
    case _:
      None{}

def hb.agent.load(+s: hb.S, +name: String) -> IO(Maybe<&2, hb.Ag>):
  Bool.pick(IO(Maybe<&2, hb.Ag>), Bool.not(hb.name.ok(name, False{})), IO.pure(Maybe<&2, hb.Ag>, None{}),
    Bool.pick(IO(Maybe<&2, hb.Ag>), Maybe.is_some(&2, hb.Ag, hb.ag.find(hb.agents(s), name)), IO.pure(Maybe<&2, hb.Ag>, hb.ag.find(hb.agents(s), name)),
      IO.bind(Maybe<&2, List<&2, St.st.Root>>, Maybe<&2, hb.Ag>, St.st.agent(hb.dir(s), name), log => IO.pure(Maybe<&2, hb.Ag>, hb.agent.of(name, log)))))

def hb.ag.says(a: hb.Ag) -> Maybe<&2, Chan(E.ev.Say)>:
  match a:
    case hb.Ag{n, e, sa, st, r, v, k, cl}:
      sa

def hb.ag.fresh(a: hb.Ag, v2: List<&2, V.vw.B>) -> hb.Ag:
  match a:
    case hb.Ag{n, e, sa, st, r, v, k, cl}:
      hb.Ag{n, e, sa, False{}, [], v2, k, cl}

def hb.tell.go(+s: hb.S, +a: hb.Ag, says: Maybe<&2, Chan(E.ev.Say)>, +message: String) -> IO(hb.Sn):
  match says:
    case Some{c}:
      do IO<hb.Sn>:
        r : Result<&1, &1, E.ev.Say, Unit> <- Chan.send(E.ev.Say, c, E.ev.Text{message})
        return hb.Sn{s, ["Sent. " ++ hb.ag.name(a) ++ " reads it between its tool calls, and its report answers it."]}
    case None{}:
      do IO<hb.Sn>:
        +s2 : hb.S <- hb.agent.call(s, hb.ag.fresh(a, hb.agent.view(hb.ag.clean(a), s)))
        return hb.Sn{s2, ["Sent. " ++ hb.ag.name(a) ++ "'s reply will reach you as a message."]}

# a message to an agent (Tools.tell): at work, it reads it between its tool
# calls; idle, it goes on from its chat
def hb.tell.on(+s: hb.S, m: Maybe<&2, hb.Ag>, +name: String, +message: String) -> IO(hb.Sn):
  match m:
    case None{}:
      IO.pure(hb.Sn, hb.Sn{s, ["No agent " ++ name ++ " to tell."]})
    case Some{+a}:
      do IO<hb.Sn>:
        +s1 : hb.S <- hb.alog(hb.with.agents(s, hb.ag.set(hb.agents(s), a)), a, "user", message)
        hb.tell.go(s1, Maybe.default(&2, hb.Ag, hb.ag.find(hb.agents(s1), name), a), hb.ag.says(a), message)

def hb.report.text(+name: String, +text: String) -> String:
  "[" ++ name ++ "]\n" ++ text ++ "\n\nFull chat: zoom(\"" ++ name ++ "\")"

def hb.ag.end(a: hb.Ag, +reply: String) -> hb.Ag:
  match a:
    case hb.Ag{n, e, sa, st, r, v, k, cl}:
      hb.Ag{n, e, None{}, st, List.append(&2, String, r, [reply]), v, k, cl}

def hb.ag.done(a: hb.Ag) -> hb.Ag:
  match a:
    case hb.Ag{n, e, sa, st, r, v, k, cl}:
      hb.Ag{n, e, sa, st, [], v, k, cl}

def hb.reported(stop: Bool, +p: hb.P) -> IO(hb.S):
  match stop:
    case True{}:
      IO.pure(hb.S, hb.p.s(p))
    case False{}:
      hb.take(hb.p.s(p), hb.p.msg(p))

def hb.agent.next(more: Bool, +s1: hb.S, +a: hb.Ag) -> IO(hb.S):
  match more:
    case True{}:
      hb.agent.call(s1, a)
    case False{}:
      do IO<hb.S>:
        +x : hb.Sn <- hb.meta.after(hb.with.agents(s1, hb.ag.set(hb.agents(s1), hb.ag.done(a))), a)
        p : hb.P <- hb.push(hb.sn.s(x), "work", hb.report.text(hb.ag.name(a), T.tx.join(hb.ag.replies(a), "\n\n")) ++ T.tx.concat(hb.sn.names(x)))
        hb.reported(hb.ag.stop(a), p)

# an agent's call ended: told what it never took, it goes on; else its report
# is a message of its own, a turn's, unless stopped (Tools.run, Chat.report)
def hb.agent.ended(+s: hb.S, m: Maybe<&2, hb.Ag>, +ok: Bool, +text: String, +left: U32) -> IO(hb.S):
  match m:
    case None{}:
      IO.pure(hb.S, s)
    case Some{a0}:
      +a = hb.ag.end(a0, Bool.pick(String, ok, text, "failed: " ++ text))
      +s1 = hb.with.agents(s, hb.ag.set(hb.agents(s), a))
      hb.agent.next(Bool.and(ok, U32.is_gt(left, 0)), s1, a)

# Requests -----------------------------------------------------------------------------

def hb.answer(+reply: Chan(E.ev.Out), o: E.ev.Out) -> IO(Unit):
  IO.bind(Result<&1, &1, E.ev.Out, Unit>, Unit, Chan.send(E.ev.Out, reply, o), r => IO.pure(Unit, Unit{}))

def hb.num(+j: J.Json, +k: String, +d: U32) -> U32:
  L.tl.n(j, k, d)

def hb.zoom.id(+j: J.Json) -> String:
  L.tl.s(j, "id")

def hb.is.letter(+s: String) -> Bool:
  match s:
    case SCon{Chr{+c}, t}:
      Bool.or(Bool.and(U32.is_ge(c, 65), U32.is_le(c, 90)), Bool.and(U32.is_ge(c, 97), U32.is_le(c, 122)))
    case _:
      False{}

# a message whole (n 1) with the images it names (Pic.bend)
def hb.zoom.pics(+s: hb.S, whole: Bool, +t: String) -> IO(E.ev.Out):
  IO.bind(List<&2, String>, E.ev.Out, Bool.pick(IO(List<&2, String>), whole, Pc.pc.named(hb.dir(s), t), IO.pure(List<&2, String>, [])), ps => IO.pure(E.ev.Out, E.ev.Out{Pc.pc.with(t, ps), False{}}))

# zoom (Tools.call): an agent's chat by its name, a page from `at`; else the
# view's line id+n
def hb.zoom(+s: hb.S, +input: J.Json) -> IO(E.ev.Out):
  +id = hb.zoom.id(input)
  +at = hb.num(input, "at", 0)
  Bool.pick(IO(E.ev.Out), hb.is.letter(id),
    IO.bind(String, E.ev.Out, M.me.agent.show(hb.dir(s), Bool.pick(String, hb.name.ok(id, False{}), id, "-")), t => IO.pure(E.ev.Out, E.ev.Out{T.tx.page.at(Bool.pick(String, hb.name.ok(id, False{}), t, "No agent " ++ id ++ "."), at), False{}})),
    IO.bind(String, E.ev.Out, M.me.zoom(hb.mem(s), U32.from_nat(Maybe.default(&2, Nat, Nat.read(id), 4294967295n)), hb.num(input, "n", 1), at), t => hb.zoom.pics(s, U32.is_eq(hb.num(input, "n", 1), 1), t)))

def hb.date(+s: hb.S, +input: J.Json) -> IO(E.ev.Out):
  IO.bind(String, E.ev.Out, M.me.date(hb.mem(s), hb.num(input, "id", 4294967295)), t => IO.pure(E.ev.Out, E.ev.Out{t, False{}}))

def hb.sn.out(x: hb.Sn, +reply: Chan(E.ev.Out), +fail: Bool) -> IO(hb.S):
  match x:
    case hb.Sn{s, ns}:
      IO.bind(Unit, hb.S, hb.answer(reply, E.ev.Out{T.tx.join(ns, ""), fail}), u => IO.pure(hb.S, s))

def hb.spawned(x: hb.Sn) -> hb.Sn:
  match x:
    case hb.Sn{s, +ns}:
      hb.Sn{s, ["Started " ++ T.tx.join(ns, ", ") ++ ". Each one's report will reach you as a message when it finishes."]}

def hb.tell.req(+s: hb.S, +input: J.Json, +reply: Chan(E.ev.Out)) -> IO(hb.S):
  +agent = L.tl.s(input, "name")
  do IO<hb.S>:
    m : Maybe<&2, hb.Ag> <- hb.agent.load(s, agent)
    x : hb.Sn <- hb.tell.on(s, m, agent, L.tl.s(input, "message"))
    hb.sn.out(x, reply, False{})

# spawn's `fresh`: its agents start with no view (and need no summaries)
def hb.fresh.asked(+input: J.Json) -> Bool:
  Maybe.default(&2, Bool, J.js.bool(input, "fresh"), False{})

# a spawn or tell, its summaries built (Tools.view)
def hb.serve(+s: hb.S, +w: hb.W) -> IO(hb.S):
  match w:
    case hb.W{who, +name, +input, +reply}:
      +effort = Maybe.default(&2, String, J.js.str(input, "effort"), "")
      +model = Maybe.default(&2, String, J.js.str(input, "model"), "")
      +tasks = J.js.arr(input, "tasks")
      +clean = hb.fresh.asked(input)
      Bool.pick(IO(hb.S), String.eq(name, "spawn"),
        Bool.pick(IO(hb.S), Bool.and(Bool.not(String.is_empty(effort)), Bool.not(hb.has(hb.efforts(), effort))),
          IO.bind(Unit, hb.S, hb.answer(reply, E.ev.Out{"No effort " ++ effort ++ "; one of " ++ T.tx.join(hb.efforts(), ", ") ++ ".", True{}}), u => IO.pure(hb.S, s)),
          Bool.pick(IO(hb.S), Bool.and(Bool.not(String.is_empty(model)), Bool.not(hb.has(Em.em.ids(), model))),
            IO.bind(Unit, hb.S, hb.answer(reply, E.ev.Out{"No model " ++ model ++ "; one of " ++ T.tx.join(Em.em.ids(), ", ") ++ ".", True{}}), u => IO.pure(hb.S, s)),
            Bool.pick(IO(hb.S), List.is_empty(&2, J.Json, tasks), IO.bind(Unit, hb.S, hb.answer(reply, E.ev.Out{"No tasks.", False{}}), u => IO.pure(hb.S, s)),
              IO.bind(hb.Sn, hb.S, hb.spawn.go(tasks, s, effort, model, clean, []), x => hb.sn.out(hb.spawned(x), reply, False{}))))),
        hb.tell.req(s, input, reply))

def hb.serve.all(ws: List<&2, hb.W>, +s: hb.S) -> IO(hb.S):
  match ws:
    case []:
      IO.pure(hb.S, s)
    case w <> t:
      IO.bind(hb.S, hb.S, hb.serve(s, w), s2 => hb.serve.all(t, s2))

# Reminders ------------------------------------------------------------------------------
#
# Remind.bend's, in the data dir's reminders.json. Each one set gets a wait
# of its own, and the start and each coming one a wait for the soonest
# left; a wait sends ev.Remind at its time, and every reminder due then
# comes (hb.rd.fire), as a message of mugen's own. A cancelled one's wait
# finds none due, and only waits again for the soonest.

def hb.rd.path(+dir: String) -> String:
  dir ++ "/reminders.json"

def hb.rd.got(r: Result<&1, &1, U32 & String, String>) -> Rd.rd.F:
  match r:
    case Done{t}:
      Rd.rd.read(t)
    case Fail{e}:
      Rd.rd.empty()

def hb.rd.load(+dir: String) -> IO(Rd.rd.F):
  IO.bind(Result<&1, &1, U32 & String, String>, Rd.rd.F, S.mu.read_file(hb.rd.path(dir)), r => IO.pure(Rd.rd.F, hb.rd.got(r)))

def hb.rd.save(+dir: String, f: Rd.rd.F) -> IO(Unit):
  IO.bind(Result<&1, &1, U32 & String, Unit>, Unit, S.mu.save(hb.rd.path(dir), Rd.rd.write(f), 1), r => IO.pure(Unit, Unit{}))

# a wait till at (the wall clock's ms), looked at every 10 minutes at most
# (one sleep of hours would come late after a suspend), then ev.Remind
def hb.rd.wait(n: Nat, go: Bool, +inbox: Chan(E.ev.Ev), +at: Nat) -> IO(Unit):
  match n go:
    case 1n+f True{}:
      do IO<Unit>:
        +now : Nat <- S.mu.wall()
        +secs : Nat = Nat.min(Nat.div(Nat.add(Nat.sub(at, now), 999n), 1000n), 600n)
        o : S.mu.Out <- S.mu.run("sleep", [Nat.show(secs)], "", 64, U32.from_nat(Nat.add(Nat.mul(secs, 1000n), 60000n)))
        hb.rd.wait(f, Nat.is_gt(at, Nat.add(now, Nat.mul(secs, 1000n))), inbox, at)
    case _ _:
      E.ev.send(inbox, E.ev.Remind{})

def hb.rd.arm(m: Maybe<&2, Rd.rd.R>, +inbox: Chan(E.ev.Ev)) -> IO(Unit):
  match m:
    case Some{r}:
      IO.spawn(Unit, hb.rd.wait(100000n, True{}, inbox, Rd.rd.r.at(r)))
    case None{}:
      IO.pure(Unit, Unit{})

# a reminder set (Rd.rd.set.k's verdict k): saved, and waited for
def hb.rd.set.k(k: Nat, +s: hb.S, +f: Rd.rd.F, +at: Nat, +w: String, +text: String, +by: String, +now: Nat, +tz: U32) -> IO(E.ev.Out):
  match k:
    case 3n:
      do IO<E.ev.Out>:
        Unit <- hb.rd.save(hb.dir(s), Rd.rd.add(f, at, now, by, T.tx.trim(text)))
        Unit <- IO.spawn(Unit, hb.rd.wait(100000n, True{}, hb.inbox(s), at))
        return E.ev.Out{Rd.rd.set.said(Rd.rd.f.next(f), at, now, tz), False{}}
    case 2n:
      IO.pure(E.ev.Out, E.ev.Out{Rd.rd.no.text(), True{}})
    case 1n:
      IO.pure(E.ev.Out, E.ev.Out{Rd.rd.past(w, now, tz), True{}})
    case _:
      IO.pure(E.ev.Out, E.ev.Out{Rd.rd.bad.when(w), True{}})

# one set for the time w names, by who: "mugen" (its tool), "you" (/remind)
def hb.rd.set(+s: hb.S, +w: String, +text: String, +by: String) -> IO(E.ev.Out):
  do IO<E.ev.Out>:
    +now : Nat <- S.mu.wall()
    +tz : U32 <- S.mu.tzoff(now)
    +f : Rd.rd.F <- hb.rd.load(hb.dir(s))
    +m : Maybe<&2, Nat> = Rd.rd.when(w, now, tz)
    hb.rd.set.k(Rd.rd.set.k(m, now, text), s, f, Rd.rd.at.or(m), w, text, by, now, tz)

def hb.rd.cancel.on(has: Bool, +s: hb.S, +f: Rd.rd.F, +id: U32) -> IO(E.ev.Out):
  match has:
    case True{}:
      IO.bind(Unit, E.ev.Out, hb.rd.save(hb.dir(s), Rd.rd.with.rs(f, Rd.rd.drop(Rd.rd.f.rs(f), id))), u => IO.pure(E.ev.Out, E.ev.Out{"Reminder #" ++ U32.show(id) ++ " cancelled.", False{}}))
    case False{}:
      IO.pure(E.ev.Out, E.ev.Out{"No reminder #" ++ U32.show(id) ++ " (/remind lists them).", True{}})

def hb.rd.cancel(+s: hb.S, +id: U32) -> IO(E.ev.Out):
  IO.bind(Rd.rd.F, E.ev.Out, hb.rd.load(hb.dir(s)), +f => hb.rd.cancel.on(Rd.rd.is(Rd.rd.f.rs(f), id), s, f, id))

def hb.rd.list(+s: hb.S) -> IO(E.ev.Out):
  do IO<E.ev.Out>:
    +now : Nat <- S.mu.wall()
    tz : U32 <- S.mu.tzoff(now)
    f : Rd.rd.F <- hb.rd.load(hb.dir(s))
    return E.ev.Out{Rd.rd.list(Rd.rd.f.rs(f), now, tz), False{}}

# the tool remind: {at, text} sets one, {cancel: N} drops one, {} lists them
def hb.rd.tool.k(k: Nat, +s: hb.S, +input: J.Json) -> IO(E.ev.Out):
  match k:
    case 1n:
      hb.rd.cancel(s, hb.num(input, "cancel", 0))
    case 2n:
      hb.rd.set(s, Maybe.default(&2, String, J.js.str(input, "at"), ""), Maybe.default(&2, String, J.js.str(input, "text"), ""), "mugen")
    case _:
      hb.rd.list(s)

def hb.rd.tool(+s: hb.S, +input: J.Json) -> IO(E.ev.Out):
  +k = Bool.pick(Nat, U32.is_gt(hb.num(input, "cancel", 0), 0), 1n, Bool.pick(Nat, String.is_empty(Maybe.default(&2, String, J.js.str(input, "at"), "")), 0n, 2n))
  hb.rd.tool.k(k, s, input)

def hb.fresh.closed(+who: String) -> String:
  "You are a fresh agent: you have no view, and no other chat is yours to read. zoom(\"" ++ who ++ "\") gives your own chat."

# a fresh agent's zoom: its own chat, by its name, and nothing of the chat's
# (no view, no other agent's chat)
def hb.zoom.own(+s: hb.S, +who: String, +input: J.Json) -> IO(E.ev.Out):
  Bool.pick(IO(E.ev.Out), String.eq(hb.zoom.id(input), who), hb.zoom(s, input),
    IO.pure(E.ev.Out, E.ev.Out{hb.fresh.closed(who), True{}}))

# a tool the hub runs: zoom, date and remind at once; spawn and tell once
# every message is summarized (their agents see the view whole), a fresh
# spawn at once (its agents see none). A fresh agent's zoom and date reach
# its own chat only.
def hb.req(+s: hb.S, +who: String, +name: String, +input: J.Json, +reply: Chan(E.ev.Out)) -> IO(hb.S):
  +clean = hb.who.clean(hb.ag.find(hb.agents(s), who))
  Bool.pick(IO(hb.S), String.eq(name, "zoom"), IO.bind(E.ev.Out, hb.S, Bool.pick(IO(E.ev.Out), clean, hb.zoom.own(s, who, input), hb.zoom(s, input)), o => IO.bind(Unit, hb.S, hb.answer(reply, o), u => IO.pure(hb.S, s))),
    Bool.pick(IO(hb.S), String.eq(name, "date"), IO.bind(E.ev.Out, hb.S, Bool.pick(IO(E.ev.Out), clean, IO.pure(E.ev.Out, E.ev.Out{hb.fresh.closed(who), True{}}), hb.date(s, input)), o => IO.bind(Unit, hb.S, hb.answer(reply, o), u => IO.pure(hb.S, s))),
      Bool.pick(IO(hb.S), String.eq(name, "remind"), IO.bind(E.ev.Out, hb.S, hb.rd.tool(s, input), o => IO.bind(Unit, hb.S, hb.answer(reply, o), u => IO.pure(hb.S, s))),
        Bool.pick(IO(hb.S), Bool.and(String.eq(name, "spawn"), hb.fresh.asked(input)), hb.serve(s, hb.W{who, name, input, reply}),
          IO.pure(hb.S, hb.with.reqs(s, List.append(&2, hb.W, hb.reqs(s), [hb.W{who, name, input, reply}])))))))

# Stopping ----------------------------------------------------------------------------

def hb.pid.of(r: Result<&1, &1, U32 & String, String>) -> U32:
  match r:
    case Done{t}:
      U32.from_nat(Maybe.default(&2, Nat, Nat.read(T.tx.trim(t)), 0n))
    case Fail{e}:
      0

def hb.kill.pid(none: Bool, +pid: U32) -> IO(Unit):
  match none:
    case True{}:
      IO.pure(Unit, Unit{})
    case False{}:
      do IO<Unit>:
        a : U32 <- S.mu.kill(pid, 1, 9)
        b : U32 <- S.mu.kill(pid, 0, 15)
        return Unit{}

# a call's process killed, its stop asked (the call sees it at once); on
# Claude Code, its process group too
def hb.kill(+ctl: String) -> IO(Unit):
  do IO<Unit>:
    r : Result<&1, &1, U32 & String, Unit> <- S.mu.save(ctl ++ ".stop", "", 0)
    +pid : U32 <- IO.bind(Result<&1, &1, U32 & String, String>, U32, S.mu.read_file(ctl ++ ".pid"), r2 => IO.pure(U32, hb.pid.of(r2)))
    Unit <- hb.kill.pid(U32.is_eq(pid, 0), pid)
    +cc : U32 <- IO.bind(Result<&1, &1, U32 & String, String>, U32, S.mu.read_file(ctl ++ ".cc.pid"), r2 => IO.pure(U32, hb.pid.of(r2)))
    k : U32 <- Bool.pick(IO(U32), U32.is_eq(cc, 0), IO.pure(U32, 0), S.mu.kill(cc, 1, 15))
    return Unit{}

def hb.ag.says.of(m: Maybe<&2, hb.Ag>) -> Maybe<&2, Chan(E.ev.Say)>:
  match m:
    case Some{a}:
      hb.ag.says(a)
    case None{}:
      None{}

def hb.say.stop(m: Maybe<&2, Chan(E.ev.Say)>) -> IO(Unit):
  match m:
    case Some{c}:
      IO.bind(Result<&1, &1, E.ev.Say, Unit>, Unit, Chan.send(E.ev.Say, c, E.ev.Stop{}), r => IO.pure(Unit, Unit{}))
    case None{}:
      IO.pure(Unit, Unit{})

def hb.turn.says(t: hb.T) -> Maybe<&2, Chan(E.ev.Say)>:
  match t:
    case hb.Call{c, wire}:
      Some{c}
    case _:
      None{}

def hb.ag.stopped(a: hb.Ag) -> hb.Ag:
  match a:
    case hb.Ag{n, e, sa, st, r, v, k, cl}:
      hb.Ag{n, e, sa, True{}, r, v, k, cl}

def hb.stop.one(turn: Bool, +s: hb.S, +n: String) -> IO(hb.S):
  match turn:
    case True{}:
      IO.pure(hb.S, s)
    case False{}:
      do IO<hb.S>:
        Unit <- hb.kill(hb.ctl(s, n))
        Unit <- hb.say.stop(hb.ag.says.of(hb.ag.find(hb.agents(s), n)))
        return hb.with.agents(s, hb.ag.set(hb.agents(s), hb.ag.stopped(Maybe.default(&2, hb.Ag, hb.ag.find(hb.agents(s), n), hb.Ag{n, "", None{}, True{}, [], [], 0, False{}}))))

def hb.stop.agents(ns: List<&2, String>, +s: hb.S) -> IO(hb.S):
  match ns:
    case []:
      IO.pure(hb.S, s)
    case +n <> t:
      do IO<hb.S>:
        +s2 : hb.S <- hb.stop.one(String.eq(n, hb.turn.name()), s, n)
        hb.stop.agents(t, s2)

def hb.sel(xs: List<&2, String>, +name: String) -> List<&2, String>:
  match xs:
    case []:
      []
    case +x <> t:
      List.append(&2, String, Bool.pick(List<&2, String>, Bool.or(String.is_empty(name), String.eq(x, name)), [x], []), hb.sel(t, name))

def hb.stop.turn(turn: Bool, +s: hb.S) -> IO(Unit):
  match turn:
    case True{}:
      do IO<Unit>:
        Unit <- hb.kill(hb.ctl(s, ""))
        hb.say.stop(hb.turn.says(hb.turn(s)))
    case False{}:
      IO.pure(Unit, Unit{})

def hb.stop.go(none: Bool, +s: hb.S, +what: List<&2, String>, +why: String, +turn: Bool) -> IO(hb.S):
  match none:
    case True{}:
      IO.bind(Unit, hb.S, hb.say(s, "nothing runs"), u => IO.pure(hb.S, s))
    case False{}:
      do IO<hb.S>:
        Unit <- hb.stop.turn(turn, s)
        +s1 : hb.S <- hb.stop.agents(what, Bool.pick(hb.S, turn, hb.with.halt(s, why), s))
        Bool.pick(IO(hb.S), turn, IO.pure(hb.S, s1), hb.note(s1, why))

# work stopped by the user (Chat.act stop): all, or the one named; the turn's
# why noted as it ends, else at once
def hb.stop(+s: hb.S, +name: String) -> IO(hb.S):
  +what = hb.sel(hb.running(s), Bool.pick(String, Bool.or(String.eq(name, "turn"), String.eq(name, "mugen")), hb.turn.name(), name))
  +why = "Stopped by the user: " ++ T.tx.join(what, ", ") ++ "."
  +turn = hb.has(what, hb.turn.name())
  hb.stop.go(List.is_empty(&2, String, what), s, what, why, turn)

# Sending now --------------------------------------------------------------------
#
# /now (C-s on the screen): the messages waiting, sent at once. With a shell
# command of mugen's running, the command is cut, and the cut file says who
# cut it and why (hb.cut.now; Tools.bend puts it in the call's result): the
# call gets its output so far, then the messages, as it would after any tool.
# Else mugen's turn (or its goal check) is stopped, and a new turn starts with
# them.

# the messages a cut is for: those waiting (held too, as the screen counts
# them) and those handed to the running turn after its call started (the
# sent past its lead)
def hb.cut.n(+s: hb.S) -> Nat:
  +waiting = Nat.add(List.length(&2, hb.Msg, hb.wait(s)), List.length(&2, Pe.pe.Held, hb.held(s)))
  Nat.add(waiting, Nat.sub(List.length(&2, hb.Msg, hb.sent(s)), U32.to_nat(hb.ui.lead(hb.ui(s)))))

def hb.cut.msgs(+n: Nat) -> String:
  Bool.pick(String, Nat.is_eq(n, 1n), "1 message", Nat.show(n) ++ " messages")

def hb.cut.next(+n: Nat) -> String:
  Bool.pick(String, Nat.is_eq(n, 1n), "it comes next", "they come next")

# what a cut leaves: the command's processes are killed, not what it started
# elsewhere (a build over ssh runs on once its ssh is killed)
def hb.cut.left() -> String:
  "Anything the command started on another machine over ssh, or detached with setsid, may still be running"

# the cut file of /now, after "(cut in 2.0 s"
def hb.cut.now(+n: Nat) -> String:
  "by the user, with C-s or /now, to send you the " ++ hb.cut.msgs(n) ++ " waiting; " ++ hb.cut.next(n) ++ ". " ++ hb.cut.left()

# the cut file of a late cut (hb.late.fire)
def hb.cut.late(+n: Nat, +waited: String) -> String:
  "by mugen, because the user's " ++ hb.cut.msgs(n) ++ " had waited " ++ waited ++ "; " ++ hb.cut.next(n) ++ ". " ++ hb.cut.left()

def hb.stop.as(+s: hb.S, +name: String, +why: String) -> IO(hb.S):
  +what = hb.sel(hb.running(s), name)
  hb.stop.go(List.is_empty(&2, String, what), s, what, why, hb.has(what, hb.turn.name()))

def hb.turn.k(t: hb.T) -> Nat:
  match t:
    case hb.Idle{}:
      0n
    case hb.Settle{}:
      1n
    case hb.Call{c, wire}:
      2n
    case hb.Check{g}:
      3n

# 0 nothing waits, 1 a command to cut, 2 a turn or a check to stop, 3 the
# summaries before them are being built
def hb.now.k(+s: hb.S, +pid: U32) -> Nat:
  +queued = Bool.not(Bool.and(List.is_empty(&2, hb.Msg, hb.wait(s)), List.is_empty(&2, hb.Msg, hb.sent(s))))
  +t = hb.turn.k(hb.turn(s))
  Bool.pick(Nat, Bool.not(queued), 0n, Bool.pick(Nat, Nat.is_eq(t, 2n), Bool.pick(Nat, U32.is_gt(pid, 0), 1n, 2n), Bool.pick(Nat, Nat.is_eq(t, 3n), 2n, 3n)))

def hb.tell.user(+s: hb.S, +text: String) -> IO(hb.S):
  IO.bind(Unit, hb.S, hb.say(s, text), u => IO.pure(hb.S, s))

# Messages waiting on summaries: /now has nothing to stop, so it says what
# holds them: a usage limit (run/limits.json "rejected" till a time to come:
# the summaries use the same account) with when it resets and that /login to
# another account goes past it; else that the summaries are being built.
# Said once per wait (its first message) and blocker, not on every press.

def hb.now.json(r: Result<&1, &1, U32 & String, String>) -> J.Json:
  match r:
    case Done{t}:
      Maybe.default(&2, J.Json, J.js.read(t), J.JObj{[]})
    case Fail{e}:
      J.JObj{[]}

# which limit, as words before "usage limit" ("" one not known)
def hb.limit.type(+j: J.Json) -> String:
  +info = Maybe.default(&2, J.Json, J.js.field(j, "info"), J.JObj{[]})
  +t = Maybe.default(&2, String, J.js.str(info, "rateLimitType"), "")
  Bool.pick(String, String.eq(t, "five_hour"), "5-hour ", Bool.pick(String, String.starts_with(t, "seven_day"), "weekly ", ""))

def hb.now.why(+at: Nat, +now: Nat, +tz: U32, +kind: String) -> String:
  Bool.pick(String, Nat.is_gt(at, now),
    "the summaries before them wait on the " ++ kind ++ "usage limit, which resets at " ++ hb.limit.when(at, now, tz) ++ ": they go then, or now if you /login to another account",
    "they go as soon as the summaries before them are built")

def hb.now.wait(+s: hb.S) -> IO(hb.S):
  +gem = Nat.is_gt(hb.stack(A.ap.pick.id(hb.compactor(s))), 0n)
  do IO<hb.S>:
    +now : Nat <- S.mu.wall()
    tz : U32 <- S.mu.tzoff(now)
    r : Result<&1, &1, U32 & String, String> <- S.mu.read_file(hb.dir(s) ++ "/run/limits.json")
    +j : J.Json = hb.now.json(r)
    +at : Nat = Bool.pick(Nat, gem, 0n, hb.limit.of(j))
    +text : String = hb.now.why(at, now, tz, hb.limit.type(j))
    +key : String = U32.show(hb.wait.first(hb.wait(s), 0)) ++ " " ++ text
    Bool.pick(IO(hb.S), String.eq(key, hb.now.said(s)), IO.pure(hb.S, s), hb.tell.user(hb.with.now.said(s, key), text))

def hb.now.go(k: Nat, +s: hb.S, +pid: U32) -> IO(hb.S):
  match k:
    case 0n:
      hb.tell.user(s, "nothing waits to be sent")
    case 1n:
      do IO<hb.S>:
        r : Result<&1, &1, U32 & String, Unit> <- S.mu.save(hb.ctl(s, "") ++ ".cut", hb.cut.now(hb.cut.n(s)), 0)
        x : U32 <- S.mu.kill(pid, 1, 9)
        hb.tell.user(s, "mugen's command was cut: it reads the messages waiting with what the command printed")
    case 2n:
      hb.stop.as(hb.with.force(s, True{}), hb.turn.name(), "Stopped by the user to send the messages waiting.")
    case _:
      hb.now.wait(s)

def hb.now.on(+s: hb.S, +pid: U32) -> IO(hb.S):
  hb.now.go(hb.now.k(s, pid), s, pid)

# Commands ------------------------------------------------------------------------------

def hb.now(+s: hb.S) -> IO(hb.S):
  IO.bind(Result<&1, &1, U32 & String, String>, hb.S, S.mu.read_file(hb.ctl(s, "") ++ ".pid"), r => hb.now.on(s, hb.pid.of(r)))

# `/goal clear` and `/goal off` drop the goal, as /halt does: no goal is
# named "clear" or "off" (the user, 11-16, sent `/goal clear` to clear one,
# and it became the goal "clear")
def hb.goal.off(+r: String) -> Bool:
  Bool.or(String.eq(r, "clear"), String.eq(r, "off"))

def hb.cmd.other(+w: String) -> Nat:
  Bool.pick(Nat, String.eq(w, "/help"), 1n, Bool.pick(Nat, String.eq(w, "/quit"), 2n, Bool.pick(Nat, String.eq(w, "/stop"), 3n,
    Bool.pick(Nat, String.eq(w, "/halt"), 4n, Bool.pick(Nat, String.eq(w, "/goal"), 5n, Bool.pick(Nat, String.eq(w, "/model"), 6n,
      Bool.pick(Nat, String.eq(w, "/effort"), 7n, Bool.pick(Nat, String.eq(w, "/status"), 8n, Bool.pick(Nat, String.eq(w, "/export"), 10n,
        Bool.pick(Nat, String.eq(w, "/tree"), 11n, Bool.pick(Nat, String.eq(w, "/plan"), 12n, Bool.pick(Nat, String.eq(w, "/auto"), 13n, Bool.pick(Nat, String.eq(w, "/now"), 14n,
          Bool.pick(Nat, String.eq(w, "/back"), 15n, Bool.pick(Nat, String.eq(w, "/login"), 17n, Bool.pick(Nat, String.eq(w, "/restart"), 18n, Bool.pick(Nat, String.eq(w, "/ana"), 19n, Bool.pick(Nat, String.eq(w, "/version"), 20n,
            Bool.pick(Nat, String.eq(w, "/speed"), 21n, Bool.pick(Nat, String.eq(w, "/remind"), 22n, Bool.pick(Nat, String.eq(w, "/fresh"), 23n, Bool.pick(Nat, String.eq(w, "/cache"), 24n, Bool.pick(Nat, String.eq(w, "/meta"), 25n, Bool.pick(Nat, String.eq(w, "/yes"), 26n,
              Bool.pick(Nat, Bool.or(String.eq(w, "/compactor"), String.eq(w, "/summaries")), 27n, Bool.pick(Nat, String.starts_with(w, "/"), 9n, 0n))))))))))))))))))))))))))

def hb.cmd.code(+w: String) -> Nat:
  Bool.pick(Nat, String.eq(w, "/relay"), 28n, Bool.pick(Nat, String.eq(w, "/thoughts"), 29n, hb.cmd.other(w)))

# /thoughts [on|off]: set, saved, and said; alone, which it is. It holds
# from the next call on (a call running keeps what it started with).
def hb.thoughts.say(on: Bool) -> String:
  Bool.pick(String, on, "thoughts are on: each call asks for its thoughts summarized and they show dim on the screen, kept nowhere (/thoughts off)",
    "thoughts are off: no call asks for them, so none comes, shows or is kept (/thoughts on)")

def hb.thoughts.set(+s: hb.S, +on: Bool) -> IO(hb.S):
  +next = hb.with.mem(s, M.me.with.kept(hb.mem(s), hb.kept.thoughts(M.me.kept(hb.mem(s)), on)))
  do IO<hb.S>:
    Unit <- M.me.save(hb.mem(next))
    hb.tell.user(next, hb.thoughts.say(on) ++ "; it holds from the next call on")

def hb.thoughts.cmd(+s: hb.S, +arg: String) -> IO(hb.S):
  Bool.pick(IO(hb.S), String.is_empty(arg), hb.tell.user(s, hb.thoughts.say(hb.thoughts(s))),
    Bool.pick(IO(hb.S), Bool.or(String.eq(arg, "on"), String.eq(arg, "off")), hb.thoughts.set(s, String.eq(arg, "on")),
      hb.tell.user(s, "/thoughts takes on or off")))

# /yes [MORE]: the user's go-ahead, said as their message (the user, 12-12:
# "I want a mugen command '/yes' that tells the working model 'Yes and use
# your criteria. You can commit, push, update nix inputs, build current
# workstation and deploy'"); MORE, if any, follows it as their own words
def hb.yes.text(+rest: String) -> String:
  "Yes, and use your own judgment. You may commit, push, update Nix inputs, rebuild this workstation and deploy."
    ++ Bool.pick(String, String.is_empty(rest), "", " " ++ rest)

# whose model a pick names: Gemini's (on agy, with its own sign-in),
# OpenAI's (on codex, with its own sign-in) or Claude's (on the API or
# Claude Code); said in the pick kept (till 0.29.0
# the vendor was the chat's wire's, "agy" with `mugen --agy`, and a pick
# kept on one wire was not taken on another: now every pick runs on its
# model's own, so any pick kept is taken)
def hb.vendor(+p: A.ap.Pick) -> String:
  +id = A.ap.pick.id(p)
  Bool.pick(String, A.ap.gapi(id), "gemini-api",
    Bool.pick(String, A.ap.gemini(id), "gemini-agy",
      Bool.pick(String, A.ap.openai(id), "openai-codex", "claude-api")))

# agy's program (Code.bend cc.Cfg)
def hb.agy.prog(+s: hb.S) -> String:
  Cc.cc.cfg.agy(A.ap.cfg.cc(hb.cfg.api(hb.cfg(s))))

# a Gemini model picked: what it runs on, or that agy is not signed in
# (`agy usage --json`: 0 signed in) or not there
def hb.agy.said(o: S.mu.Out, +prog: String, +sum: String) -> String:
  match o:
    case S.mu.Out{+st, out, err}:
      Bool.pick(String, U32.is_eq(st, 0), " (Gemini on agy with its own sign-in; summaries on " ++ sum ++ ")",
        Bool.pick(String, U32.is_eq(st, 127), "; but there is no " ++ prog ++ " to run: a Gemini model runs on Google's Antigravity CLI (MUGEN_AGY names it)",
          "; but agy is not signed in: run `" ++ prog ++ "` in a terminal to sign in with your Google account (a Gemini model runs on agy's own sign-in)"))

# an OpenAI model picked: what it runs on, or that codex is not signed in
# (`codex login status`: 0 signed in) or not there
def hb.codex.said(o: S.mu.Out, +prog: String, +sum: String) -> String:
  match o:
    case S.mu.Out{+st, out, err}:
      Bool.pick(String, U32.is_eq(st, 0), " (OpenAI, summaries on " ++ sum ++ ", on codex with its own sign-in)",
        Bool.pick(String, U32.is_eq(st, 127), "; but there is no " ++ prog ++ " to run: an OpenAI model runs on OpenAI's Codex CLI (MUGEN_CODEX names it)",
          "; but codex is not signed in: run `" ++ prog ++ " login` in a terminal (an OpenAI model runs on codex's own sign-in only)"))

# (k: hb.stack; agy: agy's program; prog: codex)
def hb.key.note(k: Nat, +agy: String, +sum: String, +prog: String) -> IO(String):
  match k:
    case 1n:
      IO.bind(S.mu.Out, String, S.mu.run("sh", ["-c", "command -v \"$0\" > /dev/null 2>&1 || exit 127; env -u GEMINI_API_KEY -u GOOGLE_API_KEY -u AGY_ADC_AUTH -u GOOGLE_GEMINI_BASE_URL -u GOOGLE_APPLICATION_CREDENTIALS \"$0\" usage --json > /dev/null 2>&1", agy], "", 4096, 15000), o => IO.pure(String, hb.agy.said(o, agy, sum)))
    case 2n:
      IO.bind(S.mu.Out, String, S.mu.run("sh", ["-c", "command -v \"$0\" > /dev/null 2>&1 || exit 127; \"$0\" login status > /dev/null 2>&1", prog], "", 4096, 15000), o => IO.pure(String, hb.codex.said(o, prog, sum)))
    case _:
      IO.pure(String, "")

def hb.pick.json(+vendor: String, p: A.ap.Pick) -> J.Json:
  match p:
    case A.ap.Pick{m, e, sp}:
      J.JObj{[J.JKv{"vendor", J.JStr{vendor}}, J.JKv{"model", J.JStr{m}}, J.JKv{"effort", J.JStr{e}}, J.JKv{"speed", J.JStr{sp}}]}

def hb.pick.label(p: A.ap.Pick) -> String:
  match p:
    case A.ap.Pick{+m, +e, +sp}:
      Bool.pick(String, Bool.or(A.ap.gemini(A.ap.id(m)), A.ap.gapi(A.ap.id(m))), m ++ ":" ++ e, m ++ ":" ++ e ++ ":" ++ sp)

def hb.stop.compactions(stop: Bool, +dir: String) -> IO(Unit):
  match stop:
    case True{}:
      IO.bind(S.mu.Out, Unit, S.mu.run("sh", ["-c", "for f in \"$0\"/run/compact.*.active; do [ -e \"$f\" ] && : > \"${f%.active}.stop\"; done", dir], "", 4096, 5000), o => IO.pure(Unit, Unit{}))
    case False{}:
      IO.pure(Unit, Unit{})

# Cache only capabilities, never keys. Probe on start, /model and
# /compactor auto, not on every status redraw or every summary.
def hb.access.list(o: S.mu.Out) -> Cm.cm.Access:
  match o:
    case S.mu.Out{0, out, err}:
      Bool.pick(Cm.cm.Access, Cm.cm.listed(String.lines(out)), Cm.cm.AgyFlash{}, Cm.cm.Chat{})
    case _:
      Cm.cm.Chat{}

def hb.access.key(o: S.mu.Out, +agy: String) -> IO(Cm.cm.Access):
  match o:
    case S.mu.Out{0, out, err}:
      IO.pure(Cm.cm.Access, Cm.cm.Paid{})
    case _:
      +args = List.append(&2, String, Ay.ay.env(), [agy, "models"])
      IO.bind(S.mu.Out, Cm.cm.Access, S.mu.run("env", Cc.cc.list(args), "", 65536, 4000), r => IO.pure(Cm.cm.Access, hb.access.list(r)))

def hb.key.probe(+path: String) -> IO(S.mu.Out):
  S.mu.run("sh", ["-c", "[ -f \"$0\" ] && [ -r \"$0\" ] && [ -s \"$0\" ] && LC_ALL=C grep -q '[^[:space:]]' \"$0\"", path], "", 4096, 5000)

def hb.refresh.on(on: Bool, +s: hb.S) -> IO(hb.S):
  match on:
    case False{}:
      IO.pure(hb.S, s)
    case True{}:
      +c = hb.cfg(s)
      do IO<hb.S>:
        o : S.mu.Out <- hb.key.probe(A.ap.cfg.gkey(hb.cfg.api(c)))
        a : Cm.cm.Access <- hb.access.key(o, hb.agy.prog(s))
        return hb.with.cfg(s, hb.cfg.route(c, a, hb.cfg.epoch(c)))

def hb.refresh(+s: hb.S) -> IO(hb.S):
  hb.refresh.on(Bool.and(hb.on.gem(s), Bool.not(hb.comp.pinned(s))), s)

def hb.fallback.of(on: Bool, access: Cm.cm.Access) -> String:
  match on access:
    case True{} Cm.cm.Chat{}:
      "; Flash unavailable: no paid key or listed agy Flash; using the Gemini chat model at low effort (shared quota). /compactor auto rechecks"
    case _ _:
      ""

def hb.fallback(+s: hb.S) -> String:
  hb.fallback.of(Bool.and(hb.on.gem(s), Bool.not(hb.comp.pinned(s))), hb.cfg.access(hb.cfg(s)))

# A running provider may be inside a long Process.run. Do not wait for
# its response. Signal cancellation, release the slots, then start a fresh
# generation before accepting another event. Late results cannot win.
def hb.restart.sums(changed: Bool, +s: hb.S) -> IO(hb.S):
  match changed:
    case False{}:
      IO.pure(hb.S, s)
    case True{}:
      +c = hb.cfg(s)
      +next = hb.with.cfg(s, hb.cfg.route(c, hb.cfg.access(c), 1n+hb.cfg.epoch(c)))
      do IO<hb.S>:
        Unit <- hb.stop.compactions(True{}, hb.dir(s))
        w : hb.When <- hb.when()
        r : M.me.Mem & List<&2, M.me.Job> <- M.me.pump(M.me.retire(hb.mem(s)), hb.when.day(w))
        hb.mem.jobs(next, r)

def hb.switched(+before: hb.S, +after: hb.S) -> IO(hb.S):
  do IO<hb.S>:
    +next : hb.S <- hb.refresh(after)
    Unit <- M.me.save(hb.mem(next))
    hb.restart.sums(Bool.pick(Bool, hb.relay.live(before), Bool.not(hb.relay.live(next)), hb.relay.live(next)) || Cm.cm.changed(hb.to.cm(hb.compactor(before)), hb.to.cm(hb.compactor(next))), next)

# The chat pick and auto summary policy are one saved update. Never
# request a priority tier from a different provider on a handoff.
def hb.relay.auto(+on: Bool) -> J.Json:
  Bool.pick(J.Json, on, J.JObj{[J.JKv{"auto", J.JBool{True{}}}, J.JKv{"relay", J.JBool{True{}}}]}, J.JObj{[J.JKv{"auto", J.JBool{True{}}}]})

def hb.relay.pick(+s: hb.S, +name: String) -> A.ap.Pick:
  A.ap.Pick{name, Em.em.effort.fit(name, A.ap.pick.effort(hb.pick(s))), "slow"}

def hb.relay.use(+s: hb.S, +p: A.ap.Pick, +on: Bool) -> IO(hb.S):
  +k = hb.kept.pick(M.me.kept(hb.mem(s)), hb.pick.json(hb.vendor(p), p))
  +m = M.me.with.kept(hb.mem(s), hb.kept.compactor(k, hb.relay.auto(on)))
  hb.switched(s, hb.with.pick(hb.with.mem(s, m), p))

def hb.relay.pair(+s: hb.S) -> String:
  hb.relay.label(s) ++ " · " ++ hb.pick.model(hb.pick(s)) ++ " + " ++ hb.pick.model(hb.compactor(s)) ++ hb.fallback(s)

def hb.relay.cmd(+s: hb.S, +arg: String) -> IO(hb.S):
  +on = String.eq(arg, "on")
  +off = String.eq(arg, "off") && hb.relay(s)
  +p = Bool.pick(A.ap.Pick, on && Bool.not(hb.on.oai(s)), hb.relay.pick(s, "gpt-6.3-astra"), hb.pick(s))
  do IO<hb.S>:
    +next : hb.S <- Bool.pick(IO(hb.S), on || off, hb.relay.use(s, p, on), IO.pure(hb.S, s))
    hb.tell.user(next, "Provider Relay: " ++ hb.relay.pair(next) ++ ". /relay on starts OpenAI + Luna → Neon + Flash (or Neon low) → Opus + Haiku on quota exhaustion. /relay off stays here.")

# One transition at most per quota. If a summary hit the limit first,
# its chat call can still end; resume there without advancing twice.
def hb.relay.advance(target: Maybe<&2, String>, +s: hb.S, +which: String) -> IO(hb.S):
  match target:
    case None{}:
      IO.pure(hb.S, s)
    case Some{+name}:
      do IO<hb.S>:
        +next : hb.S <- hb.relay.use(s, hb.relay.pick(s, name), True{})
        hb.note(next, hb.relay.pair(next) ++ " · " ++ which ++ " quota reached on " ++ hb.pick.model(hb.pick(s)) ++ ". /relay off stays here.")

def hb.relay.next(+s: hb.S, +hit: Bool) -> Maybe<&2, String>:
  Cm.cm.next(hb.relay(s), hb.stack(A.ap.pick.id(hb.pick(s))), hit)

def hb.relay.built(+current: Bool, +quota: Bool, +s: hb.S, +l: U32, +i: U32, line: Maybe<&2, String>) -> IO(hb.S):
  +target = hb.relay.next(s, current && quota)
  Bool.pick(IO(hb.S), Maybe.is_some(&2, String, target), hb.relay.advance(target, s, "summary"), hb.complete(Cm.cm.accept(current, line), s, l, i))

def hb.relay.from(t: hb.T) -> Nat:
  match t:
    case hb.Call{c, wire}:
      wire
    case _:
      0n

# Carry the original input, including attachments, if no output has
# been logged. Otherwise continue from the durable transcript rather
# than pretending an already executed tool request was just sent.
def hb.relay.fresh(ms: List<&2, hb.Msg>, +n: U32) -> Bool:
  match ms:
    case [m]:
      U32.is_eq(hb.msg.end(m), n)
    case _:
      False{}

def hb.relay.resume(+s: hb.S, +left: U32) -> IO(hb.S):
  +sent = hb.sent(s)
  +fresh = hb.relay.fresh(sent, M.me.count(hb.mem(s)))
  +wait = hb.requeue(sent, Bool.pick(U32, fresh, 1, left), hb.wait(s))
  +wire = hb.relay.from(hb.turn(s))
  +same = Nat.is_eq(wire, hb.stack(A.ap.pick.id(hb.pick(s))))
  +next = hb.with.due(hb.with.sent(s, []), True{})
  do IO<hb.S>:
    +after : hb.S <- hb.relay.advance(hb.relay.next(next, same), next, "chat")
    +p : hb.P <- hb.push(after, "note", "(mugen, not the user) Continue the interrupted turn. Check the view and the last tool results first; do not repeat completed actions.")
    +q : hb.S = hb.with.wait(hb.p.s(p), wait)
    hb.go.on(hb.queue(q, hb.p.msg(p)))

# a refused call asked once more (hb.refusal.again): as a relayed turn goes
# on, on the same model, with mugen's note
def hb.refusal.resume(+s: hb.S, +left: U32) -> IO(hb.S):
  +sent = hb.sent(s)
  +fresh = hb.relay.fresh(sent, M.me.count(hb.mem(s)))
  +wait = hb.requeue(sent, Bool.pick(U32, fresh, 1, left), hb.wait(s))
  +next = hb.with.due(hb.with.sent(s, []), True{})
  do IO<hb.S>:
    +p : hb.P <- hb.push(next, "note", hb.refusal.say())
    +q : hb.S = hb.with.wait(hb.p.s(p), wait)
    hb.go.on(hb.queue(q, hb.p.msg(p)))

def hb.relay.end(+s: hb.S, +ok: Bool, +text: String, +stop: U32, +left: U32) -> IO(hb.S):
  +eligible = hb.relay(s) && String.is_empty(hb.halt(s)) && Bool.not(hb.quit(s)) && Bool.not(ok) && U32.is_eq(stop, 7)
  +target = Cm.cm.next(eligible, hb.relay.from(hb.turn(s)), True{})
  Bool.pick(IO(hb.S), Maybe.is_some(&2, String, target), hb.relay.resume(s, left),
    Bool.pick(IO(hb.S), hb.refusal.again(s, ok, text), hb.refusal.resume(s, left), hb.ended(s, ok, text, left)))

def hb.relay.goal(+s: hb.S, +goal: String, +ok: Bool, +text: String, +wire: Nat, +quota: Bool) -> IO(hb.S):
  +on = String.is_empty(hb.halt(s)) && Bool.not(hb.quit(s)) && List.is_empty(&2, hb.Msg, hb.wait(s)) && hb.goal.is(hb.goal(s), goal)
  +same = Nat.is_eq(wire, hb.stack(A.ap.pick.id(hb.pick(s))))
  +target = hb.relay.next(s, on && same && quota)
  Bool.pick(IO(hb.S), Maybe.is_some(&2, String, target),
    IO.bind(hb.S, hb.S, hb.relay.advance(target, s, "goal check"), s2 => hb.check(s2, goal)), hb.checked(s, goal, ok, text))

def hb.comp.warn.cdx(o: S.mu.Out, +sum: String) -> String:
  match o:
    case S.mu.Out{+st, out, err}:
      Bool.pick(String, U32.is_eq(st, 0), "",
        "; summaries on " ++ sum ++ " need `codex login` (or `/compactor haiku-5.5` / `/compactor gemini-2.5-flash-lite`)")

def hb.comp.warn.gapi(o: S.mu.Out, +sum: String, +gkey: String) -> String:
  match o:
    case S.mu.Out{+st, out, err}:
      Bool.pick(String, U32.is_eq(st, 0), "",
        "; summaries on " ++ sum ++ " need a Paid-Tier Gemini API key at " ++ gkey)

# warn if the compactor's vendor differs from the chat's and isn't ready
def hb.comp.warn(same: Bool, ck: Nat, +s: hb.S, +sum: String) -> IO(String):
  match same ck:
    case True{} _:
      IO.pure(String, "")
    case False{} 2n:
      +prog = Cc.cc.cfg.codex(A.ap.cfg.cc(hb.cfg.api(hb.cfg(s))))
      IO.bind(S.mu.Out, String, S.mu.run("sh", ["-c", "command -v \"$0\" > /dev/null 2>&1 || exit 127; \"$0\" login status > /dev/null 2>&1", prog], "", 4096, 15000), o => IO.pure(String, hb.comp.warn.cdx(o, sum)))
    case False{} 3n:
      +gkey = A.ap.cfg.gkey(hb.cfg.api(hb.cfg(s)))
      IO.bind(S.mu.Out, String, S.mu.run("sh", ["-c", "[ -s \"$0\" ]", gkey], "", 4096, 5000), o => IO.pure(String, hb.comp.warn.gapi(o, sum, gkey)))
    case _ _:
      IO.pure(String, "")

def hb.set.pick.go(gapi: Bool, +s: hb.S, +p: A.ap.Pick) -> IO(hb.S):
  match gapi:
    case True{}:
      hb.tell.user(s, hb.pick.model(p) ++ " runs on the Gemini Developer REST API for /compactor summaries only (no tool calling); use /compactor " ++ hb.pick.model(p))
    case False{}:
      +k = hb.kept.pick(M.me.kept(hb.mem(s)), hb.pick.json(hb.vendor(p), p))
      +manual = hb.relay(s) && Bool.not(String.eq(hb.pick.model(hb.pick(s)), hb.pick.model(p)))
      +m = M.me.with.kept(hb.mem(s), Bool.pick(M.me.Kept, manual, hb.kept.compactor(k, hb.relay.auto(False{})), k))
      +chatk = hb.stack(A.ap.pick.id(p))
      do IO<hb.S>:
        +s1 : hb.S <- hb.switched(s, hb.with.pick(hb.with.mem(s, m), p))
        +cp1 : A.ap.Pick = hb.compactor(s1)
        +compk : Nat = hb.stack(A.ap.pick.id(cp1))
        note : String <- hb.key.note(chatk, hb.agy.prog(s1), hb.pick.model(cp1), Cc.cc.cfg.codex(A.ap.cfg.cc(hb.cfg.api(hb.cfg(s1)))))
        warn : String <- hb.comp.warn(Nat.is_eq(chatk, compk), compk, s1, hb.pick.model(cp1))
        hb.tell.user(s1, "the chat now runs on " ++ hb.pick.label(p) ++ note ++ warn ++ hb.fallback(s1) ++ Bool.pick(String, manual, "; Relay off", ""))

def hb.set.pick(+s: hb.S, +p: A.ap.Pick) -> IO(hb.S):
  hb.set.pick.go(A.ap.gapi(A.ap.pick.id(p)), s, p)

def hb.set.goal(+s: hb.S, g: Maybe<&2, String>) -> IO(hb.S):
  +m = M.me.with.kept(hb.mem(s), hb.kept.goal(M.me.kept(hb.mem(s)), g))
  IO.bind(Unit, hb.S, M.me.save(m), u => IO.pure(hb.S, hb.with.mem(s, m)))

# The status --------------------------------------------------------------------------
#
# What mugen says as it starts, and on /status: the account, the plan's
# limits (as the latest call said them), the chat and its view, the models,
# the mode, the work dir, the goal, the agents.

def hb.raw(m: Maybe<&2, J.Json>) -> String:
  match m:
    case Some{J.JNum{r}}:
      r
    case _:
      ""

# a fraction (0.11) as a whole percent (11)
def hb.pct(+raw: String) -> U32:
  +ps = L.tl.split(raw, ".")
  +ip = Maybe.default(&2, String, List.get(&2, String, ps, 0n), "0")
  +fp = String.take(Maybe.default(&2, String, List.get(&2, String, ps, 1n), "") ++ "00", 2n)
  Bool.pick(U32, String.contains(raw, "e"), 0, (U32.from_nat(Maybe.default(&2, Nat, Nat.read(ip), 0n)) * 100 + U32.from_nat(Maybe.default(&2, Nat, Nat.read(fp), 0n)) : U32))

def hb.ymd(+ms: Nat, +tz: U32) -> String:
  String.take(C.ck.show(ms, tz), 10n)

# a window's use and reset (in seconds), "" if the call said nothing of it
def hb.window(+name: String, m: Maybe<&2, J.Json>, +tz: U32, day: Bool) -> String:
  match m:
    case Some{+o}:
      +at = Nat.mul(Maybe.default(&2, Nat, J.js.num(o, "resetsAt"), 0n), 1000n)
      name ++ " " ++ U32.show(hb.pct(hb.raw(J.js.field(o, "utilization")))) ++ "%"
        ++ Bool.pick(String, Nat.is_eq(at, 0n), "", " (resets " ++ Bool.pick(String, day, hb.ymd(at, tz), hb.hm(at, tz)) ++ ")")
    case None{}:
      ""

def hb.nonempty(xs: List<&2, String>) -> List<&2, String>:
  match xs:
    case []:
      []
    case +x <> t:
      List.append(&2, String, Bool.pick(List<&2, String>, String.is_empty(x), [], [x]), hb.nonempty(t))

def hb.limits.of(+j: J.Json, +tz: U32) -> String:
  +info = Maybe.default(&2, J.Json, J.js.field(j, "info"), J.JObj{[]})
  +wins = Maybe.default(&2, J.Json, J.js.field(info, "unifiedWindows"), J.JObj{[]})
  +status = Maybe.default(&2, String, J.js.str(info, "status"), "")
  +said = hb.nonempty([hb.window("5-hour", J.js.field(wins, "five_hour"), tz, False{}), hb.window("weekly", J.js.field(wins, "seven_day"), tz, True{}),
    Bool.pick(String, Bool.or(String.is_empty(status), String.eq(status, "allowed")), "", status)])
  Bool.pick(String, List.is_empty(&2, String, said), "no figures yet", T.tx.join(said, " · "))
    ++ " · as of " ++ hb.hm(Maybe.default(&2, Nat, J.js.num(j, "at"), 0n), tz)

def hb.limits.json(m: Maybe<&2, J.Json>, +tz: U32) -> String:
  match m:
    case Some{+j}:
      hb.limits.of(j, tz)
    case None{}:
      "shown after the first reply"

def hb.limits.got(r: Result<&1, &1, U32 & String, String>, +tz: U32) -> String:
  match r:
    case Done{t}:
      hb.limits.json(J.js.read(t), tz)
    case Fail{e}:
      "shown after the first reply"

# the chat runs on Claude Code (its sign-in, its plan's limits)
def hb.on.cc(+s: hb.S) -> Bool:
  Cc.cc.claude(A.ap.cfg.cc(hb.cfg.api(hb.cfg(s))))

# what pays for the calls, where no plan's limits are known (--api)
def hb.billed(+s: hb.S) -> String:
  "billed per token to the API key"

# what pays for a Gemini model's calls, and for an OpenAI model's
def hb.billed.agy() -> String:
  "agy's sign-in pays (your Google Antigravity plan's quota; `agy usage` shows what is left)"

def hb.billed.codex() -> String:
  "codex's sign-in pays (a ChatGPT plan's usage: codex says its limit when one is hit)"

# the chat on a Gemini or an OpenAI model: what pays for its calls ("" on
# Claude's)
def hb.billed.gem(+s: hb.S) -> String:
  Bool.pick(String, hb.on.gem(s), " · the chat's Gemini calls: " ++ hb.billed.agy(), Bool.pick(String, hb.on.oai(s), " · the chat's OpenAI calls: " ++ hb.billed.codex(), ""))

def hb.limits(+s: hb.S) -> IO(String):
  Bool.pick(IO(String), hb.on.ext(s), IO.pure(String, Bool.pick(String, hb.on.gem(s), hb.billed.agy(), hb.billed.codex())),
    do IO<String>:
      +now : Nat <- S.mu.wall()
      tz : U32 <- S.mu.tzoff(now)
      r : Result<&1, &1, U32 & String, String> <- S.mu.read_file(hb.dir(s) ++ "/run/limits.json")
      return Bool.pick(String, hb.on.cc(s), hb.limits.got(r, tz), hb.billed(s)))

def hb.paint(tty: Bool, +code: String, +text: String) -> String:
  match tty:
    case True{}:
      Tm.tm.esc(code, text)
    case False{}:
      text

def hb.row(+s: hb.S, +key: String, +text: String) -> String:
  "  " ++ hb.paint(hb.tty(s), "2", key ++ T.tx.repeat(" ", Nat.sub(10n, String.length(key)))) ++ text ++ "\n"

def hb.goal.text(m: Maybe<&2, String>) -> String:
  match m:
    case Some{g}:
      g
    case None{}:
      "none"

# the view's room left before it folds, in percent
def hb.left(+s: hb.S) -> U32:
  +size = U32.min(M.me.v.size(M.me.view(hb.mem(s))), M.me.high())
  U32.div(((M.me.high() - size : U32) * 100 : U32), M.me.high())

def hb.tilde(+home: String, +path: String) -> String:
  Bool.pick(String, Bool.and(Bool.not(String.is_empty(home)), String.starts_with(path, home)), "~" ++ String.drop(path, String.length(home)), path)

def hb.workdir(+s: hb.S) -> String:
  hb.tilde(hb.cfg.home(hb.cfg(s)), hb.cfg.work(hb.cfg(s)) ++ "/main")

def hb.acct(+s: hb.S) -> String:
  Bool.pick(String, hb.on.gem(s), "agy's own sign-in (run `agy` to sign in or /logout), on agy",
    Bool.pick(String, hb.on.oai(s), "codex's own sign-in (codex login), on codex", hb.cfg.acct(hb.cfg(s))))

def hb.status.lines(+s: hb.S, +lim: String) -> String:
  +m = hb.mem(s)
  +agents = hb.working(hb.agents(s))
  +p = hb.pick(s)
  +cp = hb.compactor(s)
  +spd = Bool.pick(String, hb.on.gem(s), "", " · speed " ++ A.ap.pick.speed(p))
  hb.row(s, "account", hb.acct(s))
    ++ hb.row(s, "limits", lim)
    ++ hb.row(s, "chat", U32.show(M.me.count(m)) ++ " messages · view " ++ U32.show(U32.div(M.me.v.size(M.me.view(m)), 1000)) ++ " KB, " ++ U32.show(hb.left(s)) ++ "% left before it folds · " ++ U32.show(M.me.nbusy(m)) ++ " summarizing")
    ++ Bool.pick(String, hb.relay(s), hb.row(s, "relay", hb.relay.label(s) ++ " · OpenAI → Neon → Opus · /relay off"), "")
    ++ hb.row(s, "model", hb.paint(hb.tty(s), "36", hb.pick.model(p)) ++ " · effort " ++ A.ap.pick.effort(p) ++ spd ++ " · summaries on " ++ hb.pick.model(cp) ++ " (" ++ A.ap.pick.effort(cp) ++ Bool.pick(String, hb.comp.pinned(s), ", pinned", "") ++ ")")
    ++ hb.row(s, "mode", Bool.pick(String, hb.plan(s), hb.paint(hb.tty(s), "33", "plan") ++ ": mugen reads and proposes; /auto lets it act", hb.paint(hb.tty(s), "32", "auto") ++ ": mugen runs its tools as it needs them; /plan to plan first"))
    ++ hb.row(s, "thoughts", Bool.pick(String, hb.thoughts(s), "on: shown dim, kept nowhere; /thoughts off", "off: none asked for; /thoughts on"))
    ++ hb.row(s, "work dir", hb.workdir(s))
    ++ hb.row(s, "goal", hb.goal.text(hb.goal(s)))
    ++ hb.row(s, "agents", Bool.pick(String, hb.busy(hb.turn(s)), "a turn runs; ", "") ++ Bool.pick(String, List.is_empty(&2, String, agents), "none at work", T.tx.join(agents, ", ") ++ " at work"))

# what mugen says as it starts, on a terminal
def hb.banner(+s: hb.S, +lim: String) -> String:
  "\n" ++ Tm.tm.esc("1;35", "\u{7121}\u{9650} mugen") ++ Tm.tm.esc("2", "  one chat that never ends") ++ "\n" ++ hb.status.lines(s, lim) ++ Tm.tm.esc("2", "  /help lists the commands")

# tmux (on a terminal, in a tmux pane): the window named for mugen as it
# starts, "mugen …" while mugen works, its bell rung when a reply comes while
# you look at another window (tmux flags it), its own naming back as mugen
# quits
def hb.tmux.go(on: Bool, args: List<String>) -> IO(S.mu.Out):
  match on:
    case True{}:
      S.mu.run("tmux", args, "", 4096, 5000)
    case False{}:
      IO.pure(S.mu.Out, S.mu.Out{1, "", ""})

def hb.tmux.name(+s: hb.S, +name: String) -> IO(Unit):
  do IO<Unit>:
    +pane : String <- S.mu.env("TMUX_PANE", "")
    o : S.mu.Out <- hb.tmux.go(Bool.and(hb.tty(s), Bool.not(String.is_empty(pane))), ["rename-window", "-t", pane, name])
    return Unit{}

def hb.welcome(+s: hb.S) -> IO(Unit):
  Bool.pick(IO(Unit), hb.tty(s), IO.bind(String, Unit, hb.limits(s), lim => IO.bind(Unit, Unit, hb.info(s, hb.banner(s, lim)), u => hb.tmux.name(s, "mugen"))), IO.pure(Unit, Unit{}))

def hb.status.show(+s: hb.S) -> IO(hb.S):
  IO.bind(String, hb.S, hb.limits(s), lim => IO.bind(Unit, hb.S, hb.info.w(s, hb.status.lines(s, lim)), u => IO.pure(hb.S, s)))

def hb.with.model(p: A.ap.Pick, +m2: String) -> A.ap.Pick:
  match p:
    case A.ap.Pick{m, +e, sp}:
      +m3 = Maybe.default(&2, String, Em.em.model.at(m2), m2)
      A.ap.Pick{m3, Em.em.effort.fit(m3, e), sp}

def hb.model.rows(ms: List<&2, Em.em.Md>, +cur: String, +i: Nat) -> List<&2, String>:
  match ms:
    case []:
      []
    case +m <> rest:
      +id = Em.em.md.id(m)
      +pad = T.tx.repeat(" ", Nat.sub(19n, U32.to_nat(U32.min(18, U32.from_nat(String.length(id))))))
      +mark = Bool.pick(String, String.eq(id, cur), " \u{2713}", "")
      (Bool.pick(String, Nat.is_lt(i, 10n), "  ", " ") ++ Nat.show(i) ++ ". " ++ id ++ pad ++ Em.em.md.desc(m) ++ mark) <> hb.model.rows(rest, cur, Nat.add(i, 1n))

def hb.model.menu(+s: hb.S) -> String:
  +p = hb.pick(s)
  +cp = hb.compactor(s)
  "Choose a model (now " ++ hb.pick.label(p) ++ " \u{b7} summaries on " ++ hb.pick.model(cp) ++ "):\n"
    ++ T.tx.join(hb.model.rows(Em.em.models(), hb.pick.model(p), 1n), "\n")
    ++ "\nType 1-" ++ Nat.show(List.length(&2, Em.em.Md, Em.em.models())) ++ " (or /model NAME) to switch; anything else cancels."

def hb.model.prompt(+s: hb.S, id: Nat) -> IO(hb.S):
  +s1 = hb.with.pick.ask(s, Nat.mul(id, 2n))
  IO.bind(Unit, hb.S, hb.info(s1, hb.model.menu(s1)), u => IO.pure(hb.S, s1))

def hb.comp.split(gapi: Bool, +s: String) -> String & List<&2, String>:
  match gapi:
    case True{}:
      ("gemini-api:", L.tl.split(String.drop(s, 11n), ":"))
    case False{}:
      ("", L.tl.split(s, ":"))

def hb.comp.part(+ps: List<&2, String>, +k: Nat, +d: String) -> String:
  +x = Maybe.default(&2, String, List.get(&2, String, ps, k), "")
  Bool.pick(String, String.is_empty(x), d, x)

def hb.comp.parse.from(parts: String & List<&2, String>) -> A.ap.Pick:
  match parts:
    case (+pre, +ps):
      +m0 = hb.comp.part(ps, 0n, "haiku-5.5")
      +m = Bool.pick(String, String.is_empty(pre), m0, pre ++ m0)
      +e0 = hb.comp.part(ps, 1n, Cm.cm.default.effort(m))
      A.ap.Pick{m, Em.em.effort.fit(m, e0), hb.comp.part(ps, 2n, "slow")}

def hb.comp.parse(+s: String) -> A.ap.Pick:
  hb.comp.parse.from(hb.comp.split(Cm.cm.is.gapi.prefix(s), s))

def hb.comp.agy.said(o: S.mu.Out, +prog: String) -> String:
  match o:
    case S.mu.Out{+st, out, err}:
      Bool.pick(String, U32.is_eq(st, 0), " (Gemini on agy sign-in; shares Gemini quota)",
        Bool.pick(String, U32.is_eq(st, 127), "; but there is no " ++ prog ++ " to run",
          "; but agy is not signed in: run `" ++ prog ++ "` in a terminal"))

def hb.comp.cdx.said(o: S.mu.Out, +prog: String) -> String:
  match o:
    case S.mu.Out{+st, out, err}:
      Bool.pick(String, U32.is_eq(st, 0), " (OpenAI on codex sign-in)",
        Bool.pick(String, U32.is_eq(st, 127), "; but there is no " ++ prog ++ " to run",
          "; but codex is not signed in: run `" ++ prog ++ " login` in a terminal"))

def hb.comp.gapi.said(o: S.mu.Out, +path: String) -> String:
  match o:
    case S.mu.Out{+st, out, err}:
      Bool.pick(String, U32.is_eq(st, 0), " (Gemini Developer REST API, key in " ++ path ++ "; Paid Tier required, billing not verified)",
        "; but no Gemini API key at " ++ path ++ " (put a Paid Tier key there or set MUGEN_GEMINI_KEY)")

def hb.comp.note(k: Nat, +s: hb.S) -> IO(String):
  match k:
    case 1n:
      +agy = hb.agy.prog(s)
      IO.bind(S.mu.Out, String, S.mu.run("sh", ["-c", "command -v \"$0\" > /dev/null 2>&1 || exit 127; env -u GEMINI_API_KEY -u GOOGLE_API_KEY -u AGY_ADC_AUTH -u GOOGLE_GEMINI_BASE_URL -u GOOGLE_APPLICATION_CREDENTIALS \"$0\" usage --json > /dev/null 2>&1", agy], "", 4096, 15000), o => IO.pure(String, hb.comp.agy.said(o, agy)))
    case 2n:
      +cdx = Cc.cc.cfg.codex(A.ap.cfg.cc(hb.cfg.api(hb.cfg(s))))
      IO.bind(S.mu.Out, String, S.mu.run("sh", ["-c", "command -v \"$0\" > /dev/null 2>&1 || exit 127; \"$0\" login status > /dev/null 2>&1", cdx], "", 4096, 15000), o => IO.pure(String, hb.comp.cdx.said(o, cdx)))
    case 3n:
      +gkey = A.ap.cfg.gkey(hb.cfg.api(hb.cfg(s)))
      +shown = hb.tilde(hb.cfg.home(hb.cfg(s)), gkey)
      IO.bind(S.mu.Out, String, S.mu.run("sh", ["-c", "[ -s \"$0\" ]", gkey], "", 4096, 5000), o => IO.pure(String, hb.comp.gapi.said(o, shown)))
    case _:
      IO.pure(String, Bool.pick(String, hb.on.cc(s), " (Claude Code)", " (Anthropic API)"))

def hb.comp.rows(ms: List<&2, Em.em.Md>, +cur: String, +i: Nat) -> List<&2, String>:
  match ms:
    case []:
      []
    case +m <> rest:
      +id = Em.em.md.id(m)
      +pad = T.tx.repeat(" ", Nat.sub(23n, U32.to_nat(U32.min(22, U32.from_nat(String.length(id))))))
      +mark = Bool.pick(String, String.eq(id, cur), " \u{2713}", "")
      (Bool.pick(String, Nat.is_lt(i, 10n), "  ", " ") ++ Nat.show(i) ++ ". " ++ id ++ pad ++ Em.em.md.desc(m) ++ mark) <> hb.comp.rows(rest, cur, Nat.add(i, 1n))

def hb.comp.menu(+s: hb.S) -> String:
  +cp = hb.compactor(s)
  +mode = Bool.pick(String, hb.comp.pinned(s), "pinned", "auto")
  +cur = Bool.pick(String, hb.comp.pinned(s), hb.pick.model(cp), "auto")
  "Choose a summary model (now " ++ hb.pick.label(cp) ++ ", " ++ mode ++ "):\n"
    ++ T.tx.join(hb.comp.rows(Em.em.compactors(), cur, 1n), "\n")
    ++ "\nType 1-" ++ Nat.show(List.length(&2, Em.em.Md, Em.em.compactors())) ++ " (or /compactor NAME[:EFFORT] or /compactor auto) to switch; anything else cancels."

def hb.comp.prompt(+s: hb.S, id: Nat) -> IO(hb.S):
  +s1 = hb.with.pick.ask(s, Nat.add(Nat.mul(id, 2n), 1n))
  IO.bind(Unit, hb.S, hb.info(s1, hb.comp.menu(s1)), u => IO.pure(hb.S, s1))

def hb.set.comp.go(auto: Bool, +s: hb.S, +arg: String) -> IO(hb.S):
  match auto:
    case True{}:
      +j = hb.relay.auto(hb.relay(s))
      +m = M.me.with.kept(hb.mem(s), hb.kept.compactor(M.me.kept(hb.mem(s)), j))
      do IO<hb.S>:
        +s1 : hb.S <- hb.switched(s, hb.with.mem(s, m))
        +cp1 : A.ap.Pick = hb.compactor(s1)
        note : String <- hb.comp.note(hb.stack(A.ap.pick.id(cp1)), s1)
        hb.tell.user(s1, "summaries now follow the chat's vendor: " ++ hb.pick.label(cp1) ++ note ++ hb.fallback(s1))
    case False{}:
      +cp = hb.comp.parse(arg)
      +m = M.me.with.kept(hb.mem(s), hb.kept.compactor(M.me.kept(hb.mem(s)), hb.pick.json(hb.vendor(cp), cp)))
      do IO<hb.S>:
        +s1 : hb.S <- hb.switched(s, hb.with.mem(s, m))
        note : String <- hb.comp.note(hb.stack(A.ap.pick.id(cp)), s1)
        hb.tell.user(s1, "summaries now run on " ++ hb.pick.label(cp) ++ note ++ Bool.pick(String, hb.relay(s), "; Relay off", ""))

# A missing key must not replace a working compactor. Check the file only.
def hb.comp.ready(o: S.mu.Out, +s: hb.S, +arg: String, +path: String) -> IO(hb.S):
  match o:
    case S.mu.Out{0, out, err}:
      hb.set.comp.go(False{}, s, arg)
    case _:
      hb.tell.user(s, "summaries unchanged: put a Paid Tier Gemini API key in " ++ path ++ " or set MUGEN_GEMINI_KEY to its file")

def hb.comp.choose(invalid: Bool, rest: Bool, +s: hb.S, +arg: String) -> IO(hb.S):
  match invalid rest:
    case True{} _:
      hb.tell.user(s, "summaries unchanged: /compactor takes a menu number, a model name or auto")
    case False{} True{}:
      +path = A.ap.cfg.gkey(hb.cfg.api(hb.cfg(s)))
      IO.bind(S.mu.Out, hb.S, hb.key.probe(path),
        o => hb.comp.ready(o, s, arg, hb.tilde(hb.cfg.home(hb.cfg(s)), path)))
    case False{} False{}:
      hb.set.comp.go(Cm.cm.is.auto(arg), s, arg)

def hb.set.compactor(+s: hb.S, +raw: String) -> IO(hb.S):
  +arg = Maybe.default(&2, String, Em.em.compactor.at(raw), raw)
  +bad = Bool.or(Maybe.is_some(&2, Nat, Nat.read(arg)), Bool.or(String.contains(arg, " "), String.eq(arg, "gemini-api:")))
  hb.comp.choose(bad, A.ap.gapi(A.ap.pick.id(hb.comp.parse(arg))), s, arg)

def hb.with.effort(p: A.ap.Pick, +e2: String) -> A.ap.Pick:
  match p:
    case A.ap.Pick{m, e, sp}:
      A.ap.Pick{m, e2, sp}

def hb.with.speed(p: A.ap.Pick, +sp2: String) -> A.ap.Pick:
  match p:
    case A.ap.Pick{m, e, sp}:
      A.ap.Pick{m, e, sp2}

# Late messages ---------------------------------------------------------------------
#
# A message of the user's is read when a tool returns after mugen's call got
# it, and a shell command has no time limit: one that never ended held every
# message for 6 hours. So once a message has waited MUGEN_LATE seconds (5
# minutes) with no tool returned since, and a command of mugen's runs, the
# command is cut as /now cuts it, and the user is told. A command that
# starts after the messages were read runs as long as it likes. A wait with
# no command to cut (mugen thinks) is looked at again; a turn is never stopped.

def hb.late.secs() -> IO(U32):
  IO.bind(String, U32, S.mu.env("MUGEN_LATE", "300"), t => IO.pure(U32, U32.from_nat(Maybe.default(&2, Nat, Nat.read(T.tx.trim(t)), 300n))))

# (a computation of its own: sleeps, then tells the hub)
def hb.late.wait(+inbox: Chan(E.ev.Ev), +secs: U32) -> IO(Unit):
  do IO<Unit>:
    o : S.mu.Out <- S.mu.run("sleep", [U32.show(secs)], "", 64, (secs * 1000 + 60000 : U32))
    E.ev.send(inbox, E.ev.Late{})

def hb.late.start(on: Bool, +s: hb.S) -> IO(hb.S):
  match on:
    case False{}:
      IO.pure(hb.S, s)
    case True{}:
      do IO<hb.S>:
        +now : Nat <- IO.now()
        +secs : U32 <- hb.late.secs()
        Unit <- IO.spawn(Unit, hb.late.wait(hb.inbox(s), secs))
        return hb.with.late(s, now)

# a message came as the call runs: its clock starts, unless an older one's runs
def hb.late.arm(+s: hb.S) -> IO(hb.S):
  hb.late.start(Bool.and(Nat.is_eq(hb.turn.k(hb.turn(s)), 2n), Nat.is_eq(hb.late(s), 0n)), s)

# a tool returned: the messages it was handed are read; those still held or
# waiting keep the clock
def hb.late.heard(+s: hb.S, +kind: String) -> hb.S:
  +none = Bool.and(List.is_empty(&2, Pe.pe.Held, hb.held(s)), List.is_empty(&2, hb.Msg, hb.wait(s)))
  Bool.pick(hb.S, Bool.and(String.eq(kind, "echo"), none), hb.with.late(s, 0n), s)

# the user's words logged, taken by the turn
def hb.said(+s: hb.S, +text: String) -> IO(hb.S):
  IO.bind(hb.S, hb.S, hb.late.arm(s), +s1 => IO.bind(hb.P, hb.S, hb.push(s1, "user", text), +p => hb.take(hb.p.s(p), hb.p.msg(p))))

# Held messages ---------------------------------------------------------------------
#
# On a full screen, a message the user sends while mugen works is held here,
# not logged, until mugen can read it: at its next tool call (it reads it
# after that tool, as it always did), at the turn's end, or at /now. Until
# then Up (the screen's /back) takes the newest back to the editor, so only
# the version sent at last is ever logged or shown. The screen shows a
# message once it is logged.

def hb.shown.user(m: Maybe<&2, Chan(Sc.sc.In)>, +t: String) -> IO(Unit):
  match m:
    case Some{+c}:
      hb.put.now(c, "", "user", t)
    case None{}:
      IO.pure(Unit, Unit{})

# logged, shown, taken
def hb.said.shown(+s: hb.S, +t: String) -> IO(hb.S):
  IO.bind(Unit, hb.S, hb.shown.user(hb.scr(s), t), u => hb.said(s, t))

def hb.said.user(+s: hb.S, +t: String, id: Nat) -> IO(hb.S):
  Bool.pick(IO(hb.S), Bool.and(hb.on.screen(s), Bool.not(Nat.is_eq(hb.turn.k(hb.turn(s)), 0n))), hb.late.arm(hb.with.held(s, List.append(&2, Pe.pe.Held, hb.held(s), [Pe.pe.Held{id,t}]))),
    hb.said.shown(s, t))

def hb.release.go(+ts: List<&2, Pe.pe.Held>, +s: hb.S) -> IO(hb.S):
  match ts:
    case []:
      IO.pure(hb.S, s)
    case Pe.pe.Held{id,t} <> rest:
      do IO<hb.S>:
        +s2 : hb.S <- hb.said.shown(s, t)
        hb.release.go(rest, s2)

# every message held, logged and taken, oldest first
def hb.release(+s: hb.S) -> IO(hb.S):
  hb.release.go(hb.held(s), hb.with.held(s, []))

# the reminders due, each as mugen's own message: logged, shown, taken (a
# turn starts for it, or the running one reads it after its tool)
def hb.rd.give(rs: List<&2, Rd.rd.R>, +s: hb.S, +tz: U32) -> IO(hb.S):
  match rs:
    case []:
      IO.pure(hb.S, s)
    case r <> rest:
      IO.bind(hb.S, hb.S, hb.said.shown(s, Rd.rd.say(r, tz)), s2 => hb.rd.give(rest, s2, tz))

def hb.rd.save.if(go: Bool, +dir: String, f: Rd.rd.F) -> IO(Unit):
  match go:
    case True{}:
      hb.rd.save(dir, f)
    case False{}:
      IO.pure(Unit, Unit{})

# (ev.Remind) every reminder whose time came: out of the file, into the
# chat; and a wait for the soonest left
def hb.rd.fire(+s: hb.S) -> IO(hb.S):
  do IO<hb.S>:
    +f : Rd.rd.F <- hb.rd.load(hb.dir(s))
    +now : Nat <- S.mu.wall()
    +tz : U32 <- S.mu.tzoff(now)
    +due : List<&2, Rd.rd.R> = Rd.rd.due(Rd.rd.f.rs(f), now)
    +left : Rd.rd.F = Rd.rd.with.rs(f, Rd.rd.later(Rd.rd.f.rs(f), now))
    Unit <- hb.rd.save.if(Bool.not(List.is_empty(&2, Rd.rd.R, due)), hb.dir(s), left)
    Unit <- hb.rd.arm(Rd.rd.first(Rd.rd.f.rs(left)), hb.inbox(s))
    hb.rd.give(due, s, tz)

def hb.rd.out(o: E.ev.Out) -> String:
  match o:
    case E.ev.Out{t, x}:
      t

def hb.rd.cmd.k(k: Nat, +s: hb.S, +rest: String) -> IO(E.ev.Out):
  match k:
    case 0n:
      hb.rd.list(s)
    case 1n:
      hb.rd.cancel(s, U32.from_nat(Maybe.default(&2, Nat, Nat.read(T.tx.trim(String.drop(rest, 7n))), 0n)))
    case _:
      +p = Rd.rd.split(rest)
      hb.rd.set(s, Rd.rd.p.when(p), Rd.rd.p.text(p), "you")

# /remind: alone, the list; `/remind cancel N`; else `/remind WHEN TEXT`
def hb.rd.cmd(+s: hb.S, +rest: String) -> IO(hb.S):
  +k = Bool.pick(Nat, String.is_empty(rest), 0n, Bool.pick(Nat, String.starts_with(rest, "cancel "), 1n, 2n))
  IO.bind(E.ev.Out, hb.S, hb.rd.cmd.k(k, s, rest), o => hb.tell.user(s, hb.rd.out(o)))

# 0 nothing waits any more, 1 look again, 2 cut the command
def hb.late.k(+s: hb.S, +now: Nat, +secs: U32, +pid: U32) -> Nat:
  +on = Bool.and(Nat.is_eq(hb.turn.k(hb.turn(s)), 2n), Nat.is_gt(hb.late(s), 0n))
  +due = Bool.and(Nat.is_ge(Nat.sub(now, hb.late(s)), Nat.mul(U32.to_nat(secs), 1000n)), U32.is_gt(pid, 0))
  Bool.pick(Nat, on, Bool.pick(Nat, due, 2n, 1n), 0n)

def hb.late.words(+secs: U32) -> String:
  Bool.pick(String, U32.is_ge(secs, 60), U32.show((secs / 60 : U32)) ++ " minutes", U32.show(secs) ++ " seconds")

def hb.late.fire(k: Nat, +s: hb.S, +secs: U32, +pid: U32) -> IO(hb.S):
  match k:
    case 0n:
      IO.pure(hb.S, hb.with.late(s, 0n))
    case 1n:
      IO.bind(Unit, hb.S, IO.spawn(Unit, hb.late.wait(hb.inbox(s), Bool.pick(U32, U32.is_lt(secs, 30), secs, 30))), u => IO.pure(hb.S, s))
    case _:
      do IO<hb.S>:
        +s2 : hb.S <- hb.release(s)
        r : Result<&1, &1, U32 & String, Unit> <- S.mu.save(hb.ctl(s2, "") ++ ".cut", hb.cut.late(hb.cut.n(s), hb.late.words(secs)), 0)
        x : U32 <- S.mu.kill(pid, 1, 9)
        hb.tell.user(hb.with.late(s2, 0n), "your messages waited " ++ hb.late.words(secs) ++ ", so mugen's command was cut: it reads them with what the command printed")

# (the clock's event, E.ev.Late)
def hb.late.over(+s: hb.S) -> IO(hb.S):
  do IO<hb.S>:
    +now : Nat <- IO.now()
    +secs : U32 <- hb.late.secs()
    +pid : U32 <- IO.bind(Result<&1, &1, U32 & String, String>, U32, S.mu.read_file(hb.ctl(s, "") ++ ".pid"), r => IO.pure(U32, hb.pid.of(r)))
    hb.late.fire(hb.late.k(s, now, secs, pid), s, secs, pid)

def hb.display(m: Maybe<&2, Chan(Sc.sc.In)>, +s: hb.S, x: Sc.sc.In) -> IO(hb.S):
  match m:
    case Some{c}:
      IO.bind(Unit,hb.S,Sc.sc.tell(c,x),u => IO.pure(hb.S,s))
    case None{}:
      IO.pure(hb.S,s)

def hb.back.mine(+s: hb.S, +id: Nat, n: Nat, m: Maybe<&2,String>) -> IO(hb.S):
  match m:
    case None{}:
      hb.tell.user(s, "the newest queued message is another screen's; it stays queued")
    case Some{+t}:
      +x = Bool.pick(Sc.sc.In,Nat.is_eq(id,1n),Sc.sc.Back{t},Sc.sc.Return{id,t})
      hb.display(hb.scr(s),hb.with.held(s,List.take(&2,Pe.pe.Held,hb.held(s),n)),x)

def hb.back.at(+s: hb.S, +id: Nat, n: Nat, m: Maybe<&2,Pe.pe.Held>) -> IO(hb.S):
  match m:
    case None{}:
      hb.tell.user(s, "nothing waiting can be edited: mugen has it already")
    case Some{msg}:
      hb.back.mine(s,id,n,Pe.pe.mine(id,msg))

# Only the screen that sent the last held message may take it back.
def hb.back(+s: hb.S, id: Nat) -> IO(hb.S):
  +hs = hb.held(s)
  +i = Nat.sub(List.length(&2,Pe.pe.Held,hs),1n)
  hb.back.at(s,id,i,List.get(&2,Pe.pe.Held,hs,i))

def hb.view.texts(ps: List<&2, R.tr.P>, +nodes: I.im.M<V.vw.Node>) -> List<&2, String>:
  match ps:
    case []:
      []
    case p <> t:
      V.vw.text(nodes, p) <> hb.view.texts(t, nodes)

# The user's own shell ---------------------------------------------------------------
#
# `!command`: a shell command of the user's, run at once (mugen working or
# not) in the background, in the directory mugen started in, by a fresh
# $SHELL, as the shell tool runs mugen's own (its output clipped the same
# way). The screen shows it as a tool block of the user's ("you"); the chat
# logs it as the user's message (`!command`, then what it printed), which
# mugen reads in its next turn: it starts none (one in a terminal of its
# own does, below). One runs at a time; `/stop !` (or a bare `/stop`) kills
# it.

def hb.bang.call(+cmd: String) -> String:
  "shell " ++ J.js.write(J.JObj{[J.JKv{"command", J.JStr{cmd}}]})

def hb.out.text(o: E.ev.Out) -> String:
  match o:
    case E.ev.Out{t, f}:
      t

def hb.bang.run(+env: L.tl.Env, +inbox: Chan(E.ev.Ev), +cmd: String) -> IO(Unit):
  do IO<Unit>:
    +home : String <- S.mu.env("HOME", "/")
    +cwd : String <- S.mu.env("PWD", home)
    o : E.ev.Out <- L.tl.shell(env, cwd, cmd)
    E.ev.send(inbox, E.ev.Ran{cmd, hb.out.text(o), False{}})

# A command that asks for a password (sudo in it, or in what its first
# word is an alias of: `!ns`) runs in a terminal of its own instead, a tmux
# window beside mugen's: the password goes from your keys to sudo there,
# never through mugen (sudo reads it from that terminal, without echo; mugen
# reads only what the command prints, kept in run/term/ID.out). mugen-web
# shows that window and types into it (run/term.json says which), from the
# tailnet only. Its end (or the window closed) logs it as any `!` command,
# and is taken as a message is: it starts a turn, or goes to the running
# one. Such a command is mugen's to wait for (it asks the user to run what
# needs a password: it can't), so mugen sees whether it worked, and goes on.
def hb.bang.needs.got(o: S.mu.Out) -> Bool:
  String.contains(Cc.cc.out.text(o), "sudo")

def hb.bang.needs(+s: hb.S, +cmd: String) -> IO(Bool):
  Bool.pick(IO(Bool), String.contains(cmd, "sudo"), IO.pure(Bool, True{}),
    IO.bind(S.mu.Out, Bool, S.mu.run(hb.cfg.shell(hb.cfg(s)), ["-ic", "alias -- " ++ hb.word.go(cmd, "")], "", 65536, 8000), o => IO.pure(Bool, hb.bang.needs.got(o))))

# the window's script: $1 the shell, $2 the command, $3 its output, $4 its
# exit, $5 the channel mugen waits on
def hb.term.script() -> String:
  "trap 'tmux wait-for -S \"$5\"; exit' HUP TERM\nprintf '\\a\\033[1m$ %s\\033[0m\\n' \"$2\"\n{ \"$1\" -ic \"$2\"; echo $? > \"$4.tmp\"; } 2>&1 | tee \"$3\"\nmv \"$4.tmp\" \"$4\" 2> /dev/null\ntrap - HUP TERM\ntmux wait-for -S \"$5\"\nprintf '\\n[exit %s] Enter goes back to mugen (this window closes by itself in 2 minutes). ' \"$(cat \"$4\" 2> /dev/null)\"\nread -r -t 120 _\n"

def hb.res.text(r: Result<&1, &1, U32 & String, String>) -> String:
  match r:
    case Done{t}:
      t
    case Fail{e}:
      ""

def hb.term.text(o: Result<&1, &1, U32 & String, String>, c: Result<&1, &1, U32 & String, String>) -> String:
  +out = Pp.pp.clean(hb.res.text(o))
  +n = String.length(out)
  +code = T.tx.trim(hb.res.text(c))
  Bool.pick(String, Nat.is_gt(n, 12000n), "[" ++ Nat.show(Nat.sub(n, 12000n)) ++ " characters cut]\n" ++ String.drop(out, Nat.sub(n, 12000n)), out)
    ++ "\n(" ++ Bool.pick(String, String.is_empty(code), "its window was closed", "exit " ++ code) ++ ", in a terminal of its own)"

# SO_PEERCRED identifies the attaching process, including clients that
# predate this fix. Read only for a password command, never log or send
# the environment. /proc files have size 0, so read up to a bound.
def hb.term.source(pid: U32) -> IO(Pe.pe.Term):
  match pid:
    case 0:
      do IO<Pe.pe.Term>:
        +pane : String <- S.mu.env("TMUX_PANE", "")
        return Bool.pick(Pe.pe.Term, Pe.pe.pane(pane), Pe.pe.Here{pane}, Pe.pe.Away{})
    case _:
      do IO<Pe.pe.Term>:
        r : Result<&1, &1, U32 & String, String> <- S.mu.pread_text("/proc/" ++ U32.show(pid) ++ "/environ", 0n, 262144)
        return Pe.pe.attached(String.split(hb.res.text(r), Chr{0}))

# The server hosting new-window is also the one that gets wait-for.
def hb.term.args(dest: Pe.pe.Term, args: List<String>) -> List<String>:
  match dest:
    case Pe.pe.There{sock, p}:
      "-S" <> sock <> args
    case _:
      args

def hb.term.wait(+inbox: Chan(E.ev.Ev), +dir: String, +id: String, +cmd: String, +dest: Pe.pe.Term) -> IO(Unit):
  +base = dir ++ "/run/term/" ++ id
  do IO<Unit>:
    w : S.mu.Out <- S.mu.run("tmux", hb.term.args(dest, ["wait-for", "mugen-term-" ++ id]), "", 4096, 86400000)
    o : Result<&1, &1, U32 & String, String> <- S.mu.read_file(base ++ ".out")
    c : Result<&1, &1, U32 & String, String> <- S.mu.read_file(base ++ ".code")
    u : Result<&1, &1, U32 & String, Unit> <- S.mu.unlink(dir ++ "/run/term.json")
    E.ev.send(inbox, E.ev.Ran{cmd, hb.term.text(o, c), True{}})

# the window a pane is in (new-window's -t takes a window, not a pane)
def hb.term.win(+dest: Pe.pe.Term, +pane: String) -> IO(String):
  do IO<String>:
    o : S.mu.Out <- S.mu.run("tmux", hb.term.args(dest, ["display-message", "-p", "-t", pane, "#{pane_id} #{session_id}:#{window_id}"]), "", 4096, 10000)
    +t : String = T.tx.trim(Cc.cc.out.text(o))
    return Bool.pick(String, String.starts_with(t, pane ++ " $") && String.contains(t, ":@"), String.drop(t, Nat.add(1n, String.length(pane))), "")

# where a pane is, as tmux names it: session:window (`tmux attach -t 0:2`)
def hb.term.at(dest: Pe.pe.Term, +pane: String) -> IO(String):
  IO.bind(S.mu.Out, String, S.mu.run("tmux", hb.term.args(dest, ["display-message", "-p", "-t", pane, "#{session_name}:#{window_index}"]), "", 4096, 10000), o => IO.pure(String, T.tx.trim(Cc.cc.out.text(o))))

# what mugen says as the window opens: where to type the password
def hb.term.say(+cmd: String, +w: String, +at: String) -> String:
  "!" ++ cmd ++ " asks for a password, so it runs in a tmux window of its own, beside mugen's: window " ++ at ++ " (" ++ w
    ++ "; from another terminal, `tmux attach -t " ++ at ++ "`). Type the password there, or on mugen-web opened over the tailnet: only sudo reads it, mugen never sees it. sudo gives up after 5 minutes without it. When it ends mugen reads what it printed and its exit, and says whether it worked. Enter in that window, once it ends, comes back here."

# 1 the window opened (tp its pane), else 0: nothing runs, the user is told
def hb.term.opened(k: Nat, +s: hb.S, +cmd: String, +dir: String, +id: String, +tp: String, +dest: Pe.pe.Term) -> IO(hb.S):
  match k:
    case 1n:
      do IO<hb.S>:
        +web : Bool = Pe.pe.publish(dest)
        r : Result<&1, &1, U32 & String, Unit> <- Bool.pick(IO(Result<&1, &1, U32 & String, Unit>), web,
          S.mu.save(dir ++ "/run/term.json", J.js.write(J.JObj{[J.JKv{"id", J.JStr{id}}, J.JKv{"cmd", J.JStr{cmd}}, J.JKv{"pane", J.JStr{tp}}]}) ++ "\n", 0),
          IO.pure(Result<&1, &1, U32 & String, Unit>, Done{Unit{}}))
        Unit <- hb.print(s, "you", "run", hb.bang.call(cmd))
        Unit <- IO.spawn(Unit, hb.term.wait(hb.inbox(s), dir, id, cmd, dest))
        +at : String <- hb.term.at(dest, tp)
        +w : String = "!" ++ hb.word.go(cmd, "")
        note : String = Bool.pick(String, web, hb.term.say(cmd, w, at), w ++ " opened tmux window " ++ at ++ " on the terminal that sent it. Enter the password only at the sudo prompt in that window, never in chat. After it finishes, press Enter there to return.")
        hb.tell.user(hb.with.term(hb.with.bang(s, True{}), w ++ " waits for your password in tmux window " ++ at), note)
    case _:
      hb.tell.user(s, "!" ++ cmd ++ " asks for a password, so it should run in a tmux window of its own, but tmux opened none (" ++ tp ++ "): nothing ran. Run it in another terminal.")

def hb.term.launch(+s: hb.S, +cmd: String, +dest: Pe.pe.Term, win: String) -> IO(hb.S):
  +dir = hb.dir(s)
  do IO<hb.S>:
    now : Nat <- S.mu.wall()
    +id : String = Nat.show(now)
    +base : String = dir ++ "/run/term/" ++ id
    m : Result<&1, &1, U32 & String, Unit> <- S.mu.mkdirs(dir ++ "/run/term")
    +home : String <- S.mu.env("HOME", "/")
    +cwd : String <- S.mu.env("PWD", home)
    o : S.mu.Out <- S.mu.run("tmux", hb.term.args(dest, ["new-window", "-a", "-t", win, "-P", "-F", "#{pane_id}", "-n", "!" ++ hb.word.go(cmd, ""), "-c", cwd,
      "sh", "-c", hb.term.script(), "sh", hb.cfg.shell(hb.cfg(s)), cmd, base ++ ".out", base ++ ".code", "mugen-term-" ++ id]), "", 4096, 10000)
    +tp : String = T.tx.trim(Cc.cc.out.text(o))
    hb.term.opened(Bool.pick(Nat, Pe.pe.pane(tp), 1n, 0n), s, cmd, dir, id, tp, dest)

def hb.term.pane(dest: Pe.pe.Term) -> String:
  match dest:
    case Pe.pe.Here{p}: p
    case Pe.pe.There{sock, p}: p
    case Pe.pe.Away{}: ""

def hb.term.open(+s: hb.S, +cmd: String, +pid: U32) -> IO(hb.S):
  do IO<hb.S>:
    +dest : Pe.pe.Term <- hb.term.source(pid)
    +pane : String = hb.term.pane(dest)
    +win : String <- Bool.pick(IO(String), String.is_empty(pane), IO.pure(String, ""), hb.term.win(dest, pane))
    Bool.pick(IO(hb.S), String.is_empty(win),
      hb.tell.user(s, "!" ++ cmd ++ " needs a password, but this screen has no reachable tmux pane. Nothing ran. Run it in another terminal, or attach to mugen inside tmux."),
      hb.term.launch(s, cmd, dest, win))

# Ordinary commands still run at the hub. Only interactive ones need
# the tmux belonging to this line's sender.
def hb.bang.where(needs: Bool, +s: hb.S, +cmd: String, +pid: U32) -> IO(hb.S):
  match needs:
    case False{}:
      do IO<hb.S>:
        Unit <- hb.print(s, "you", "run", hb.bang.call(cmd))
        Unit <- IO.spawn(Unit, hb.bang.run(hb.tools.env(s, "user"), hb.inbox(s), cmd))
        return hb.with.bang(s, True{})
    case True{}:
      hb.term.open(s, cmd, pid)

# 0 no command, 1 one runs already, 2 run it
def hb.bang.go(k: Nat, +s: hb.S, +cmd: String, +pid: U32) -> IO(hb.S):
  match k:
    case 0n:
      hb.tell.user(s, "! runs a shell command of yours: !ls")
    case 1n:
      hb.tell.user(s, "your command still runs: /stop ! cuts it (one in a window of its own: close the window)")
    case _:
      do IO<hb.S>:
        r : Result<&1, &1, U32 & String, Unit> <- S.mu.unlink(hb.ctl(s, "user") ++ ".stop")
        t : Bool <- hb.bang.needs(s, cmd)
        hb.bang.where(t, s, cmd, pid)

def hb.bang(+s: hb.S, +cmd: String, +pid: U32) -> IO(hb.S):
  hb.bang.go(Bool.pick(Nat, String.is_empty(cmd), 0n, Bool.pick(Nat, hb.bang.on(s), 1n, 2n)), s, cmd, pid)

# its end shown: on the screen, its block's result; else written (piped,
# the log's echo prints it)
def hb.ran.show(m: Maybe<&2, Chan(Sc.sc.In)>, +s: hb.S, +call: String, +out: String) -> IO(Unit):
  match m:
    case Some{+c}:
      do IO<Unit>:
        Unit <- Sc.sc.tell(c, Sc.sc.Put{"you", "tool", call})
        Sc.sc.tell(c, Sc.sc.Put{"you", "echo", out})
    case None{}:
      Bool.pick(IO(Unit), hb.tty(s), IO.print(out), IO.pure(Unit, Unit{}))

# one from a terminal of its own (t) taken, as a message is: a turn starts
# for it, or the running one gets it
def hb.ran.take(t: Bool, +p: hb.P) -> IO(hb.S):
  match t:
    case True{}:
      hb.take(hb.p.s(p), hb.p.msg(p))
    case False{}:
      IO.pure(hb.S, hb.p.s(p))

# its end: shown, logged as the user's
def hb.ran(+s: hb.S, +cmd: String, +out: String, t: Bool) -> IO(hb.S):
  do IO<hb.S>:
    Unit <- hb.ran.show(hb.scr(s), s, hb.bang.call(cmd), out)
    p : hb.P <- hb.push(hb.with.term(hb.with.bang(s, False{}), ""), "user", "!" ++ cmd ++ "\n" ++ out)
    hb.ran.take(t, p)

# /stop: 0 as it was, 1 the user's command stopped (all that runs, or `/stop
# !`), 2 none of theirs runs, 3 it and the rest stopped
def hb.stop.k(+s: hb.S, +rest: String) -> Nat:
  +b = hb.bang.on(s)
  +idle = List.is_empty(&2, String, hb.running(s))
  Bool.pick(Nat, String.eq(rest, "!"), Bool.pick(Nat, b, 1n, 2n),
    Bool.pick(Nat, Bool.and(b, String.is_empty(rest)), Bool.pick(Nat, idle, 1n, 3n), 0n))

def hb.stop.cmd(k: Nat, +s: hb.S, +rest: String) -> IO(hb.S):
  match k:
    case 0n:
      hb.stop(s, rest)
    case 1n:
      IO.bind(Unit, hb.S, hb.kill(hb.ctl(s, "user")), u => hb.tell.user(s, "your command is stopped"))
    case 2n:
      hb.tell.user(s, "no command of yours runs")
    case _:
      IO.bind(Unit, hb.S, hb.kill(hb.ctl(s, "user")), u => hb.stop(s, rest))

# /login ------------------------------------------------------------------------------
#
# /login signs Claude Code in again, to switch accounts: `claude auth login`
# (no API key in its environment, as `mugen login` runs it), in the
# background. Its link is shown (on the full screen, copied too); the
# account signed in there takes the place of the one in now, from the
# chat's next call (each call is a `claude -p` of its own). A code the page
# shows comes back as `/login CODE`, a line of the sign-in's stdin.
# run/login/ID holds a sign-in: in, its stdin (a FIFO opened both ways, so
# it never ends, and a code written to it is a line it reads), out, pid (its
# group's leader and start time, in run/groups too, so it goes with mugen)
# and, once it ended, code (its exit status); run/login/now names the
# newest. A /login ends any sign-in before it.

# a sign-in's last line, its link's escapes, the blank lines and the
# prompt for a code before it ("Paste code here if prompted > Login failed:
# That code wasn't accepted. ...") out ($w)
def hb.login.tail() -> String:
  "sed -e 's/\\x1b]8;;[^\\x07]*\\x07//g' -e 's/\\x1b\\[[0-9;?]*[A-Za-z]//g' \"$w/out\" 2> /dev/null | tr -d '\\r' | grep -v '^[[:space:]]*$' | tail -1 | sed 's/^.*if prompted > *//'\n"

# started: $0 run/login, $1 ID, $2 Claude Code's program, $3 run/groups.
# Prints its link (once out, 15 s at most; an empty line if none), then
# its last lines
def hb.login.start() -> String:
  "d=$0 i=$1 p=$2 g=$3\nmkdir -p \"$d\" || exit 1\nfor x in \"$d\"/*/; do\n  [ -d \"$x\" ] || continue\n  read -r q t < \"$x/pid\" 2> /dev/null && [ -n \"$q\" ] && [ \"$(cut -d' ' -f22 /proc/$q/stat 2> /dev/null)\" = \"$t\" ] && kill -TERM -\"$q\" 2> /dev/null\n  rm -rf \"$x\"\ndone\nw=\"$d/$i\"\nmkdir -p \"$w\" && mkfifo \"$w/in\" || exit 1\necho \"$i\" > \"$d/now\"\nset -m\n( env -u ANTHROPIC_API_KEY -u ANTHROPIC_AUTH_TOKEN \"$p\" auth login 0<> \"$w/in\" > \"$w/out\" 2>&1; echo $? > \"$w/code\" ) < /dev/null > /dev/null 2>&1 &\necho \"$! $(cut -d' ' -f22 /proc/$!/stat 2> /dev/null)\" > \"$w/pid\"\ncat \"$w/pid\" >> \"$g\"\nset +m\nn=0\nwhile [ $n -lt 150 ] && [ ! -s \"$w/code\" ] && ! grep -q 'https://' \"$w/out\" 2> /dev/null; do sleep 0.1; n=$((n+1)); done\nsleep 0.3\nu=$(grep -o 'https://[^[:space:][:cntrl:]]*' \"$w/out\" 2> /dev/null | head -1)\necho \"$u\"\n" ++ hb.login.tail()

# its end waited for: $0 run/login, $1 ID. Prints its exit status (late: it
# waited half an hour and was ended; gone: a later /login ended it), then
# its last lines
def hb.login.wait() -> String:
  "d=$0 i=$1 w=\"$0/$1\" n=0\nwhile [ -d \"$w\" ] && [ ! -s \"$w/code\" ] && [ $n -lt 9000 ]; do sleep 0.2; n=$((n+1)); done\n[ -d \"$w\" ] || { echo gone; exit 0; }\nif [ -s \"$w/code\" ]; then cat \"$w/code\"; else read -r q t < \"$w/pid\"; kill -TERM -\"$q\" 2> /dev/null; echo late; fi\n" ++ hb.login.tail() ++ "rm -rf \"$w\"\n[ \"$(cat \"$d/now\" 2> /dev/null)\" = \"$i\" ] && rm -f \"$d/now\"\nexit 0\n"

# a code to the newest sign-in, if it still waits: $0 run/login, $1 the
# code. Prints sent, or none
def hb.login.put() -> String:
  "d=$0 i=$(cat \"$0/now\" 2> /dev/null) q=\nw=\"$d/$i\"\n[ -n \"$i\" ] && read -r q t < \"$w/pid\" 2> /dev/null\nif [ -n \"$q\" ] && [ -p \"$w/in\" ] && [ ! -s \"$w/code\" ] && kill -0 \"$q\" 2> /dev/null; then printf '%s\\n' \"$1\" 1<> \"$w/in\" && echo sent; else echo none; fi\n"

def hb.login.text(o: S.mu.Out) -> String:
  match o:
    case S.mu.Out{st, out, err}:
      out

def hb.login.line(+out: String, +n: Nat) -> String:
  Maybe.default(&2, String, List.get(&2, String, L.tl.split.lines(out), n), "")

# its last lines, as one (": ..."; "" none)
def hb.login.said(+out: String) -> String:
  +t = T.tx.trim(T.tx.join(List.drop(&2, String, L.tl.split.lines(out), 1n), " "))
  Bool.pick(String, String.is_empty(t), "", ": " ++ t)

def hb.login.status(+inbox: Chan(E.ev.Ev), +prog: String, +out: String) -> IO(Unit):
  do IO<Unit>:
    st : S.mu.Out <- S.mu.run("env", ["-u", "ANTHROPIC_API_KEY", "-u", "ANTHROPIC_AUTH_TOKEN", prog, "auth", "status", "--json"], "", 65536, 60000)
    E.ev.send(inbox, E.ev.Login{1, out, hb.login.text(st)})

# a sign-in's thread: started, its link told the hub; then its end waited
# for, and told with who is signed in then (unless a later /login ended it)
def hb.login.run(+inbox: Chan(E.ev.Ev), +dir: String, +prog: String, +groups: String, +id: String) -> IO(Unit):
  do IO<Unit>:
    a : S.mu.Out <- S.mu.run("bash", ["-c", hb.login.start(), dir, id, prog, groups], "", 65536, 30000)
    Unit <- E.ev.send(inbox, E.ev.Login{0, hb.login.text(a), ""})
    b : S.mu.Out <- S.mu.run("bash", ["-c", hb.login.wait(), dir, id], "", 65536, 1900000)
    +out : String = hb.login.text(b)
    Bool.pick(IO(Unit), String.starts_with(out, "gone"), IO.pure(Unit, Unit{}), hb.login.status(inbox, prog, out))

def hb.login.prog(+s: hb.S) -> String:
  Cc.cc.cfg.prog(A.ap.cfg.cc(hb.cfg.api(hb.cfg(s))))

def hb.login.begin(+s: hb.S) -> IO(hb.S):
  do IO<hb.S>:
    now : Nat <- IO.now()
    Unit <- IO.spawn(Unit, hb.login.run(hb.inbox(s), hb.dir(s) ++ "/run/login", hb.login.prog(s), hb.dir(s) ++ "/run/groups", Nat.show(now)))
    hb.tell.user(s, "signing Claude Code in again (claude auth login): its link comes in a moment")

def hb.login.code.got(+s: hb.S, o: S.mu.Out) -> IO(hb.S):
  Bool.pick(IO(hb.S), String.starts_with(hb.login.text(o), "sent"), hb.tell.user(s, "the code went to Claude Code's sign-in: how it went comes in a moment"),
    hb.tell.user(s, "no sign-in waits for a code: /login starts one"))

def hb.login.code(+s: hb.S, +code: String) -> IO(hb.S):
  IO.bind(S.mu.Out, hb.S, S.mu.run("bash", ["-c", hb.login.put(), hb.dir(s) ++ "/run/login", code], "", 4096, 10000), o => hb.login.code.got(s, o))

# /login alone signs Claude Code in (unless on Gemini, where agy owns its
# own sign-in; `/login claude` still signs Claude Code in); `/login CODE`
# gives Claude Code's sign-in the page's code.
def hb.login.start.on(gem: Bool, +s: hb.S) -> IO(hb.S):
  match gem:
    case True{}:
      hb.tell.user(s, "Gemini uses agy's own sign-in: run `agy` in another terminal (use /logout inside agy to switch accounts); `/login claude` signs Claude Code in")
    case False{}:
      hb.login.begin(s)

def hb.login(+s: hb.S, +rest: String) -> IO(hb.S):
  Bool.pick(IO(hb.S), String.is_empty(rest), hb.login.start.on(hb.on.gem(s), s),
    Bool.pick(IO(hb.S), String.eq(rest, "claude"), hb.login.begin(s), hb.login.code(s, rest)))

# the link copied, on the full screen (what sc.clip says: "" nowhere, or
# only into tmux's buffer under a terminal that drops OSC 52: sc.clip.took)
def hb.login.took(+out: String) -> String:
  Bool.pick(String, Sc.sc.clip.took(out), out, "")

def hb.login.clip(m: Maybe<&2, Chan(Sc.sc.In)>, +url: String) -> IO(String):
  match m:
    case Some{c}:
      IO.bind(S.mu.Out, String, S.mu.run("sh", ["-c", Sc.sc.clip()], url, 4096, 5000), o => IO.pure(String, hb.login.took(hb.login.text(o))))
    case None{}:
      IO.pure(String, "")

# the link's text: who is signed in now, the link, what to do with it
def hb.login.msg(+s: hb.S, +url: String, +clip: String) -> String:
  +now = Bool.pick(String, hb.on.cc(s), "Signed in now: " ++ hb.cfg.acct(hb.cfg(s)) ++ ".", "This chat runs on an API key (--api); the sign-in is Claude Code's, for mugen without --api.")
  "Switching Claude Code's account. " ++ now ++ "\nOpen this link and sign in with the account you want" ++ Bool.pick(String, String.is_empty(clip), "", " (it is copied too)") ++ ":\n" ++ url
    ++ "\nIf the page then shows a code, paste it here as /login CODE. The account you sign in with takes the place of the one in now, from the chat's next call."

# shown whole: on the screen, mugen's word (wrapped); else printed
def hb.login.show.on(m: Maybe<&2, Chan(Sc.sc.In)>, +text: String) -> IO(Unit):
  match m:
    case Some{+c}:
      Sc.sc.tell(c, Sc.sc.Put{"", "say", text})
    case None{}:
      IO.print(text)

def hb.login.show(+s: hb.S, +url: String) -> IO(hb.S):
  do IO<hb.S>:
    clip : String <- hb.login.clip(hb.scr(s), url)
    Unit <- hb.login.show.on(hb.scr(s), hb.login.msg(s, url, clip))
    return s

def hb.login.link(+s: hb.S, +out: String) -> IO(hb.S):
  +url = hb.login.line(out, 0n)
  Bool.pick(IO(hb.S), String.is_empty(url), hb.tell.user(s, "Claude Code's sign-in shows no link" ++ hb.login.said(out)), hb.login.show(s, url))

# Signed in at a usage limit: the turn that stopped at it goes on at once
# with the new account, told so, if the chat has had nothing since (its last
# message the limit's note) and nothing runs or waits, as when the limit
# resets (hb.limit.over; that wake finds the chat moved on and does
# nothing). Whether the new account's limit is reached is known only by a
# call: if it is, Claude Code answers the call with the limit before the
# model reads anything, and mugen waits again (hb.failed), now till that
# account's reset. So the model reads this only when it can go on.
def hb.login.say(+acct: String) -> String:
  "(mugen, not the user) The user signed in to another account (" ++ acct ++ "), whose usage limit isn't reached yet: go on with what you were doing."

def hb.login.go(go: Bool, +s: hb.S, +acct: String) -> IO(hb.S):
  match go:
    case True{}:
      do IO<hb.S>:
        +p : hb.P <- hb.push(s, "user", hb.login.say(acct))
        return hb.queue(hb.p.s(p), hb.p.msg(p))
    case False{}:
      IO.pure(hb.S, s)

def hb.login.resume(+s: hb.S, +acct: String) -> IO(hb.S):
  do IO<hb.S>:
    +n : U32 = M.me.count(hb.mem(s))
    m : Maybe<&2, St.st.Root> <- St.st.message(hb.dir(s), Bool.pick(U32, U32.is_eq(n, 0), 0, (n - 1 : U32)))
    +go : Bool = Bool.and(Bool.and(hb.is.idle(hb.turn(s)), List.is_empty(&2, hb.Msg, hb.wait(s))), Bool.and(Bool.not(U32.is_eq(n, 0)), hb.limit.noted(m)))
    hb.login.go(go, s, acct)

# signed in: the account mugen says it runs on (/status) is the new one,
# where the chat runs on Claude Code; the limits the last call said
# (run/limits.json) were the old account's, so they go (the next call says
# the new one's), and a turn stopped at a limit goes on
def hb.login.to(+s: hb.S, +acct: String, +told: String) -> IO(hb.S):
  do IO<hb.S>:
    +s2 : hb.S <- hb.tell.user(hb.with.cfg(s, hb.cfg.with.acct(hb.cfg(s), acct)), told)
    r : Result<&1, &1, U32 & String, Unit> <- S.mu.unlink(hb.dir(s2) ++ "/run/limits.json")
    hb.login.resume(s2, acct)

def hb.login.as(on: Bool, +s: hb.S, +acct: String) -> IO(hb.S):
  match on:
    case True{}:
      hb.login.to(s, acct, "signed in: " ++ acct ++ ". The chat's next call goes with it")
    case False{}:
      hb.tell.user(s, "Claude Code is signed in: " ++ acct ++ ". This chat goes on with its API key (--api)")

def hb.login.in(+s: hb.S, +status: String) -> IO(hb.S):
  Bool.pick(IO(hb.S), Nat.is_eq(Cc.cc.signed(status), 2n), hb.login.as(hb.on.cc(s), s, Cc.cc.acct(Maybe.default(&2, J.Json, J.js.read(status), J.JNull{}))),
    hb.tell.user(s, "the sign-in ended, but Claude Code says it is not signed in: /login tries again"))

def hb.login.end(+s: hb.S, +out: String, +status: String) -> IO(hb.S):
  +v = hb.login.line(out, 0n)
  Bool.pick(IO(hb.S), String.eq(v, "0"), hb.login.in(s, status),
    Bool.pick(IO(hb.S), String.eq(v, "late"), hb.tell.user(s, "the sign-in waited half an hour for you and was ended; nothing changed. /login starts another"),
      hb.tell.user(s, "the sign-in failed" ++ hb.login.said(out) ++ Bool.pick(String, String.ends_with(T.tx.trim(out), "."), " ", ". ") ++ "Nothing changed; /login tries again")))

# signed in outside the chat while the turn waits at a limit (hb.limit.look):
# as /login's sign-in, if the chat has had nothing since (a later limit has
# a watch of its own)
def hb.login.seen(+s: hb.S, +at: U32, +status: String) -> IO(hb.S):
  +acct = hb.limit.acct(status)
  +still = Bool.and(Bool.and(U32.is_eq(M.me.count(hb.mem(s)), at), Bool.and(hb.on.cc(s), Bool.not(hb.on.ext(s)))), Bool.not(String.is_empty(acct)))
  Bool.pick(IO(hb.S), still, hb.login.to(s, acct, "signed in outside the chat (mugen login): " ++ acct ++ ". The chat's next call goes with it"), IO.pure(hb.S, s))

# what a sign-in's thread said (Ev.bend ev.Login)
def hb.login.got(+k: U32, +s: hb.S, +out: String, +status: String) -> IO(hb.S):
  Bool.pick(IO(hb.S), U32.is_eq(k, 0), hb.login.link(s, out), hb.login.end(s, out, status))

# /ana TASK: ana, your own model, works on the task in this directory, as a `!`
# command of yours would: `ana-mugen` (ana's flake) runs her loop, her calls run
# there for real, and her session comes back as the command's output. `/stop !`
# cuts it. The task as one word for sh: '...', each ' as '\''
def hb.ana.q(s: String, acc: String) -> String:
  match s:
    case SNil{}:
      String.reverse(acc)
    case SCon{Chr{39}, t}:
      hb.ana.q(t, "''\\'" ++ acc)
    case SCon{c, t}:
      hb.ana.q(t, SCon{c, acc})

def hb.ana.cmd(+task: String) -> String:
  "ana-mugen -- '" ++ hb.ana.q(task, "") ++ "'"

def hb.fresh.said(+name: String, +model: String, +task: String) -> String:
  "The user started " ++ name ++ ", a fresh agent (/fresh)" ++ Bool.pick(String, String.is_empty(model), "", " on " ++ model) ++ ": it sees nothing of this chat, only its task, which is:\n\n" ++ task

# what /fresh says when it has no task ("" it has one): none, or a model alone
def hb.fresh.none(+rest: String) -> String:
  +w = hb.word.go(rest, "")
  +alone = Bool.and(hb.has(Em.em.ids(), w), String.is_empty(T.tx.trim(String.drop(rest, String.length(w)))))
  Bool.pick(String, String.is_empty(rest), "/fresh needs one: /fresh <task>.", Bool.pick(String, alone, "/fresh needs one: /fresh " ++ w ++ " <task>.", ""))

# /fresh TASK: a fresh agent (spawn's `fresh`) on the user's own words, at
# once; the chat notes it, and its report comes as any agent's does, a
# message of its own that starts mugen's turn. /fresh MODEL TASK: on that
# model of /model's list (fable-5.2), when a task follows it
def hb.fresh.cmd(+s: hb.S, +rest: String) -> IO(hb.S):
  +w = hb.word.go(rest, "")
  +after = T.tx.trim(String.drop(rest, String.length(w)))
  +on = Bool.and(hb.has(Em.em.ids(), w), Bool.not(String.is_empty(after)))
  +model = Bool.pick(String, on, w, "")
  +task = Bool.pick(String, on, after, rest)
  do IO<hb.S>:
    p : hb.P <- hb.agent.start(s, task, "", model, True{})
    +s2 : hb.S = hb.p.s(p)
    hb.note(s2, hb.fresh.said(hb.last.name(hb.agents(s2), ""), model, task))

# /meta's words checked (ok): its agent started, fresh (step 1's or step
# 2's), its run kept, the chat's note; else why not, told the user
def hb.meta.go(ok: Bool, +s: hb.S, +a: Mt.mt.Ask, +why: String) -> IO(hb.S):
  match ok:
    case False{}:
      hb.tell.user(s, why)
    case True{}:
      do IO<hb.S>:
        p : hb.P <- hb.agent.start(s, Mt.mt.task(a), "", Mt.mt.ask.model(a), True{})
        +s2 : hb.S = hb.p.s(p)
        +name : String = hb.last.name(hb.agents(s2), "")
        Unit <- hb.meta.save(s2, name, Mt.mt.rec.of(a))
        hb.note(s2, Mt.mt.started(name, a))

# /meta [laws|build] [MODEL] PATH [AIMS]: Metamorphism Design (Meta.bend).
# PATH is from home (~), as it is (/...), or from the directory mugen
# started in. Step 1 needs PATH there and PATH-laws not; the build alone, a
# laws' dir with its LAWS.bend.
def hb.meta.cmd(+s: hb.S, +rest: String) -> IO(hb.S):
  +home = hb.cfg.home(hb.cfg(s))
  do IO<hb.S>:
    +cwd : String <- S.mu.env("PWD", home)
    +a : Mt.mt.Ask = Mt.mt.parse(Em.em.ids(), home, cwd, rest)
    p : Result<&1, &1, U32 & String, Nat> <- S.mu.size(Mt.mt.ask.path(a))
    l : Result<&1, &1, U32 & String, Nat> <- S.mu.size(Mt.mt.ask.laws(a))
    b : Result<&1, &1, U32 & String, Nat> <- S.mu.size(Mt.mt.ask.laws(a) ++ "/LAWS.bend")
    +why : String = Mt.mt.ask.why(a, hb.meta.there(p), hb.meta.there(l), hb.meta.there(b))
    hb.meta.go(String.is_empty(why), s, a, why)

def hb.cmd(k: Nat, +s: hb.S, +t: String, +w: String, +rest: String, +id: Nat, +pid: U32) -> IO(hb.S):
  match k:
    case 0n:
      Bool.pick(IO(hb.S), String.is_empty(t), Bool.pick(IO(hb.S), hb.busy(hb.turn(s)), hb.stop(s, "turn"), IO.pure(hb.S, s)), hb.said.user(s, t, id))
    case 1n:
      do IO<hb.S>:
        Unit <- hb.help.on(hb.scr(s), Hl.hl.page(rest))
        Unit <- hb.said.pub(s, "help", Hl.hl.page(rest))
        return s
    case 2n:
      IO.bind(hb.S, hb.S, hb.release(s), s2 => IO.pure(hb.S, hb.with.quit(s2)))
    case 3n:
      hb.stop.cmd(hb.stop.k(s, rest), s, rest)
    case 4n:
      IO.bind(hb.S, hb.S, hb.set.goal(s, None{}), s2 => hb.note(s2, "Goal halted by the user."))
    case 5n:
      Bool.pick(IO(hb.S), hb.goal.off(rest), IO.bind(hb.S, hb.S, hb.set.goal(s, None{}), s2 => hb.note(s2, "Goal halted by the user.")),
        Bool.pick(IO(hb.S), String.is_empty(rest), hb.tell.user(s, "/goal needs one: /goal <message>."),
          IO.bind(hb.S, hb.S, hb.set.goal(s, Some{rest}), s2 => hb.said(s2, t))))
    case 6n:
      Bool.pick(IO(hb.S), String.is_empty(rest), hb.model.prompt(s, id), hb.set.pick(s, hb.with.model(hb.pick(s), rest)))
    case 7n:
      +mod = hb.pick.model(hb.pick(s))
      +es = Em.em.efforts.for(mod)
      +e = Bool.pick(String, String.eq(rest, "next"), Em.em.next.for(mod, A.ap.pick.effort(hb.pick(s))), rest)
      +who = Bool.pick(String, hb.on.gem(s), " on " ++ mod, "")
      Bool.pick(IO(hb.S), String.is_empty(rest), hb.tell.user(s, "the chat's effort is " ++ A.ap.pick.effort(hb.pick(s)) ++ " (/effort " ++ T.tx.join(es, "|") ++ " or /effort next)"),
        Bool.pick(IO(hb.S), hb.has(es, e), hb.set.pick(s, hb.with.effort(hb.pick(s), e)),
          hb.tell.user(s, "/effort" ++ who ++ " takes one of " ++ T.tx.join(es, ", ") ++ " (or next)")))
    case 8n:
      hb.status.show(s)
    case 10n:
      do IO<hb.S>:
        Unit <- X.ex.export(hb.dir(s), M.me.count(hb.mem(s)), "mugen-memory.json")
        hb.tell.user(s, "the memory is in ./mugen-memory.json")
    case 11n:
      do IO<hb.S>:
        w : hb.When <- hb.when()
        tz : U32 <- S.mu.tzoff(hb.when.now(w))
        Unit <- X.ex.tree(hb.dir(s), M.me.count(hb.mem(s)), V.vw.parts(M.me.view(hb.mem(s))), hb.view.texts(V.vw.parts(M.me.view(hb.mem(s))), M.me.nodes(hb.mem(s))), tz, hb.dir(s) ++ "/tree.html")
        hb.tell.user(s, "the memory tree: file://" ++ hb.dir(s) ++ "/tree.html")
    case 12n:
      hb.tell.user(hb.with.mode(s, 1), "plan mode: mugen reads and proposes a plan; it runs no shell, writes and edits nothing, and starts no agents. /auto lets it act.")
    case 13n:
      hb.tell.user(hb.with.mode(s, 0), "auto mode: mugen runs its tools as it needs them. /plan to plan first.")
    case 14n:
      IO.bind(hb.S, hb.S, hb.release(s), s2 => hb.now(s2))
    case 15n:
      hb.back(s,id)
    case 16n:
      hb.bang(s, T.tx.trim(String.drop(t, 1n)), pid)
    case 17n:
      hb.login(s, rest)
    case 18n:
      do IO<hb.S>:
        r : Result<&1, &1, U32 & String, Unit> <- S.mu.save(hb.dir(s) ++ "/run/restart", "", 0)
        +s2 : hb.S <- hb.release(s)
        Unit <- hb.say(s2, "mugen restarts: the mugen the system has now starts in its place")
        return hb.with.quit(s2)
    case 19n:
      Bool.pick(IO(hb.S), String.is_empty(rest), hb.tell.user(s, "/ana needs one: /ana <task>."), hb.bang(s, hb.ana.cmd(rest), pid))
    case 20n:
      hb.tell.user(s, "mugen " ++ hb.cfg.version(hb.cfg(s)))
    case 21n:
      +sp = Bool.pick(String, String.eq(rest, "next"), Em.em.speed.next(A.ap.pick.speed(hb.pick(s))), rest)
      Bool.pick(IO(hb.S), hb.on.gem(s), hb.tell.user(s, "Gemini has no fast mode (slow/fast is Claude's); /effort sets how long it thinks"),
        Bool.pick(IO(hb.S), String.is_empty(rest), hb.tell.user(s, "the chat's speed is " ++ A.ap.pick.speed(hb.pick(s)) ++ " (/speed slow, /speed fast, /speed next or Shift-Tab)"),
          Bool.pick(IO(hb.S), hb.has(Em.em.speeds(), sp), hb.set.pick(s, hb.with.speed(hb.pick(s), sp)),
            hb.tell.user(s, "/speed takes one of " ++ T.tx.join(Em.em.speeds(), ", ") ++ " (or next)"))))
    case 22n:
      hb.rd.cmd(s, rest)
    case 23n:
      +none = hb.fresh.none(rest)
      Bool.pick(IO(hb.S), Bool.not(String.is_empty(none)), hb.tell.user(s, none), hb.fresh.cmd(s, rest))
    case 24n:
      do IO<hb.S>:
        text : String <- Us.us.report(hb.dir(s) ++ "/run", Us.us.span(rest))
        Unit <- hb.info(s, text)
        return s
    case 25n:
      hb.meta.cmd(s, rest)
    case 26n:
      hb.said.user(s, hb.yes.text(rest), id)
    case 27n:
      Bool.pick(IO(hb.S), String.is_empty(rest), hb.comp.prompt(s, id), hb.set.compactor(s, rest))
    case 28n:
      hb.relay.cmd(s, rest)
    case 29n:
      hb.thoughts.cmd(s, rest)
    case _:
      hb.tell.user(s, w ++ " is no command; nothing was sent. /help lists the commands.")

def hb.line.plain(+s: hb.S, +t: String, +id: Nat, +pid: U32) -> IO(hb.S):
  +w = hb.word.go(t, "")
  hb.cmd(Bool.pick(Nat, String.starts_with(t, "!"), 16n, hb.cmd.code(w)), hb.with.due(s, True{}), t, w, T.tx.trim(String.drop(t, String.length(w))), id, pid)

def hb.line.picked(m: Maybe<&2, String>, +s: hb.S, +t: String, +peer: Nat, +pid: U32) -> IO(hb.S):
  match m:
    case Some{+id}:
      hb.set.pick(hb.with.due(s, True{}), hb.with.model(hb.pick(s), id))
    case None{}:
      Bool.pick(IO(hb.S), Bool.or(String.eq(t, "q"), String.eq(t, "cancel")), hb.tell.user(hb.with.due(s, True{}), "model kept: " ++ hb.pick.label(hb.pick(s))), hb.line.plain(s, t, peer, pid))

def hb.line.comp.picked(m: Maybe<&2, String>, +s: hb.S, +t: String, +peer: Nat, +pid: U32) -> IO(hb.S):
  match m:
    case Some{+id}:
      hb.set.compactor(hb.with.due(s, True{}), id)
    case None{}:
      Bool.pick(IO(hb.S), Bool.or(String.eq(t, "q"), String.eq(t, "cancel")), hb.tell.user(hb.with.due(s, True{}), "summaries kept: " ++ hb.pick.label(hb.compactor(s))), hb.line.plain(s, t, peer, pid))

def hb.line.ask(k: Nat, +s: hb.S, +t: String, +id: Nat, +pid: U32) -> IO(hb.S):
  match k:
    case 1n:
      hb.line.picked(Em.em.model.at(t), hb.with.pick.ask(s, 0n), t, id, pid)
    case 2n:
      hb.line.comp.picked(Em.em.compactor.at(t), hb.with.pick.ask(s, 0n), t, id, pid)
    case _:
      hb.line.plain(s, t, id, pid)

# a line the user typed (a prompt is due once the hub is idle again)
def hb.line(+s: hb.S, +text: String, +id: Nat, +pid: U32) -> IO(hb.S):
  +t = T.tx.trim(text)
  +ask = hb.ui.pick(hb.ui(s))
  +k = Bool.pick(Nat, Nat.is_eq(ask, Nat.mul(id, 2n)), 1n, Bool.pick(Nat, Nat.is_eq(ask, Nat.add(Nat.mul(id, 2n), 1n)), 2n, 0n))
  hb.line.ask(k, s, t, id, pid)

# Events ------------------------------------------------------------------------------

# the turn's tool call logged, then the messages held, which it reads after
# that tool
def hb.entry.then(+s: hb.S, +kind: String) -> IO(hb.S):
  Bool.pick(IO(hb.S), Bool.and(String.eq(kind, "tool"), Nat.is_eq(hb.turn.k(hb.turn(s)), 2n)), hb.release(s), IO.pure(hb.S, hb.late.heard(s, kind)))

# Restrictions -------------------------------------------------------------------------
#
# A restriction of an answer's (Restrict.bend: a refusal, a safety filter's
# block, an answer stopped midway by safeguards, one cut off by length), as
# a call tells it (kind "restricted", its JSON) where it came: noted in the
# chat it came in (a note, Restrict.bend rx.line: the kind, the vendor and
# model, where, the vendor's code, the request), an agent's in its own
# chat and in mugen's too, so mugen can tell the user what was refused;
# and kept whole, the vendor's own words too (never in the chat, which
# every later call reads), in docs/restricted.jsonl, a JSON line each: whose
# chat ("" mugen's), the note's place in it (`at`), when, and the
# restriction's fields. mugen-app shows it there. The words are shown on
# the screen only.

def hb.rx.file(+s: hb.S) -> String:
  hb.dir(s) ++ "/docs/restricted.jsonl"

def hb.rx.kvs(j: J.Json) -> List<&2, J.JKv>:
  match j:
    case J.JObj{kvs}:
      kvs
    case _:
      []

def hb.rx.keep(+s: hb.S, +who: String, +at: U32, r: Rx.rx.R) -> IO(Unit):
  do IO<Unit>:
    now : Nat <- S.mu.wall()
    hb.pub.line(hb.rx.file(s), J.JObj{List.append(&2, J.JKv, [J.JKv{"who", J.JStr{who}}, J.JKv{"at", J.js.u32(at)}, J.JKv{"date", J.JStr{C.ck.iso(now)}}],
      hb.rx.kvs(Rx.rx.json(r)))})

# its note in mugen's chat, kept
def hb.rx.main(+s: hb.S, +r: Rx.rx.R) -> IO(hb.S):
  +line = Rx.rx.line(r)
  do IO<hb.S>:
    +p : hb.P <- hb.push(s, "note", line)
    Unit <- hb.rx.keep(hb.p.s(p), "", hb.msg.id(hb.p.msg(p)), r)
    return hb.p.s(p)

# an agent's: in its chat (its next line), then in mugen's
def hb.rx.agent(m: Maybe<&2, hb.Ag>, +s: hb.S, +who: String, +r: Rx.rx.R) -> IO(hb.S):
  match m:
    case Some{+a}:
      do IO<hb.S>:
        +k : U32 = hb.ag.n(a)
        +s2 : hb.S <- hb.alog(s, a, "note", Rx.rx.line(r))
        Unit <- hb.rx.keep(s2, who, k, r)
        hb.rx.main(s2, r)
    case None{}:
      hb.rx.main(s, r)

def hb.rx.said(+s: hb.S, +who: String, +r: Rx.rx.R) -> IO(Unit):
  +w = Rx.rx.reason(r)
  Bool.pick(IO(Unit), String.is_empty(w), IO.pure(Unit, Unit{}), hb.print(s, who, "note", "(on this screen only) " ++ Rx.rx.vendor.label(Rx.rx.vendor(r)) ++ "'s words: " ++ w))

def hb.rx.on(m: Maybe<&2, Rx.rx.R>, +s: hb.S, +who: String) -> IO(hb.S):
  match m:
    case Some{+r0}:
      +r = Rx.rx.with.place(r0, Rx.rx.place.of(who, Rx.rx.place(r0)))
      do IO<hb.S>:
        +s2 : hb.S <- Bool.pick(IO(hb.S), String.is_empty(who), hb.rx.main(s, r), hb.rx.agent(hb.ag.find(hb.agents(s), who), s, who, r))
        Unit <- hb.rx.said(s2, who, r)
        return s2
    case None{}:
      IO.pure(hb.S, s)

def hb.rx(+s: hb.S, +who: String, +text: String) -> IO(hb.S):
  hb.rx.on(Rx.rx.read(text), s, who)

def hb.entry(+s: hb.S, +who: String, +kind: String, +text: String) -> IO(hb.S):
  Bool.pick(IO(hb.S), String.eq(kind, "user"), IO.pure(hb.S, s),
   Bool.pick(IO(hb.S), String.eq(kind, "restricted"), hb.rx(s, who, text),
    Bool.pick(IO(hb.S), String.is_empty(who), IO.bind(hb.P, hb.S, hb.push(s, kind, text), p => hb.entry.then(hb.p.s(p), kind)),
      hb.alog.by(s, hb.ag.find(hb.agents(s), who), kind, text))))

def hb.is.call(t: hb.T) -> Bool:
  match t:
    case hb.Call{c, wire}:
      True{}
    case _:
      False{}

def hb.is.check(t: hb.T, +goal: String) -> Bool:
  match t:
    case hb.Check{+g}:
      String.eq(g, goal)
    case _:
      False{}

def hb.older.put(keep: Bool, +k: String, +t: String, +at: Nat, acc: List<&2, Sc.sc.OldM>) -> List<&2, Sc.sc.OldM>:
  match keep:
    case True{}:
      Sc.sc.OldM{k, t, at} <> acc
    case False{}:
      acc

# M-Up past the full screen's oldest answer (E.ev.Older): the log read back
# from message before-1 to the answer before it and the message that
# answer's turn began with; the user's messages, mugen's answers and the
# agents' reports met on the way go to the screen (Sc.sc.Old, the oldest
# first, with the message reading stopped at), at most 4000 read a time
def hb.older.keep(+k: String) -> Bool:
  Bool.or(String.eq(k, "user"), Bool.or(String.eq(k, "mugen"), String.eq(k, "work")))

def hb.older.text(m: Maybe<&2, St.st.Root>) -> String:
  match m:
    case Some{r}:
      St.st.root.text(r)
    case None{}:
      ""

def hb.older.date(m: Maybe<&2, St.st.Root>) -> String:
  match m:
    case Some{r}:
      St.st.root.date(r)
    case None{}:
      ""

# (want: the answers still to pass; at 0, the message a turn began with stops)
def hb.older.go(n: Nat, stop: Bool, +dir: String, +before: U32, +i: U32, +want: U32, +acc: List<&2, Sc.sc.OldM>) -> IO(Sc.sc.In):
  match n stop:
    case 1n+f False{}:
      do IO<Sc.sc.In>:
        +j : U32 = (i - U32.min(i, 1) : U32)
        +m : Maybe<&2, St.st.Root> <- St.st.message(dir, j)
        +k : String = M.me.kind.of(m)
        at : Nat <- hb.at.of(hb.older.date(m))
        +acc2 : List<&2, Sc.sc.OldM> = hb.older.put(hb.older.keep(k), k, hb.older.text(m), at, acc)
        +turn : Bool = Bool.or(String.eq(k, "user"), String.eq(k, "work"))
        +want2 : U32 = Bool.pick(U32, String.eq(k, "mugen"), (want - U32.min(want, 1) : U32), want)
        hb.older.go(f, Bool.or(U32.is_eq(j, 0), Bool.and(U32.is_eq(want, 0), turn)), dir, before, j, want2, acc2)
    case _ _:
      IO.pure(Sc.sc.In, Sc.sc.Old{before, i, acc})

def hb.older.on(m: Maybe<&2, Chan(Sc.sc.In)>, +s: hb.S, +before: U32, +n: U32) -> IO(hb.S):
  match m:
    case Some{+c}:
      do IO<hb.S>:
        +x : Sc.sc.In <- hb.older.go(4000n, U32.is_eq(before, 0), hb.dir(s), before, before, U32.max(n, 1), [])
        Unit <- Sc.sc.tell(c, x)
        return s
    case None{}:
      IO.pure(hb.S, s)

def hb.on(+s: hb.S, m: Maybe<&1, E.ev.Ev>) -> IO(hb.S):
  match m:
    case None{}:
      IO.pure(hb.S, hb.with.quit(s))
    case Some{E.ev.Line{t}}:
      hb.line(s, t, 1n, 0)
    case Some{E.ev.Join{id,out}}:
      hb.display(hb.scr(s),s,Sc.sc.Join{id,out,M.me.count(hb.mem(s)),"mugen " ++ hb.cfg.version(hb.cfg(s))})
    case Some{E.ev.Gone{id}}:
      hb.display(hb.scr(s),s,Sc.sc.Gone{id})
    case Some{E.ev.Remote{+id,pid,+t}}:
      # Even a client that bypasses its editor cannot end the owner.
      Bool.pick(IO(hb.S),String.eq(hb.word.go(T.tx.trim(t),""),"/quit"),IO.pure(hb.S,s),hb.line(s,t,id,pid))
    case Some{E.ev.Eof{}}:
      IO.bind(hb.S, hb.S, hb.release(s), +s2 => IO.pure(hb.S, Bool.pick(hb.S, hb.tty(s2), hb.with.quit(s2), hb.with.eof(s2))))
    case Some{E.ev.Built{+epoch, +l, +i, quota, line}}:
      do IO<hb.S>:
        Unit <- hb.compact.clean(hb.compact.ctl(hb.dir(s), epoch, l, i))
        hb.relay.built(Nat.is_eq(epoch, hb.cfg.epoch(hb.cfg(s))), quota, s, l, i, line)
    case Some{E.ev.Entry{who, kind, text}}:
      hb.entry(s, who, kind, text)
    case Some{E.ev.Show{+who, +kind, +text}}:
      do IO<hb.S>:
        Unit <- hb.print(s, who, kind, text)
        # the chat's line after a turn (the prompt cache's share read), for
        # mugen-app too (the user, 12-12: "I'm also not seeing the cache hits
        # in mugen-app"): kind usage in run/said.jsonl
        Unit <- Bool.pick(IO(Unit), Bool.and(String.eq(kind, "usage"), String.is_empty(who)), hb.said.pub(s, "usage", text), IO.pure(Unit, Unit{}))
        return s
    case Some{E.ev.Req{who, name, input, reply}}:
      hb.req(s, who, name, input, reply)
    case Some{E.ev.End{+who, +ok, +text, stop, +left}}:
      Bool.pick(IO(hb.S), String.is_empty(who), Bool.pick(IO(hb.S), hb.is.call(hb.turn(s)), hb.relay.end(s, ok, text, stop, left), IO.pure(hb.S, s)),
        hb.agent.ended(s, hb.ag.find(hb.agents(s), who), ok, text, left))
    case Some{E.ev.Goal{+goal, ok, text, wire, quota}}:
      Bool.pick(IO(hb.S), hb.is.check(hb.turn(s), goal), hb.relay.goal(s, goal, ok, text, wire, quota), IO.pure(hb.S, s))
    case Some{E.ev.Ran{+cmd, +out, t}}:
      hb.ran(s, cmd, out, t)
    case Some{E.ev.Login{k, +out, +status}}:
      hb.login.got(k, s, out, status)
    case Some{E.ev.Older{+before, +n}}:
      hb.older.on(hb.scr(s), s, before, n)
    case Some{E.ev.Resume{+at}}:
      hb.limit.over(s, at)
    case Some{E.ev.Signed{+at, +status}}:
      hb.login.seen(s, at, status)
    case Some{E.ev.Late{}}:
      hb.late.over(s)
    case Some{E.ev.Remind{}}:
      hb.rd.fire(s)
    case Some{E.ev.Took{+who, n}}:
      IO.pure(hb.S, hb.took(Bool.and(String.is_empty(who), hb.is.call(hb.turn(s))), s, n))

def hb.is.settle(t: hb.T) -> Bool:
  match t:
    case hb.Settle{}:
      True{}
    case _:
      False{}

# what runs, kept in view.json as it changes (Chat.change)
def hb.work(+s: hb.S) -> IO(hb.S):
  +now = hb.running(s)
  +m = hb.mem(s)
  Bool.pick(IO(hb.S), String.eq(T.tx.join(now, "\n"), T.tx.join(M.me.kept.work(M.me.kept(m)), "\n")), IO.pure(hb.S, s),
    IO.bind(Unit, hb.S, M.me.save(M.me.with.kept(m, hb.kept.work(M.me.kept(m), now))), u => IO.pure(hb.S, hb.with.mem(s, M.me.with.kept(m, hb.kept.work(M.me.kept(m), now))))))

# after each event: a turn starts for messages waiting, a turn waiting on
# summaries goes on once they are built, as do spawns and tells
def hb.after.go(+s: hb.S) -> IO(hb.S):
  +s1 = Bool.pick(hb.S, Bool.and(hb.is.idle(hb.turn(s)), Bool.not(List.is_empty(&2, hb.Msg, hb.wait(s)))), hb.with.turn(s, hb.Settle{}), s)
  do IO<hb.S>:
    +s2 : hb.S <- Bool.pick(IO(hb.S), hb.is.settle(hb.turn(s1)), hb.settle(s1), IO.pure(hb.S, s1))
    +ready : Bool = Bool.and(Bool.not(List.is_empty(&2, hb.W, hb.reqs(s2))), U32.is_ge(hb.first(s2), M.me.count(hb.mem(s2))))
    +s3 : hb.S <- Bool.pick(IO(hb.S), ready, hb.serve.all(hb.reqs(s2), hb.with.reqs(s2, [])), IO.pure(hb.S, s2))
    hb.work(s3)

# (messages held while mugen worked, logged first, once it is free)
def hb.after(+s: hb.S) -> IO(hb.S):
  +free = Bool.or(hb.is.idle(hb.turn(s)), hb.is.settle(hb.turn(s)))
  Bool.pick(IO(hb.S), Bool.and(free, Bool.not(List.is_empty(&2, Pe.pe.Held, hb.held(s)))), IO.bind(hb.S, hb.S, hb.release(s), s2 => hb.after.go(s2)), hb.after.go(s))

# stdin ended (a pipe) and nothing runs or waits: done
def hb.alive(+s: hb.S) -> Bool:
  +idle = Bool.and(Bool.and(hb.is.idle(hb.turn(s)), List.is_empty(&2, String, hb.working(hb.agents(s)))),
    Bool.and(U32.is_eq(M.me.nbusy(hb.mem(s)), 0), Bool.and(List.is_empty(&2, hb.W, hb.reqs(s)), List.is_empty(&2, hb.Msg, hb.wait(s)))))
  Bool.and(Bool.not(hb.quit(s)), Bool.not(Bool.and(hb.eof(s), idle)))

# The prompt -------------------------------------------------------------------------
#
# On a terminal, once the hub is idle and a prompt is due: a line of where
# mugen works, the model, its effort, the model that writes the memory's
# summaries (the compactor in force), the context left (the room the view
# has before mugen folds its oldest lines, at 128 KB) and the mode, then a
# lambda to type after.

def hb.mode.text(plan: Bool) -> String:
  match plan:
    case True{}:
      Tm.tm.esc("33", "plan")
    case False{}:
      Tm.tm.esc("32", "auto")

# the model, its effort, who summarizes, the context left and the mode (the
# work dir is always ~/.mugen/work/main, so only /status shows it)
def hb.status.term(+t: String, +dot: String) -> String:
  Bool.pick(String, String.is_empty(t), "", Tm.tm.esc("1;33", t) ++ dot)

# the summaries' part: "summaries on" dim, the compactor's model as the
# model's own is (the user, 12-11: the bar "should also include which model
# is doing the summaries for mugen's memory")
def hb.status.sum(+model: String) -> String:
  Tm.tm.esc("2", "summaries on ") ++ Tm.tm.esc("36", model)

def hb.status.line(+s: hb.S) -> String:
  +dot = Tm.tm.esc("2", " · ")
  Bool.pick(String, hb.relay(s), Tm.tm.esc("1;35", hb.relay.label(s)) ++ dot, "") ++ hb.status.term(hb.ui.term(hb.ui(s)), dot) ++ Tm.tm.esc("36", hb.pick.model(hb.pick(s))) ++ dot ++ A.ap.pick.pace(hb.pick(s)) ++ dot
    ++ hb.status.sum(hb.pick.model(hb.compactor(s))) ++ dot
    ++ U32.show(hb.left(s)) ++ "% left" ++ dot ++ hb.mode.text(hb.plan(s))

def hb.prompt.text(+s: hb.S) -> String:
  "\n" ++ hb.status.line(s) ++ "\n" ++ Tm.tm.esc("1;35", "\u{3BB}") ++ " "

def hb.idle(+s: hb.S) -> Bool:
  Bool.and(Bool.and(hb.is.idle(hb.turn(s)), List.is_empty(&2, hb.Msg, hb.wait(s))), Bool.not(hb.quit(s)))

def hb.bell.on(m: Maybe<&2, Chan(Sc.sc.In)>) -> IO(Unit):
  match m:
    case Some{+c}:
      Sc.sc.tell(c, Sc.sc.Put{"", "bell", ""})
    case None{}:
      IO.write("\u{7}")

def hb.bell.if(o: S.mu.Out, +s: hb.S) -> IO(Unit):
  match o:
    case S.mu.Out{st, +out, err}:
      Bool.pick(IO(Unit), Bool.and(U32.is_eq(st, 0), String.eq(T.tx.trim(out), "0")), hb.bell.on(hb.scr(s)), IO.pure(Unit, Unit{}))

def hb.tmux.bell(+s: hb.S) -> IO(Unit):
  do IO<Unit>:
    +pane : String <- S.mu.env("TMUX_PANE", "")
    o : S.mu.Out <- hb.tmux.go(Bool.and(hb.tty(s), Bool.not(String.is_empty(pane))), ["display-message", "-p", "-t", pane, "#{window_active}"])
    hb.bell.if(o, s)

def hb.tmux.back(+s: hb.S) -> IO(Unit):
  do IO<Unit>:
    +pane : String <- S.mu.env("TMUX_PANE", "")
    o : S.mu.Out <- hb.tmux.go(Bool.and(hb.tty(s), Bool.not(String.is_empty(pane))), ["set-option", "-w", "-t", pane, "automatic-rename", "on"])
    return Unit{}

def hb.working.now(+s: hb.S) -> Bool:
  Bool.or(Bool.not(hb.is.idle(hb.turn(s))), Bool.not(List.is_empty(&2, hb.Msg, hb.wait(s))))

def hb.tmux.turned(busy: Bool, +s: hb.S) -> IO(Unit):
  match busy:
    case True{}:
      hb.tmux.name(s, "mugen \u{2026}")
    case False{}:
      IO.bind(Unit, Unit, hb.tmux.name(s, "mugen"), u => hb.tmux.bell(s))

# the window's name kept with whether mugen works
def hb.tmux.sync(+s: hb.S) -> IO(hb.S):
  +busy = hb.working.now(s)
  Bool.pick(IO(hb.S), Bool.and(hb.tty(s), Bool.xor(busy, hb.ui.busy(hb.ui(s)))),
    IO.bind(Unit, hb.S, hb.tmux.turned(busy, s), u => IO.pure(hb.S, hb.with.busy(s, busy))), IO.pure(hb.S, s))

def hb.prompt.if(+s: hb.S) -> IO(hb.S):
  Bool.pick(IO(hb.S), Bool.and(hb.tty(s), Bool.and(hb.ui.due(hb.ui(s)), hb.idle(s))),
    IO.bind(Unit, hb.S, IO.write(hb.prompt.text(s)), u => IO.pure(hb.S, hb.with.due(s, False{}))), IO.pure(hb.S, s))

# On the full screen, the hub as it is, for the lines under the chat: what
# mugen does and since when, the messages waiting and those its call holds,
# the status line, the agents at work
def hb.what.of(t: hb.T, +s: hb.S) -> String:
  match t:
    case hb.Idle{}:
      ""
    case hb.Settle{}:
      Bool.pick(String, String.is_empty(hb.shown(s)), "mugen's turn starts", hb.shown(s))
    case hb.Call{c, wire}:
      "mugen works"
    case hb.Check{g}:
      "checking whether the goal is met"

def hb.peeks(ms: List<&2, hb.Msg>) -> List<&2, String>:
  match ms:
    case []:
      []
    case hb.Msg{i, e, +pk} <> rest:
      pk <> hb.peeks(rest)

def hb.held.peeks(ts: List<&2, Pe.pe.Held>) -> List<&2, String>:
  match ts:
    case []:
      []
    case Pe.pe.Held{id,t} <> rest:
      hb.peek("user", t) <> hb.held.peeks(rest)

def hb.state.send(m: Maybe<&2, Chan(Sc.sc.In)>, +s: hb.S) -> IO(Unit):
  match m:
    case Some{+c}:
      +what = hb.ui.what(hb.ui(s))
      Sc.sc.tell(c, Sc.sc.State{Sc.sc.St{Bool.not(String.is_empty(what)), what, hb.ui.t0(hb.ui(s)), List.append(&2, String, hb.peeks(hb.wait(s)), hb.held.peeks(hb.held(s))), List.drop(&2, String, hb.peeks(hb.sent(s)), U32.to_nat(hb.ui.lead(hb.ui(s)))), hb.status.line(s), hb.working(hb.agents(s)), hb.plan(s), hb.pick.model(hb.pick(s)), A.ap.pick.effort(hb.pick(s)), A.ap.pick.speed(hb.pick(s)), hb.blind(hb.agents(s))}})
    case None{}:
      IO.pure(Unit, Unit{})

def hb.state(+s: hb.S) -> IO(hb.S):
  +what = hb.what.of(hb.turn(s), s)
  do IO<hb.S>:
    now : Nat <- IO.now()
    +s1 : hb.S = Bool.pick(hb.S, String.eq(what, hb.ui.what(hb.ui(s))), s, hb.with.what(s, what, now))
    Unit <- hb.state.send(hb.scr(s1), s1)
    return s1

def hb.prompt(+s: hb.S) -> IO(hb.S):
  IO.bind(hb.S, hb.S, hb.tmux.sync(s), +s2 => Bool.pick(IO(hb.S), hb.on.screen(s2), hb.state(s2), hb.prompt.if(s2)))

# mugen's state for mugen-web (run/state.json), rewritten when it changes:
# the mode, the model and its effort, the room left, the goal, the agents
# at work, whether it works, the messages waiting, the account, the limits,
# the chat's size, the work dir, the version
def hb.pub.strs(xs: List<&2, String>) -> List<&2, J.Json>:
  match xs:
    case []:
      []
    case +x <> t:
      J.JStr{x} <> hb.pub.strs(t)

def hb.pub.state(+s: hb.S, +lim: String) -> String:
  +p = hb.pick(s)
  J.js.write(J.JObj{[J.JKv{"plan", J.JBool{hb.plan(s)}}, J.JKv{"model", J.JStr{hb.pick.model(p)}}, J.JKv{"effort", J.JStr{A.ap.pick.effort(p)}}, J.JKv{"speed", J.JStr{A.ap.pick.speed(p)}},
    J.JKv{"compactor", J.JStr{hb.pick.model(hb.compactor(s))}}, J.JKv{"compactor_effort", J.JStr{A.ap.pick.effort(hb.compactor(s))}}, J.JKv{"compactor_pinned", J.JBool{hb.comp.pinned(s)}}, J.JKv{"relay", J.JStr{hb.relay.label(s)}}, J.JKv{"what", J.JStr{hb.what.of(hb.turn(s), s)}},
    J.JKv{"left", J.js.u32(hb.left(s))}, J.JKv{"goal", J.JStr{Maybe.default(&2, String, hb.goal(s), "")}},
    J.JKv{"agents", J.JArr{hb.pub.strs(hb.working(hb.agents(s)))}}, J.JKv{"blind", J.JArr{hb.pub.strs(hb.blind(hb.agents(s)))}}, J.JKv{"busy", J.JBool{hb.working.now(s)}},
    J.JKv{"held", J.JArr{hb.pub.strs(List.append(&2, String, hb.peeks(hb.wait(s)), hb.held.peeks(hb.held(s))))}},
    J.JKv{"account", J.JStr{hb.acct(s)}}, J.JKv{"limits", J.JStr{lim}}, J.JKv{"count", J.js.u32(M.me.count(hb.mem(s)))},
    J.JKv{"work", J.JStr{hb.workdir(s)}}, J.JKv{"version", J.JStr{hb.cfg.version(hb.cfg(s))}}, J.JKv{"model_inbox", J.JBool{True{}}}, J.JKv{"emacs", J.js.u32(Em.em.version())}]}) ++ "\n"

def hb.pub.same(r: Result<&1, &1, U32 & String, String>, +t: String) -> Bool:
  match r:
    case Done{x}:
      String.eq(x, t)
    case Fail{e}:
      False{}

def hb.publish(+s: hb.S) -> IO(hb.S):
  +path = hb.dir(s) ++ "/run/state.json"
  do IO<hb.S>:
    lim : String <- hb.limits(s)
    +t : String = hb.pub.state(s, lim)
    r : Result<&1, &1, U32 & String, String> <- S.mu.read_file(path)
    Unit <- Bool.pick(IO(Unit), hb.pub.same(r, t), IO.pure(Unit, Unit{}), IO.bind(Result<&1, &1, U32 & String, Unit>, Unit, S.mu.save(path, t, 0), w => IO.pure(Unit, Unit{})))
    return s

def hb.loop(n: Nat, go: Bool, +s: hb.S) -> IO(hb.S):
  match n go:
    case 1n+f True{}:
      do IO<hb.S>:
        m : Maybe<&1, E.ev.Ev> <- Chan.recv(E.ev.Ev, hb.inbox(s))
        +s1 : hb.S <- hb.on(s, m)
        +s2 : hb.S <- hb.after(s1)
        +s3 : hb.S <- hb.prompt(s2)
        +s4 : hb.S <- hb.publish(s3)
        hb.loop(f, hb.alive(s4), s4)
    case _ _:
      IO.pure(hb.S, s)

# Leaving and starting -------------------------------------------------------------------
#
# run/groups lists the process groups the calls started, a line each: the
# leader's pid and its start time (/proc/PID/stat's field 22). A group is
# killed only if its leader is gone (a group's number is never taken while
# it lives) or is the same process; one whose number another took is let be.

def hb.paren.v(s: String) -> Nat:
  match s:
    case SCon{Chr{41}, t}:
      0n
    case SNil{}:
      0n
    case _:
      1n

# a stat's fields from the third on (past the name, which may hold spaces)
def hb.stat.go(s: String, v: Nat, +acc: String) -> String:
  match s v:
    case SCon{+c, +t} 1n:
      hb.stat.go(t, hb.paren.v(t), SCon{c, acc})
    case _ _:
      acc

def hb.stat.start(+stat: String) -> String:
  +r = String.reverse(stat)
  Maybe.default(&2, String, List.get(&2, String, String.split(T.tx.trim(hb.stat.go(r, hb.paren.v(r), "")), ' '), 19n), "")

def hb.group.ours(+start: String, r: Result<&1, &1, U32 & String, String>) -> Bool:
  match r:
    case Done{t}:
      Bool.or(String.is_empty(start), String.eq(hb.stat.start(t), start))
    case Fail{e}:
      True{}

def hb.kill.if(ours: Bool, +pid: U32) -> IO(Unit):
  match ours:
    case True{}:
      IO.bind(U32, Unit, S.mu.kill(pid, 1, 9), r => IO.pure(Unit, Unit{}))
    case False{}:
      IO.pure(Unit, Unit{})

def hb.kill.group(+l: String) -> IO(Unit):
  +ws = String.split(T.tx.trim(l), ' ')
  +pid = U32.from_nat(Maybe.default(&2, Nat, Nat.read(Maybe.default(&2, String, List.get(&2, String, ws, 0n), "")), 0n))
  +start = Maybe.default(&2, String, List.get(&2, String, ws, 1n), "")
  Bool.pick(IO(Unit), U32.is_eq(pid, 0), IO.pure(Unit, Unit{}),
    IO.bind(Result<&1, &1, U32 & String, String>, Unit, S.mu.pread_text("/proc/" ++ U32.show(pid) ++ "/stat", 0n, 4096), r => hb.kill.if(hb.group.ours(start, r), pid)))

def hb.kill.all(ls: List<&2, String>) -> IO(Unit):
  match ls:
    case []:
      IO.pure(Unit, Unit{})
    case +l <> +t:
      IO.bind(Unit, Unit, hb.kill.group(l), u => hb.kill.all(t))

def hb.kill.groups(+path: String) -> IO(Unit):
  IO.bind(Result<&1, &1, U32 & String, String>, Unit, S.mu.read_file(path), r => hb.kill.all(String.lines(L.tl.text.of(r))))

# a watchdog of mugen's: once mugen is gone, by any way, the groups it
# started are killed as above, within a second ($0 run/groups). Run by
# bash, as cc.launch is: dash's `set -m` takes the terminal (issue #1)
def hb.watch() -> String:
  "set -m\nm=$PPID g=$0\n(\n  trap '' HUP INT TERM\n  while kill -0 \"$m\" 2> /dev/null; do sleep 1; done\n  while read -r p t; do\n    [ -n \"$p\" ] || continue\n    s=$(cut -d' ' -f22 \"/proc/$p/stat\" 2> /dev/null)\n    [ -z \"$s\" ] || [ -z \"$t\" ] || [ \"$s\" = \"$t\" ] || continue\n    kill -KILL -\"$p\" 2> /dev/null\n  done < \"$g\"\n) < /dev/null > /dev/null 2>&1 &\n"

def hb.kill.agents(ns: List<&2, String>, +s: hb.S) -> IO(Unit):
  match ns:
    case []:
      IO.pure(Unit, Unit{})
    case +n <> t:
      IO.bind(Unit, Unit, hb.kill(hb.ctl(s, Bool.pick(String, String.eq(n, hb.turn.name()), "", n))), u => hb.kill.agents(t, s))

# as mugen quits: what runs is cut (view.json keeps it, for the next start)
# and every shell's group killed, so no job outlives it
def hb.leave(+s: hb.S) -> IO(Unit):
  do IO<Unit>:
    Unit <- hb.kill.agents(hb.running(s), s)
    Unit <- hb.kill.groups(hb.dir(s) ++ "/run/groups")
    hb.tmux.back(s)

# /restart: this process becomes mugen again (the one on PATH: after a
# rebuild, the new one), with the same arguments; else it ends
def hb.tail(xs: List<String>) -> List<String>:
  match xs:
    case []:
      []
    case x <> t:
      t

def hb.end.go(r: Result<&1, &1, U32 & String, Unit>, +dir: String) -> IO(Unit):
  match r:
    case Done{u}:
      do IO<Unit>:
        args : List<String> <- IO.args()
        e : U32 <- S.mu.exec("mugen", hb.tail(args))
        IO.die(Unit, 1, "mugen: cannot start mugen again (error " ++ U32.show(e) ++ "): run mugen")
    case Fail{e}:
      IO.exit(0)

def hb.end(+dir: String) -> IO(Unit):
  IO.bind(Result<&1, &1, U32 & String, Unit>, Unit, S.mu.unlink(dir ++ "/run/restart"), r => hb.end.go(r, dir))

# the screen told to give the terminal back, and waited for
def hb.bye.on(m: Maybe<&2, Chan(Sc.sc.In)>, +dir: String) -> IO(Unit):
  match m:
    case Some{+c}:
      do IO<Unit>:
        +done : Chan(Unit) <- Chan.new(Unit, 1)
        Unit <- Sc.sc.tell(c, Sc.sc.Bye{done})
        d : Maybe<&1, Unit> <- Chan.recv(Unit, done)
        hb.end(dir)
    case None{}:
      hb.end(dir)
def hb.resume.one(turn: Bool, +s: hb.S, +w: String, +msg: hb.Msg, +text: String) -> IO(hb.S):
  match turn:
    case True{}:
      hb.take(s, msg)
    case False{}:
      do IO<hb.S>:
        m : Maybe<&2, hb.Ag> <- hb.agent.load(s, w)
        x : hb.Sn <- hb.tell.on(s, m, w, text)
        return hb.sn.s(x)

def hb.resume.go(ws: List<&2, String>, +s: hb.S, +msg: hb.Msg, +text: String) -> IO(hb.S):
  match ws:
    case []:
      IO.pure(hb.S, s)
    case +w <> t:
      do IO<hb.S>:
        +s2 : hb.S <- hb.resume.one(String.eq(w, hb.turn.name()), s, w, msg, text)
        hb.resume.go(t, s2, msg, text)

# the work a quit or a crash cut goes on, told so (Chat.resume)
def hb.resume(+s: hb.S) -> IO(hb.S):
  +work = M.me.kept.work(M.me.kept(hb.mem(s)))
  +text = "mugen restarted, cutting " ++ T.tx.join(work, ", ") ++ "; nothing was lost: go on."
  Bool.pick(IO(hb.S), List.is_empty(&2, String, work), IO.pure(hb.S, s),
    IO.bind(hb.P, hb.S, hb.push(s, "note", text), +p => hb.resume.go(work, hb.p.s(p), hb.p.msg(p), text)))

def hb.pick.of.go(+j: J.Json, +d: A.ap.Pick) -> A.ap.Pick:
  match d:
    case A.ap.Pick{+m, +e, +sp}:
      +m2 = Maybe.default(&2, String, J.js.str(j, "model"), m)
      +e2 = Maybe.default(&2, String, J.js.str(j, "effort"), e)
      A.ap.Pick{m2, Em.em.effort.fit(m2, e2), Maybe.default(&2, String, J.js.str(j, "speed"), sp)}

# the pick kept (/model, /effort, /speed), if one is (it names a model);
# else d. Any vendor's: each runs on its model's wire (hb.vendor)
def hb.pick.of(+j: J.Json, +d: A.ap.Pick) -> A.ap.Pick:
  Bool.pick(A.ap.Pick, Maybe.is_none(&2, String, J.js.str(j, "model")), d, hb.pick.of.go(j, d))

def hb.cfg.jobs(c: hb.Cfg) -> U32:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      j

def hb.cfg.sync(c: hb.Cfg) -> U32:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      sy

# A data dir is one chat, and one mugen holds it (flock on lock, which
# says whose it is: its pid, its tmux pane). Another is told where that
# one is, and how to open another chat.
def hb.lock.word(+text: String, +key: String) -> String:
  Maybe.default(&2, String, List.get(&2, String, String.split(Maybe.default(&2, String, List.get(&2, String, L.tl.split(text, key ++ " "), 1n), ""), '\n'), 0n), "")

def hb.lock.who(+text: String) -> String:
  +pid = hb.lock.word(text, "pid")
  +pane = hb.lock.word(text, "pane")
  Bool.pick(String, String.is_empty(pid), "", ", by mugen " ++ pid ++ Bool.pick(String, String.is_empty(pane), "", " in tmux pane " ++ pane ++ " (go there: tmux switch-client -t " ++ pane ++ ")"))

def hb.locked(+dir: String, +home: String, r: Result<&1, &1, U32 & String, Unit>) -> IO(Unit):
  match r:
    case Done{u}:
      do IO<Unit>:
        +pid : U32 <- S.mu.pid()
        +pane : String <- S.mu.env("TMUX_PANE", "")
        w : Result<&1, &1, U32 & String, Unit> <- S.mu.put(dir ++ "/lock", "pid " ++ U32.show(pid) ++ "\npane " ++ pane ++ "\n")
        return Unit{}
    case Fail{e}:
      do IO<Unit>:
        t : Result<&1, &1, U32 & String, String> <- S.mu.read_file(dir ++ "/lock")
        IO.die(Unit, 1, "mugen: " ++ hb.tilde(home, dir) ++ " is open already" ++ hb.lock.who(L.tl.text.of(t))
          ++ ".\nA data dir is one chat, and one mugen holds it: use that one, quit it first, or open another chat beside it:\n  MUGEN_DIR=" ++ hb.tilde(home, dir) ++ "-2 mugen")

def hb.recent.one(+c: Chan(Sc.sc.In), m: Maybe<&2, St.st.Root>) -> IO(Unit):
  match m:
    case Some{+r}:
      IO.bind(Nat, Unit, hb.at.of(St.st.root.date(r)), at => Sc.sc.tell(c, Sc.sc.PutAt{"", St.st.root.kind(r), St.st.root.text(r), at}))
    case None{}:
      IO.pure(Unit, Unit{})

# On the full screen: the last messages of the chat, shown as it opens
def hb.recent(n: Nat, +dir: String, +c: Chan(Sc.sc.In), +i: U32) -> IO(Unit):
  match n:
    case 0n:
      IO.pure(Unit, Unit{})
    case 1n+f:
      do IO<Unit>:
        m : Maybe<&2, St.st.Root> <- St.st.message(dir, i)
        Unit <- hb.recent.one(c, m)
        hb.recent(f, dir, c, (i + 1 : U32))

def hb.recent.on(m: Maybe<&2, Chan(Sc.sc.In)>, +s: hb.S) -> IO(Unit):
  match m:
    case Some{+c}:
      +count = M.me.count(hb.mem(s))
      +from = (count - U32.min(count, 60) : U32)
      do IO<Unit>:
        Unit <- Sc.sc.tell(c, Sc.sc.Since{from})
        hb.recent(U32.to_nat((count - from : U32)), hb.dir(s), c, from)
    case None{}:
      IO.pure(Unit, Unit{})

# the screen started (its own reader of the keys), or the line reader
def hb.screen.open(on: Bool, server: Bool, +c: hb.Cfg, +inbox: Chan(E.ev.Ev)) -> IO(Maybe<&2, Chan(Sc.sc.In)>):
  match on server:
    case False{} True{}:
      Sn.sn.open(hb.cfg.dir(c),inbox,None{})
    case True{} +serve:
      do IO<Maybe<&2, Chan(Sc.sc.In)>>:
        +me : Chan(Sc.sc.In) <- Chan.new(Sc.sc.In, 4096)
        Unit <- IO.spawn(Unit, Sc.sc.run(inbox, me, hb.cfg.home(c), hb.cfg.dir(c) ++ "/history", hb.cfg.dir(c)))
        Bool.pick(IO(Maybe<&2, Chan(Sc.sc.In)>),serve,Sn.sn.open(hb.cfg.dir(c),inbox,Some{me}),IO.pure(Maybe<&2, Chan(Sc.sc.In)>,Some{me}))
    case False{} False{}:
      IO.bind(Unit, Maybe<&2, Chan(Sc.sc.In)>, IO.spawn(Unit, Tm.tm.reader(inbox)), u => IO.pure(Maybe<&2, Chan(Sc.sc.In)>, None{}))

# Emacs (Emacs.bend): its asks in run/emacs/in, looked for five times a
# second (a computation of its own), each handed to the screen; with no
# screen, its messages are lines as typed, its stop, now and velocity the
# commands they are (/stop, /now, /speed), and the rest let be
def hb.em.line(a: Em.em.Ask) -> String:
  match a:
    case Em.em.Send{+t}:
      t
    case Em.em.Stop{}:
      "/stop"
    case Em.em.Now{}:
      "/now"
    case Em.em.Velocity{+to}:
      "/speed " ++ Bool.pick(String, String.is_empty(to), "next", to)
    case _:
      ""

def hb.em.plain(+inbox: Chan(E.ev.Ev), +t: String) -> IO(Unit):
  Bool.pick(IO(Unit), String.is_empty(T.tx.trim(t)), IO.pure(Unit, Unit{}), E.ev.send(inbox, E.ev.Line{t}))

def hb.em.one(m: Maybe<&2, Chan(Sc.sc.In)>, +inbox: Chan(E.ev.Ev), a: Em.em.Ask) -> IO(Unit):
  match m:
    case Some{+c}:
      Sc.sc.tell(c, Sc.sc.Emacs{a})
    case None{}:
      hb.em.plain(inbox, hb.em.line(a))

# A complete model switch from the command inbox must not go through
# a terminal's modal editor (or disappear on a headless server).
def hb.em.dispatch(+inbox: Chan(E.ev.Ev), +scr: Maybe<&2, Chan(Sc.sc.In)>, +a: Em.em.Ask) -> IO(Unit):
  +t = T.tx.trim(hb.em.line(a))
  +direct = String.starts_with(t, "/relay ") || Bool.or(String.starts_with(t, "/model "), Bool.or(String.starts_with(t, "/compactor "), String.starts_with(t, "/summaries ")))
  Bool.pick(IO(Unit), direct, hb.em.plain(inbox, t), hb.em.one(scr, inbox, a))

def hb.em.give(xs: List<&2, Em.em.Ask>, +inbox: Chan(E.ev.Ev), +scr: Maybe<&2, Chan(Sc.sc.In)>) -> IO(Unit):
  match xs:
    case []:
      IO.pure(Unit, Unit{})
    case a <> rest:
      IO.bind(Unit, Unit, hb.em.dispatch(inbox, scr, a), u => hb.em.give(rest, inbox, scr))

def hb.em.watch(n: Nat, +dir: String, +inbox: Chan(E.ev.Ev), +scr: Maybe<&2, Chan(Sc.sc.In)>) -> IO(Unit):
  match n:
    case 1n+f:
      do IO<Unit>:
        Unit <- IO.sleep(200)
        xs : List<&2, Em.em.Ask> <- Em.em.take(dir)
        Unit <- hb.em.give(xs, inbox, scr)
        hb.em.watch(f, dir, inbox, scr)
    case 0n:
      IO.pure(Unit, Unit{})

def hb.cfg.screen(c: hb.Cfg) -> Bool:
  match c:
    case hb.Cfg{a, d, w, h, sh, r, cp, t, j, sy, ho, ac, sr, ve, ga, ep}:
      sr

def hb.tmux.keys.set(off: Bool) -> IO(Unit):
  match off:
    case True{}:
      IO.bind(S.mu.Out, Unit, S.mu.run("tmux", ["set-option", "-s", "extended-keys", "on"], "", 4096, 5000), o => IO.pure(Unit, Unit{}))
    case False{}:
      IO.pure(Unit, Unit{})

# in tmux, on the full screen: tmux's extended keys on (unless set), so
# Shift-Enter can come apart from Enter (tmux passes them to a program that
# asks, as the screen does)
def hb.tmux.keys(on: Bool) -> IO(Unit):
  match on:
    case True{}:
      do IO<Unit>:
        o : S.mu.Out <- S.mu.run("tmux", ["show-options", "-sv", "extended-keys"], "", 4096, 5000)
        hb.tmux.keys.set(String.eq(T.tx.trim(Cc.cc.out.text(o)), "off"))
    case False{}:
      IO.pure(Unit, Unit{})

# the chat of the data dir, run till the user leaves (or, from a pipe, till
# stdin ends and nothing runs). Groups an earlier mugen left running (it
# died, or was killed) are killed first; a watchdog kills this one's if it
# dies.
def hb.start(+c: hb.Cfg, +chat: A.ap.Pick, +server: Bool) -> IO(Unit):
  +dir = hb.cfg.dir(c)
  +groups = dir ++ "/run/groups"
  do IO<Unit>:
    Unit <- S.mu.must(Unit, "mkdir " ++ dir, S.mu.mkdirs(dir ++ "/run"))
    Unit <- S.mu.must(Unit, "mkdir work", S.mu.mkdirs(hb.cfg.work(c) ++ "/main"))
    lk : Result<&1, &1, U32 & String, Unit> <- S.mu.lock(dir ++ "/lock")
    Unit <- hb.locked(dir, hb.cfg.home(c), lk)
    Unit <- hb.kill.groups(groups)
    +mem : M.me.Mem <- M.me.load(dir, hb.cfg.sync(c), hb.cfg.jobs(c))
    Unit <- S.mu.must(Unit, "run/groups", S.mu.save(groups, "", 0))
    wd : S.mu.Out <- S.mu.run("bash", ["-c", hb.watch(), groups], "", 4096, 10000)
    +inbox : Chan(E.ev.Ev) <- Chan.new(E.ev.Ev, 4096)
    +junk : Chan(String) <- Chan.new(String, 1)
    +pick : A.ap.Pick = hb.pick.of(M.me.kept.pick(M.me.kept(mem)), chat)
    Unit <- Bool.pick(IO(Unit), A.ap.gapi(A.ap.pick.id(pick)), IO.die(Unit, 2, "Gemini REST models are for summaries only. Set MUGEN_COMPACTOR, not MUGEN_PICK."), IO.pure(Unit, Unit{}))
    pane : String <- S.mu.env("TMUX_PANE", "")
    Unit <- hb.tmux.keys(Bool.and(hb.cfg.screen(c), Bool.not(String.is_empty(pane))))
    +scr : Maybe<&2, Chan(Sc.sc.In)> <- hb.screen.open(hb.cfg.screen(c), server, c, inbox)
    +s0 : hb.S = hb.S{c, mem, inbox, junk, pick, hb.Idle{}, [], [], "", [], [], False{}, False{}, "", hb.Ui{0, True{}, False{}, scr, False{}, "", 0n, 0, [], False{}, "", 0n, "", 0n}}
    w : hb.When <- hb.when()
    r : M.me.Mem & List<&2, M.me.Job> <- M.me.pump(mem, hb.when.day(w))
    +initial : hb.S <- hb.refresh(s0)
    +s1 : hb.S <- hb.mem.jobs(initial, r)
    Unit <- hb.recent.on(scr, s1)
    r0 : Result<&1, &1, U32 & String, Unit> <- S.mu.unlink(dir ++ "/run/restart")
    r1 : Result<&1, &1, U32 & String, Unit> <- S.mu.unlink(dir ++ "/run/term.json")
    r2 : Result<&1, &1, U32 & String, Unit> <- S.mu.mkdirs(Em.em.in(dir))
    r3 : Result<&1, &1, U32 & String, Unit> <- S.mu.unlink(Em.em.driven(dir))
    Unit <- hb.welcome(s1)
    +s2 : hb.S <- hb.resume(s1)
    +s3 : hb.S <- hb.after(s2)
    +s4 : hb.S <- hb.prompt(s3)
    +s4p : hb.S <- hb.publish(s4)
    Unit <- IO.spawn(Unit, hb.em.watch(U32.to_nat(4294967295), dir, inbox, scr))
    rf : Rd.rd.F <- hb.rd.load(dir)
    Unit <- hb.rd.arm(Rd.rd.first(Rd.rd.f.rs(rf)), inbox)
    +s5 : hb.S <- hb.loop(U32.to_nat(4294967295), hb.alive(s4p), s4p)
    Unit <- hb.leave(s5)
    hb.bye.on(scr, dir)
