
import Base
import ./Text.bend as T
import ./Json.bend as J
import ./Clock.bend as C

# Remind: reminders, mugen's own (its tool `remind`) and the user's
# (`/remind WHEN TEXT`): a text that comes back to the chat at a time, as a
# message of mugen's ("(mugen, not the user) Reminder #N ..."), so a turn
# starts for it, or the running one reads it between its tool calls. They
# live in the data dir's reminders.json ({"next": N, "reminders": [{id, at,
# set, by, text}]}, the times ISO dates), so a restart keeps them; one whose
# time passed while mugen was down comes as soon as it starts. The hub
# (Hub.bend hb.rd.*) reads and writes the file and waits on the wall clock;
# this module is pure: the times as written, the file, the texts.
#
# Every def is prefixed `rd.`.

# a reminder: its number, when it comes (ms since the epoch), when it was
# set, who set it ("mugen", its tool; "you", /remind), what it says
type rd.R is Data:
  rd.R{id: U32, at: Nat, set: Nat, by: String, text: String}

# the file: the next number to give, the reminders (soonest first)
type rd.F is Data:
  rd.F{next: U32, rs: List<&2, rd.R>}

# a /remind's words: the time as written, the text
type rd.P is Data:
  rd.P{when: String, text: String}

def rd.r.id(r: rd.R) -> U32:
  match r:
    case rd.R{i, a, s, b, x}:
      i

def rd.r.at(r: rd.R) -> Nat:
  match r:
    case rd.R{i, a, s, b, x}:
      a

def rd.f.next(f: rd.F) -> U32:
  match f:
    case rd.F{n, rs}:
      n

def rd.f.rs(f: rd.F) -> List<&2, rd.R>:
  match f:
    case rd.F{n, rs}:
      rs

def rd.with.rs(f: rd.F, rs: List<&2, rd.R>) -> rd.F:
  match f:
    case rd.F{n, old}:
      rd.F{n, rs}

def rd.p.when(p: rd.P) -> String:
  match p:
    case rd.P{w, t}:
      w

def rd.p.text(p: rd.P) -> String:
  match p:
    case rd.P{w, t}:
      t

def rd.empty() -> rd.F:
  rd.F{1, []}

# Times as written ---------------------------------------------------------------
#
# "+90m", "90m", "2h", "1d", "30s": from now; "HH:MM" (or "H:MM"): the next
# one, today or else tomorrow; "YYYY-MM-DD HH:MM" or "MM-DD HH:MM" (this
# year), a T for the space too: that local time. The zone is tz (Sys.bend
# mu.tzoff: minutes east of UTC plus 1440).

def rd.code(s: String) -> U32:
  match s:
    case SCon{Chr{c}, t}:
      c
    case SNil{}:
      0

# the code point at i (0 past the end)
def rd.ch(+s: String, +i: Nat) -> U32:
  rd.code(String.drop(s, i))

def rd.isdig(+c: U32) -> Bool:
  Bool.and(U32.is_ge(c, 48), U32.is_le(c, 57))

# every code point a digit, and at least one (any: one was seen)
def rd.alldig(s: String, any: Bool) -> Bool:
  match s:
    case SNil{}:
      any
    case SCon{Chr{+c}, t}:
      Bool.and(rd.isdig(c), rd.alldig(t, True{}))

# whether s has the code point c
def rd.has(s: String, +c: U32) -> Bool:
  match s:
    case SNil{}:
      False{}
    case SCon{Chr{+d}, t}:
      Bool.or(U32.is_eq(d, c), rd.has(t, c))

# the digits s has, as a number; none if any is not a digit
def rd.digits(+p: String) -> Maybe<&2, Nat>:
  Bool.pick(Maybe<&2, Nat>, rd.alldig(p, False{}), Nat.read(p), None{})

# the number of the n code points from at
def rd.num(+s: String, +at: Nat, +n: Nat) -> Maybe<&2, Nat>:
  rd.digits(String.take(String.drop(s, at), n))

# T as a space (an ISO date's T)
def rd.untee(s: String) -> String:
  match s:
    case SNil{}:
      SNil{}
    case SCon{Chr{+c}, t}:
      SCon{Chr{Bool.pick(U32, U32.is_eq(c, 84), 32, c)}, rd.untee(t)}

# the first word (to the first space)
def rd.word(s: String, +acc: String) -> String:
  match s:
    case SNil{}:
      String.reverse(acc)
    case SCon{Chr{32}, t}:
      String.reverse(acc)
    case SCon{c, t}:
      rd.word(t, SCon{c, acc})

# the ms in a unit: s, m, h, d (0: none of them)
def rd.unit(+c: U32) -> Nat:
  Bool.pick(Nat, U32.is_eq(c, 115), 1000n, Bool.pick(Nat, U32.is_eq(c, 109), 60000n,
    Bool.pick(Nat, U32.is_eq(c, 104), 3600000n, Bool.pick(Nat, U32.is_eq(c, 100), 86400000n, 0n))))

def rd.rel.of(m: Maybe<&2, Nat>, +u: Nat, +now: Nat) -> Maybe<&2, Nat>:
  match m:
    case Some{k}:
      Bool.pick(Maybe<&2, Nat>, Nat.is_eq(u, 0n), None{}, Some{Nat.add(now, Nat.mul(k, u))})
    case None{}:
      None{}

# "+90m", "2h": now and that much
def rd.rel(+t: String, +now: Nat) -> Maybe<&2, Nat>:
  +b = Bool.pick(String, String.starts_with(t, "+"), String.drop(t, 1n), t)
  +n = String.length(b)
  rd.rel.of(rd.digits(String.take(b, Nat.sub(n, 1n))), rd.unit(rd.ch(b, Nat.sub(n, 1n))), now)

def rd.hm.of(ok: Bool, h: Maybe<&2, Nat>, m: Maybe<&2, Nat>) -> Maybe<&2, Nat>:
  match ok h m:
    case True{} Some{+a} Some{+b}:
      Bool.pick(Maybe<&2, Nat>, Bool.and(Nat.is_lt(a, 24n), Nat.is_lt(b, 60n)), Some{Nat.add(Nat.mul(a, 3600000n), Nat.mul(b, 60000n))}, None{})
    case _ _ _:
      None{}

# "HH:MM" or "H:MM": the ms into a day
def rd.hm(+s: String) -> Maybe<&2, Nat>:
  +t = Bool.pick(String, Nat.is_eq(String.length(s), 4n), "0" ++ s, s)
  rd.hm.of(Bool.and(Nat.is_eq(String.length(t), 5n), U32.is_eq(rd.ch(t, 2n), 58)), rd.num(t, 0n, 2n), rd.num(t, 3n, 2n))

def rd.ymd.of(ok: Bool, y: Maybe<&2, Nat>, m: Maybe<&2, Nat>, d: Maybe<&2, Nat>) -> Maybe<&2, Nat>:
  match ok y m d:
    case True{} Some{+a} Some{+b} Some{+c}:
      +good = Bool.and(Nat.is_ge(a, 1970n), Bool.and(Bool.and(Nat.is_ge(b, 1n), Nat.is_le(b, 12n)), Bool.and(Nat.is_ge(c, 1n), Nat.is_le(c, 31n))))
      Bool.pick(Maybe<&2, Nat>, good, Some{Nat.mul(U32.to_nat(C.ck.days_of(U32.from_nat(a), U32.from_nat(b), U32.from_nat(c))), C.ck.day())}, None{})
    case _ _ _ _:
      None{}

# "YYYY-MM-DD": the ms its day starts at (as if UTC: a local day)
def rd.ymd(+s: String) -> Maybe<&2, Nat>:
  +ok = Bool.and(Nat.is_eq(String.length(s), 10n), Bool.and(U32.is_eq(rd.ch(s, 4n), 45), U32.is_eq(rd.ch(s, 7n), 45)))
  rd.ymd.of(ok, rd.num(s, 0n, 4n), rd.num(s, 5n, 2n), rd.num(s, 8n, 2n))

# a local time (Clock.bend ck.local's) back to UTC
def rd.utc(+l: Nat, +tz: U32) -> Nat:
  Bool.pick(Nat, U32.is_ge(tz, 1440), Nat.sub(l, Nat.mul(U32.to_nat((tz - 1440 : U32)), 60000n)),
    Nat.add(l, Nat.mul(U32.to_nat((1440 - tz : U32)), 60000n)))

# "YYYY-MM-DD" or "MM-DD" (this year, the local one)
def rd.day(+d: String, +now: Nat, +tz: U32) -> Maybe<&2, Nat>:
  +y = String.take(C.ck.civil(C.ck.days(C.ck.local(now, tz))), 4n)
  rd.ymd(Bool.pick(String, Nat.is_eq(String.length(d), 5n), y ++ "-" ++ d, d))

def rd.at.day(day: Maybe<&2, Nat>, hm: Maybe<&2, Nat>, +tz: U32) -> Maybe<&2, Nat>:
  match day hm:
    case Some{a} Some{b}:
      Some{rd.utc(Nat.add(a, b), tz)}
    case _ _:
      None{}

# the next time of day hm: today's, if still to come, else tomorrow's
def rd.at.next(hm: Maybe<&2, Nat>, +now: Nat, +tz: U32) -> Maybe<&2, Nat>:
  match hm:
    case Some{b}:
      +l = C.ck.local(now, tz)
      +c = Nat.add(Nat.sub(l, Nat.mod(l, C.ck.day())), b)
      Some{rd.utc(Bool.pick(Nat, Nat.is_gt(c, l), c, Nat.add(c, C.ck.day())), tz)}
    case None{}:
      None{}

# 1 a day and a time, 2 a time of day, 3 from now
def rd.when.k(k: Nat, +d: String, +h: String, +t: String, +now: Nat, +tz: U32) -> Maybe<&2, Nat>:
  match k:
    case 1n:
      rd.at.day(rd.day(d, now, tz), rd.hm(h), tz)
    case 2n:
      rd.at.next(rd.hm(t), now, tz)
    case _:
      rd.rel(t, now)

# the time a WHEN names (ms since the epoch), now being now; none if it
# names none
def rd.when(+w: String, +now: Nat, +tz: U32) -> Maybe<&2, Nat>:
  +t = rd.untee(T.tx.trim(w))
  +d = rd.word(t, "")
  +h = T.tx.trim(String.drop(t, String.length(d)))
  +k = Bool.pick(Nat, String.is_empty(h), Bool.pick(Nat, rd.has(t, 58), 2n, 3n), 1n)
  rd.when.k(k, d, h, t, now, tz)

# a /remind's words: WHEN is its first word, or its first two when the
# first is a day (YYYY-MM-DD, MM-DD); the rest is the text
def rd.split(+rest: String) -> rd.P:
  +a = rd.word(rest, "")
  +r1 = T.tx.trim(String.drop(rest, String.length(a)))
  +b = rd.word(r1, "")
  +two = Bool.and(rd.has(a, 45), Bool.not(rd.has(a, 58)))
  Bool.pick(rd.P, two, rd.P{a ++ " " ++ b, T.tx.trim(String.drop(r1, String.length(b)))}, rd.P{a, r1})

# The file ---------------------------------------------------------------------------

def rd.r.json(r: rd.R) -> J.Json:
  match r:
    case rd.R{i, a, s, b, x}:
      J.JObj{[J.JKv{"id", J.js.u32(i)}, J.JKv{"at", J.JStr{C.ck.iso(a)}}, J.JKv{"set", J.JStr{C.ck.iso(s)}}, J.JKv{"by", J.JStr{b}}, J.JKv{"text", J.JStr{x}}]}

def rd.rs.json(rs: List<&2, rd.R>) -> List<&2, J.Json>:
  match rs:
    case []:
      []
    case r <> t:
      rd.r.json(r) <> rd.rs.json(t)

def rd.write(f: rd.F) -> String:
  match f:
    case rd.F{n, rs}:
      J.js.write(J.JObj{[J.JKv{"next", J.js.u32(n)}, J.JKv{"reminders", J.JArr{rd.rs.json(rs)}}]}) ++ "\n"

def rd.iso(+j: J.Json, +k: String) -> Nat:
  C.ck.parse(Maybe.default(&2, String, J.js.str(j, k), "1970-01-01T00:00:00.000Z"))

def rd.r.of(+j: J.Json) -> rd.R:
  rd.R{U32.from_nat(Maybe.default(&2, Nat, J.js.num(j, "id"), 0n)), rd.iso(j, "at"), rd.iso(j, "set"),
    Maybe.default(&2, String, J.js.str(j, "by"), "mugen"), Maybe.default(&2, String, J.js.str(j, "text"), "")}

def rd.rs.of(js: List<&2, J.Json>) -> List<&2, rd.R>:
  match js:
    case []:
      []
    case j <> t:
      rd.r.of(j) <> rd.rs.of(t)

def rd.read.of(m: Maybe<&2, J.Json>) -> rd.F:
  match m:
    case Some{+j}:
      rd.F{U32.from_nat(Maybe.default(&2, Nat, J.js.num(j, "next"), 1n)), rd.rs.of(J.js.arr(j, "reminders"))}
    case None{}:
      rd.empty()

# reminders.json's text read (none, or not JSON: no reminders)
def rd.read(+text: String) -> rd.F:
  rd.read.of(J.js.read(text))

# Changes --------------------------------------------------------------------------

# r among rs, soonest first
def rd.ins(+r: rd.R, rs: List<&2, rd.R>) -> List<&2, rd.R>:
  match rs:
    case []:
      [r]
    case +x <> +t:
      Bool.pick(List<&2, rd.R>, Nat.is_lt(rd.r.at(r), rd.r.at(x)), r <> (x <> t), x <> rd.ins(r, t))

# a reminder added: it takes the next number
def rd.add(f: rd.F, +at: Nat, +set: Nat, +by: String, +text: String) -> rd.F:
  match f:
    case rd.F{+n, rs}:
      rd.F{(n + 1 : U32), rd.ins(rd.R{n, at, set, by, text}, rs)}

# the ones whose time has come (at or before now)
def rd.due(rs: List<&2, rd.R>, +now: Nat) -> List<&2, rd.R>:
  match rs:
    case []:
      []
    case +r <> t:
      List.append(&2, rd.R, Bool.pick(List<&2, rd.R>, Nat.is_le(rd.r.at(r), now), [r], []), rd.due(t, now))

# the ones still to come
def rd.later(rs: List<&2, rd.R>, +now: Nat) -> List<&2, rd.R>:
  match rs:
    case []:
      []
    case +r <> t:
      List.append(&2, rd.R, Bool.pick(List<&2, rd.R>, Nat.is_gt(rd.r.at(r), now), [r], []), rd.later(t, now))

# all but number id
def rd.drop(rs: List<&2, rd.R>, +id: U32) -> List<&2, rd.R>:
  match rs:
    case []:
      []
    case +r <> t:
      List.append(&2, rd.R, Bool.pick(List<&2, rd.R>, U32.is_eq(rd.r.id(r), id), [], [r]), rd.drop(t, id))

def rd.is(rs: List<&2, rd.R>, +id: U32) -> Bool:
  match rs:
    case []:
      False{}
    case r <> t:
      Bool.or(U32.is_eq(rd.r.id(r), id), rd.is(t, id))

# the soonest
def rd.first(rs: List<&2, rd.R>) -> Maybe<&2, rd.R>:
  match rs:
    case []:
      None{}
    case r <> t:
      Some{r}

# Texts ------------------------------------------------------------------------------

# a time as the local YYYY-MM-DD HH:MM
def rd.hhmm(+ms: Nat, +tz: U32) -> String:
  String.take(C.ck.show(ms, tz), 16n)

def rd.who(+by: String) -> String:
  Bool.pick(String, String.eq(by, "you"), "the user", "mugen")

# how long till at: "in 14 h 38 min", "in 5 min", "now"
def rd.left(+at: Nat, +now: Nat) -> String:
  +m = Nat.div(Nat.add(Nat.sub(at, now), 59999n), 60000n)
  +h = Nat.div(m, 60n)
  +mm = Nat.mod(m, 60n)
  Bool.pick(String, Nat.is_eq(m, 0n), "now",
    "in " ++ Bool.pick(String, Nat.is_eq(h, 0n), "", Nat.show(h) ++ " h" ++ Bool.pick(String, Nat.is_eq(mm, 0n), "", " ")) ++ Bool.pick(String, Nat.is_eq(mm, 0n), "", Nat.show(mm) ++ " min"))

# the message it comes back as (mugen's own, so the chat reads it as no word
# of the user's)
def rd.say(r: rd.R, +tz: U32) -> String:
  match r:
    case rd.R{i, a, s, b, x}:
      "(mugen, not the user) Reminder #" ++ U32.show(i) ++ ", for " ++ rd.hhmm(a, tz) ++ ", set " ++ rd.hhmm(s, tz) ++ " by " ++ rd.who(b) ++ ": " ++ x

def rd.line(r: rd.R, +now: Nat, +tz: U32) -> String:
  match r:
    case rd.R{i, +a, s, b, x}:
      "#" ++ U32.show(i) ++ " " ++ rd.hhmm(a, tz) ++ " (" ++ rd.left(a, now) ++ ", " ++ Bool.pick(String, String.eq(b, "you"), "yours", "mugen's") ++ "): " ++ x

def rd.lines(rs: List<&2, rd.R>, +now: Nat, +tz: U32) -> List<&2, String>:
  match rs:
    case []:
      []
    case r <> t:
      rd.line(r, now, tz) <> rd.lines(t, now, tz)

# the reminders set, one a line
def rd.list(+rs: List<&2, rd.R>, +now: Nat, +tz: U32) -> String:
  Bool.pick(String, List.is_empty(&2, rd.R, rs), "No reminders. /remind WHEN TEXT sets one (/help remind).",
    "Reminders:\n" ++ T.tx.join(rd.lines(rs, now, tz), "\n"))

def rd.set.said(+id: U32, +at: Nat, +now: Nat, +tz: U32) -> String:
  "Reminder #" ++ U32.show(id) ++ " set for " ++ rd.hhmm(at, tz) ++ " (" ++ rd.left(at, now) ++ "). It comes back as a message \"(mugen, not the user) Reminder #" ++ U32.show(id) ++ " ...\" that starts a turn, after a restart of mugen too."

def rd.bad.when(+w: String) -> String:
  "No time in \"" ++ w ++ "\": give +90m, 2h, 1d, 30s (from now), HH:MM (the next one), or YYYY-MM-DD HH:MM, MM-DD HH:MM (local time)."

def rd.past(+w: String, +now: Nat, +tz: U32) -> String:
  w ++ " has passed: it is " ++ rd.hhmm(now, tz) ++ " now."

def rd.no.text() -> String:
  "A reminder needs a text: what is to come back."

# 0 no time, 1 past, 2 no text, 3 set
def rd.set.k(m: Maybe<&2, Nat>, +now: Nat, +text: String) -> Nat:
  match m:
    case Some{a}:
      Bool.pick(Nat, Nat.is_le(a, now), 1n, Bool.pick(Nat, String.is_empty(T.tx.trim(text)), 2n, 3n))
    case None{}:
      0n

def rd.at.or(m: Maybe<&2, Nat>) -> Nat:
  Maybe.default(&2, Nat, m, 0n)
