
import Base
import ./Sys.bend as S
import ./Json.bend as J
import ./Clock.bend as K
import ./Cache.bend as Ca
import ./GeminiApi.bend as Ga

# Usage: the prompt cache as each request found it, kept and shown.
#
# Every request a call makes (a turn's, an agent's, a summary's, a goal
# check's) is a line of run/usage/DAY.jsonl (the local day, as the logs'
# day files), written as its first output comes:
#
#   {"date":"2026-12-07T01:14:53.386Z","who":"main","kind":"turn",
#    "call":"7bd4bd04","model":"claude-opus-5-5","first":true,
#    "in":2,"read":18366,"made":656}
#
# who: main (mugen itself) or an agent's name; kind: turn, agent, sum (a
# summary: a compaction) or check (a goal's); call: the session's first
# eight; first: the first request of its turn (the one that finds the
# cache warm or cold: those after it, a tool call each, read what the one
# before wrote); in, read, made: its input tokens sent anew, read from the
# cache, written to it (Cache.bend).
#
# The requests made before mugen kept them are Claude Code's own
# transcripts', read by `nix run .#usage-import` into DAY.cc.jsonl (the
# same lines; bend/tools/UsageImport.bend). A day's requests are those
# lines up to a minute before mugen's own start (us.cut), then mugen's
# own: an import done again never counts a request twice.
#
# /cache (and `mugen cache`) is the page: the last turn, the turns before
# it, the days. The days are summed side by side (a parallel call a half:
# sums add up in any grouping, Cache.bend's laws).
#
# Every def is prefixed `us.` (a program's defs share one namespace).

# Lines ------------------------------------------------------------------------

def us.line(+at: Nat, +who: String, +kind: String, +call: String, +model: String, first: Bool, u: Ca.ca.U) -> String:
  match u:
    case Ca.ca.U{s, r, m}:
      J.js.write(J.JObj{[J.JKv{"date", J.JStr{K.ck.iso(at)}}, J.JKv{"who", J.JStr{who}}, J.JKv{"kind", J.JStr{kind}}, J.JKv{"call", J.JStr{call}},
        J.JKv{"model", J.JStr{model}}, J.JKv{"first", J.JBool{first}}, J.JKv{"in", J.js.nat(s)}, J.JKv{"read", J.js.nat(r)}, J.JKv{"made", J.js.nat(m)}]}) ++ "\n"

# a line read: when, who, what kind, whether its turn's first, its tokens
type us.Row is Data:
  us.Row{at: Nat, who: String, kind: String, first: Bool, u: Ca.ca.U}

def us.n(+j: J.Json, +k: String) -> Nat:
  Maybe.default(&2, Nat, J.js.num(j, k), 0n)

def us.s(+j: J.Json, +k: String) -> String:
  Maybe.default(&2, String, J.js.str(j, k), "")

def us.digit(+c: U32) -> Bool:
  Bool.and(U32.is_ge(c, 48), U32.is_le(c, 57))

# s begins as the mask m: a d of the mask a digit, any other character itself
def us.date.like(m: String, s: String) -> Bool:
  match m s:
    case SNil{} t:
      True{}
    case SCon{a, mt} SNil{}:
      False{}
    case SCon{Chr{+a}, mt} SCon{Chr{+c}, st}:
      Bool.and(Bool.pick(Bool, U32.is_eq(a, 100), us.digit(c), U32.is_eq(a, c)), us.date.like(mt, st))

# A date Clock.bend can read: an ISO date of this millennium, its month
# and day ones. (K.ck.parse of anything else can be a number past any
# Nat's, which ends the program: a line is never worth that.)
def us.date.ok(+s: String) -> Bool:
  +mo = K.ck.field(s, 5n, 2n)
  +d = K.ck.field(s, 8n, 2n)
  Bool.and(us.date.like("2ddd-dd-ddTdd:dd:dd", s), Bool.and(Bool.and(Nat.is_ge(mo, 1n), Nat.is_le(mo, 12n)), Bool.and(Nat.is_ge(d, 1n), Nat.is_le(d, 31n))))

# a count of tokens as a line says it, a billion at most: no request has
# that many, and a line gone wrong must not add up past what a Nat holds
def us.tok(+j: J.Json, +k: String) -> Nat:
  Nat.min(U32.to_nat(1000000000), us.n(j, k))

# (a match, not Bool.pick, which works out both arms: a date that is
# none is never read)
def us.row.on(ok: Bool, +j: J.Json, +date: String) -> Maybe<&2, us.Row>:
  match ok:
    case True{}:
      Some{us.Row{K.ck.parse(date), us.s(j, "who"), us.s(j, "kind"), Maybe.default(&2, Bool, J.js.bool(j, "first"), False{}), Ca.ca.U{us.tok(j, "in"), us.tok(j, "read"), us.tok(j, "made")}}}
    case False{}:
      None{}

def us.row.of(m: Maybe<&2, J.Json>) -> Maybe<&2, us.Row>:
  match m:
    case Some{+j}:
      +date = us.s(j, "date")
      us.row.on(us.date.ok(date), j, date)
    case None{}:
      None{}

def us.row(line: String) -> Maybe<&2, us.Row>:
  us.row.of(J.js.read(line))

# A day ------------------------------------------------------------------------

# One of the chat's turns: when it began, its requests, its first
# request's tokens (known: the first was seen), all its tokens
type us.Turn is Data:
  us.Turn{at: Nat, reqs: Nat, known: Bool, first: Ca.ca.U, all: Ca.ca.U}

# a day's requests: summed, and the chat's turns (the newest first)
type us.Acc is Data:
  us.Acc{tot: Ca.ca.Tot, turns: List<&2, us.Turn>}

def us.acc.tot(a: us.Acc) -> Ca.ca.Tot:
  match a:
    case us.Acc{t, ts}:
      t

def us.acc.turns(a: us.Acc) -> List<&2, us.Turn>:
  match a:
    case us.Acc{t, ts}:
      ts

# whose a request is (Cache.bend ca.tot.one): 0 the chat's turns, 1
# mugen's own (a summary, a goal's check), 2 an agent's
def us.class(+kind: String) -> Nat:
  Bool.pick(Nat, String.eq(kind, "turn"), 0n, Bool.pick(Nat, Bool.or(String.eq(kind, "sum"), String.eq(kind, "check")), 1n, 2n))

# a request of the chat's turn onto the turns: a first one begins a turn;
# another goes to the newest (with none yet, the day began mid turn: a
# turn whose first is not known)
def us.turns.put(first: Bool, ts: List<&2, us.Turn>, +at: Nat, +u: Ca.ca.U) -> List<&2, us.Turn>:
  match first ts:
    case True{} rest:
      us.Turn{at, 1n, True{}, u, u} <> rest
    case False{} Nil{}:
      [us.Turn{at, 1n, False{}, Ca.ca.zero(), u}]
    case False{} Con{us.Turn{a, n, k, f, all}, rest}:
      us.Turn{a, Nat.add(n, 1n), k, f, Ca.ca.add(all, u)} <> rest

def us.turns.if(mine: Bool, first: Bool, ts: List<&2, us.Turn>, +at: Nat, +u: Ca.ca.U) -> List<&2, us.Turn>:
  match mine:
    case True{}:
      us.turns.put(first, ts, at, u)
    case False{}:
      ts

# a row taken, unless it is at or past the cut (0: no cut)
def us.acc.row(skip: Bool, a: us.Acc, r: us.Row) -> us.Acc:
  match skip a r:
    case True{} x y:
      x
    case False{} us.Acc{tot, turns} us.Row{+at, +who, +kind, +first, +u}:
      us.Acc{Ca.ca.tot.plus(tot, Ca.ca.tot.one(us.class(kind), Ca.ca.one(first, u))),
        us.turns.if(Bool.and(String.eq(kind, "turn"), String.eq(who, "main")), first, turns, at, u)}

def us.row.at(r: us.Row) -> Nat:
  match r:
    case us.Row{at, w, k, f, u}:
      at

def us.acc.maybe(m: Maybe<&2, us.Row>, +cut: Nat, a: us.Acc) -> us.Acc:
  match m:
    case Some{+r}:
      us.acc.row(Bool.and(Nat.is_gt(cut, 0n), Nat.is_ge(us.row.at(r), cut)), a, r)
    case None{}:
      a

# the lines of a file onto a day's requests, in order
def us.acc.go(ls: List<&2, String>, +cut: Nat, a: us.Acc) -> us.Acc:
  match ls:
    case []:
      a
    case l <> t:
      us.acc.go(t, cut, us.acc.maybe(us.row(l), cut, a))

def us.at.of(m: Maybe<&2, us.Row>) -> Nat:
  match m:
    case Some{r}:
      us.row.at(r)
    case None{}:
      0n

# when a file's first request was made (0: it has none)
def us.first.at(ls: List<&2, String>) -> Nat:
  match ls:
    case []:
      0n
    case l <> t:
      us.at.of(us.row(l))

# A day's files: its day number, the imported lines, mugen's own
type us.Src is Data:
  us.Src{day: U32, cc: String, own: String}

# A day read: its day number, its requests summed, the chat's turns (the
# newest first), how many of the requests are the imported lines'
type us.Day is Data:
  us.Day{day: U32, tot: Ca.ca.Tot, turns: List<&2, us.Turn>, cc: Nat}

def us.day.of(+day: U32, +cc: Nat, a: us.Acc) -> us.Day:
  match a:
    case us.Acc{t, ts}:
      us.Day{day, t, ts, cc}

# Where a day's imported lines end: a minute before mugen's own first
# (0: it has none, so they all count). A minute, since the two clocks
# differ: a transcript dates a request as its output is written, mugen as
# it reads that output (a one-turn call's, once its run has ended); the
# first request mugen kept is then never counted from the transcripts too.
def us.cut(+at: Nat) -> Nat:
  Bool.pick(Nat, Nat.is_eq(at, 0n), 0n, Nat.sub(at, U32.to_nat(60000)))

# the imported lines up to there, then mugen's own
def us.day(s: us.Src) -> us.Day:
  match s:
    case us.Src{+day, cc, own}:
      +ls = String.lines(own)
      +a = us.acc.go(String.lines(cc), us.cut(us.first.at(ls)), us.Acc{Ca.ca.tot.none(), []})
      us.day.of(day, Ca.ca.sum.reqs(Ca.ca.tot.all(us.acc.tot(a))), us.acc.go(ls, 0n, a))

def us.days.seq(xs: List<&2, us.Src>) -> List<&2, us.Day>:
  match xs:
    case []:
      []
    case x <> t:
      us.day(x) <> us.days.seq(t)

# the days read side by side: a half a parallel call, d levels deep
def us.days.par(d: Nat, +xs: List<&2, us.Src>, +n: Nat) -> List<&2, us.Day>:
  match d:
    case 0n:
      us.days.seq(xs)
    case 1n+k:
      +e = k
      +h = Nat.div(n, 2n)
      a b = us.days.par(e, List.take(&2, us.Src, xs, h), h) us.days.par(e, List.drop(&2, us.Src, xs, h), Nat.sub(n, h))
      List.append(&2, us.Day, a, b)

def us.days(+xs: List<&2, us.Src>) -> List<&2, us.Day>:
  us.days.par(4n, xs, List.length(&2, us.Src, xs))

def us.day.tot(d: us.Day) -> Ca.ca.Tot:
  match d:
    case us.Day{n, t, ts, c}:
      t

def us.day.turns(d: us.Day) -> List<&2, us.Turn>:
  match d:
    case us.Day{n, t, ts, c}:
      ts

def us.day.n(d: us.Day) -> U32:
  match d:
    case us.Day{n, t, ts, c}:
      n

# Words ------------------------------------------------------------------------

def us.padl(+w: Nat, +s: String) -> String:
  String.repeat(" ", Nat.sub(w, String.length(s))) ++ s

def us.padr(+w: Nat, +s: String) -> String:
  s ++ String.repeat(" ", Nat.sub(w, String.length(s)))

# n in units of u (1000 a k, a million an M, ...), one decimal under 100
def us.unit(+n: Nat, +u: Nat, +name: String) -> String:
  +whole = Nat.div(n, u)
  Bool.pick(String, Nat.is_lt(whole, 100n), Nat.show(whole) ++ "." ++ Nat.show(Nat.div(Nat.mod(n, u), Nat.div(u, 10n))), Nat.show(whole)) ++ name

# tokens in few characters: 532, 14.2k, 162k, 3.5M, 1.2B
def us.k(+n: Nat) -> String:
  Bool.pick(String, Nat.is_lt(n, 1000n), Nat.show(n),
    Bool.pick(String, Nat.is_lt(n, U32.to_nat(1000000)), us.unit(n, 1000n, "k"),
      Bool.pick(String, Nat.is_lt(n, U32.to_nat(1000000000)), us.unit(n, U32.to_nat(1000000), "M"), us.unit(n, U32.to_nat(1000000000), "B"))))

def us.pct(+p: Nat) -> String:
  us.padl(3n, Nat.show(p)) ++ "%"

# a share of p percent as w cells, the filled ones first
def us.bar(+p: Nat, +w: Nat) -> String:
  +n = Ca.ca.cells(p, w)
  String.repeat("\u{2588}", n) ++ String.repeat("\u{2591}", Nat.sub(w, n))

def us.hm(+at: Nat, +tz: U32) -> String:
  String.take(K.ck.clock(K.ck.local(at, tz), False{}), 5n)

# MM-DD of a day number
def us.md(+day: U32) -> String:
  String.drop(K.ck.civil(day), 5n)

def us.warm.word(w: Bool) -> String:
  match w:
    case True{}:
      "warm"
    case False{}:
      "cold"

# A call's tokens, said as its turn ends -------------------------------------------

# its first request, if the result says it (Claude Code's
# first_request_input_tokens, all of its input, and
# first_request_cache_read_input_tokens)
def us.said.start(+all: Nat, +read: Nat) -> String:
  +p = Ca.ca.pct(read, all)
  Bool.pick(String, Nat.is_eq(all, 0n), "", " \u{b7} start " ++ us.warm.word(Nat.is_ge(p, 50n)) ++ " " ++ Nat.show(p) ++ "%")

# a result's tokens: the share read from the cache and of how much, whether
# the turn began warm or cold, what was written to the cache, sent anew,
# written out
def us.said.counts(+c: Ca.ca.U, out: Nat, first: Nat, read: Nat) -> String:
  "cache " ++ Nat.show(Ca.ca.hit(c)) ++ "% read: " ++ us.k(Ca.ca.read(c)) ++ " of " ++ us.k(Ca.ca.total(c)) ++ " in"
    ++ us.said.start(first, read)
    ++ " \u{b7} " ++ us.k(Ca.ca.made(c)) ++ " written, " ++ us.k(Ca.ca.sent(c)) ++ " new \u{b7} " ++ us.k(out) ++ " out"

def us.said(+j: J.Json) -> String:
  +u = Maybe.default(&2, J.Json, J.js.field(j, "usage"), J.JObj{[]})
  +c = {Ca.ca.U{us.n(u, "input_tokens"), us.n(u, "cache_read_input_tokens"), us.n(u, "cache_creation_input_tokens")} : Ca.ca.U}
  us.said.counts(c, us.n(u, "output_tokens"), us.n(j, "first_request_input_tokens"), us.n(j, "first_request_cache_read_input_tokens"))

# --api gives usage per message, not a result for the whole turn. A
# missing response's counts must not make a partial sum look like a hit.
def us.meter.of(+j: J.Json) -> Ca.ca.Meter:
  +u = Maybe.default(&2, J.Json, J.js.field(j, "usage"), J.JObj{[]})
  +c = {Ca.ca.U{us.tok(u, "input_tokens"), us.tok(u, "cache_read_input_tokens"), us.tok(u, "cache_creation_input_tokens")} : Ca.ca.U}
  +known = Bool.and(Maybe.is_some(&2, Nat, J.js.num(u, "input_tokens")), Nat.is_gt(Ca.ca.total(c), 0n))
  Bool.pick(Ca.ca.Meter, known, Ca.ca.sample(c, us.tok(u, "output_tokens")), Ca.ca.Gap{})

def us.meter.line(m: Ca.ca.Meter) -> String:
  match m:
    case Ca.ca.Empty{}:
      ""
    case Ca.ca.Gap{}:
      "cache hit unavailable: incomplete turn usage"
    case Ca.ca.Measured{+first, all, out}:
      us.said.counts(all, out, Ca.ca.total(first), Ca.ca.read(first))

# The page ------------------------------------------------------------------------
#
# Plain text, 42 columns at most: /cache's block on the screen, and
# mugen-app's card of what mugen says (run/said.jsonl), which an iPhone
# shows 43 columns wide.

def us.start.pct(known: Bool, +f: Ca.ca.U) -> String:
  match known:
    case True{}:
      us.pct(Ca.ca.hit(f))
    case False{}:
      "   ?"

def us.start.word(known: Bool, +f: Ca.ca.U) -> String:
  match known:
    case True{}:
      us.warm.word(Ca.ca.warm(f)) ++ ": " ++ us.k(Ca.ca.read(f)) ++ " of " ++ us.k(Ca.ca.total(f))
    case False{}:
      "it began the day before"

# the last turn: its first request, then all of them, a bar each
def us.now(m: Maybe<&2, us.Turn>, +tz: U32) -> List<&2, String>:
  match m:
    case Some{us.Turn{+at, +n, +k, +f, +all}}:
      ["now    last turn " ++ us.md(K.ck.local_day(at, tz)) ++ " " ++ us.hm(at, tz) ++ ", " ++ Nat.show(n) ++ Bool.pick(String, Nat.is_eq(n, 1n), " request", " requests"),
       " start " ++ us.bar(Bool.pick(Nat, k, Ca.ca.hit(f), 0n), 10n) ++ us.start.pct(k, f) ++ " " ++ us.start.word(k, f),
       " whole " ++ us.bar(Ca.ca.hit(all), 10n) ++ us.pct(Ca.ca.hit(all)) ++ " " ++ us.k(Ca.ca.read(all)) ++ " of " ++ us.k(Ca.ca.total(all))]
    case None{}:
      ["now    no turn of the chat's in these days"]

# A row of the turns: when it began; its first request's share and whether
# that is warm; the share of all its requests, how many, their input
def us.turn.row(t: us.Turn, +tz: U32) -> String:
  match t:
    case us.Turn{+at, +n, +k, +f, +all}:
      " " ++ us.md(K.ck.local_day(at, tz)) ++ " " ++ us.hm(at, tz) ++ "  " ++ us.start.pct(k, f) ++ " " ++ us.padr(4n, Bool.pick(String, k, us.warm.word(Ca.ca.warm(f)), ""))
        ++ "  " ++ us.padl(5n, us.pct(Ca.ca.hit(all))) ++ us.padl(5n, Nat.show(n)) ++ us.padl(7n, us.k(Ca.ca.total(all)))

def us.turn.head() -> String:
  " " ++ us.padr(11n, "turns") ++ "  " ++ us.padr(9n, "start") ++ "  " ++ us.padl(5n, "whole") ++ us.padl(5n, "reqs") ++ us.padl(7n, "input")

def us.turn.rows(ts: List<&2, us.Turn>, +tz: U32) -> List<&2, String>:
  match ts:
    case []:
      []
    case t <> rest:
      us.turn.row(t, tz) <> us.turn.rows(rest, tz)

# the chat's turns of the days (the newest day first), the newest first
def us.turns.all(ds: List<&2, us.Day>) -> List<&2, us.Turn>:
  match ds:
    case []:
      []
    case d <> rest:
      List.append(&2, us.Turn, us.day.turns(d), us.turns.all(rest))

# a sum's hit rate, or a dash where it has no request
def us.sum.pct(+s: Ca.ca.Sum) -> String:
  Bool.pick(String, Nat.is_eq(Ca.ca.sum.reqs(s), 0n), "-", Nat.show(Ca.ca.hit(Ca.ca.sum.u(s))) ++ "%")

# the starts that were warm, of how many
def us.sum.warm(+s: Ca.ca.Sum) -> String:
  Bool.pick(String, Nat.is_eq(Ca.ca.sum.starts(s), 0n), "-", Nat.show(Ca.ca.sum.warm(s)) ++ "/" ++ Nat.show(Ca.ca.sum.starts(s)))

# A row of the days: its name; the chat's turns that began warm, as a bar
# and as n of m; then the share read of all its requests, of the chat's
# turns, of mugen's own calls (summaries, goal checks), of the agents'
def us.tot.row(+name: String, +t: Ca.ca.Tot) -> String:
  +chat = Ca.ca.tot.chat(t)
  us.padr(6n, name) ++ us.bar(Ca.ca.pct(Ca.ca.sum.warm(chat), Ca.ca.sum.starts(chat)), 6n) ++ us.padl(9n, us.sum.warm(chat))
    ++ us.padl(5n, us.sum.pct(Ca.ca.tot.all(t))) ++ us.padl(5n, us.sum.pct(chat)) ++ us.padl(5n, us.sum.pct(Ca.ca.tot.sums(t))) ++ us.padl(6n, us.sum.pct(Ca.ca.tot.agents(t)))

def us.tot.head() -> String:
  us.padr(6n, "days") ++ us.padr(15n, "began warm") ++ us.padl(5n, "all") ++ us.padl(5n, "chat") ++ us.padl(5n, "sums") ++ us.padl(6n, "agent")

def us.day.rows(ds: List<&2, us.Day>) -> List<&2, String>:
  match ds:
    case []:
      []
    case us.Day{+n, +t, ts, c} <> rest:
      List.append(&2, String, Bool.pick(List<&2, String>, Nat.is_eq(Ca.ca.sum.reqs(Ca.ca.tot.all(t)), 0n), [], [us.tot.row(us.md(n), t)]), us.day.rows(rest))

def us.tot.sum(ds: List<&2, us.Day>, +acc: Ca.ca.Tot) -> Ca.ca.Tot:
  match ds:
    case []:
      acc
    case d <> rest:
      us.tot.sum(rest, Ca.ca.tot.plus(acc, us.day.tot(d)))

# how many days have a request
def us.days.with(ds: List<&2, us.Day>, +n: Nat) -> Nat:
  match ds:
    case []:
      n
    case d <> rest:
      us.days.with(rest, Nat.add(n, Bool.pick(Nat, Nat.is_eq(Ca.ca.sum.reqs(Ca.ca.tot.all(us.day.tot(d))), 0n), 0n, 1n)))

# how many of the days' requests are the imported lines'
def us.days.cc(ds: List<&2, us.Day>, +n: Nat) -> Nat:
  match ds:
    case []:
      n
    case us.Day{d, t, ts, c} <> rest:
      us.days.cc(rest, Nat.add(n, c))

# where the requests are from: mugen's own lines, Claude Code's transcripts
def us.from(+all: Nat, +cc: Nat) -> List<&2, String>:
  Bool.pick(List<&2, String>, Nat.is_eq(cc, 0n), ["All kept by mugen as they were made."],
    Bool.pick(List<&2, String>, Nat.is_eq(cc, all), ["All from Claude Code's transcripts", "(usage-import); none kept by mugen yet."],
      [Nat.show(Nat.sub(all, cc)) ++ " kept by mugen as they were made,", Nat.show(cc) ++ " from Claude Code's transcripts."]))

def us.none.text(+n: Nat) -> String:
  "cache: no request kept in the last " ++ Nat.show(n) ++ " days (run/usage has none). mugen keeps each from 0.35.0 on; `nix run github:hhefesto/mugen#usage-import` reads the ones before from Claude Code's transcripts."

def us.page.of(none: Bool, +now: Nat, +tz: U32, +ds: List<&2, us.Day>, +n: Nat) -> String:
  match none:
    case True{}:
      us.none.text(n)
    case False{}:
      +turns = us.turns.all(ds)
      +tot = us.tot.sum(ds, Ca.ca.tot.none())
      +all = Ca.ca.tot.all(tot)
      +with = us.days.with(ds, 0n)
      String.join(List.concat(&2, String, [
        ["cache: input read from the prompt cache",
         "instead of sent anew \u{b7} " ++ us.md(K.ck.local_day(now, tz)) ++ " " ++ us.hm(now, tz),
         ""],
        us.now(List.head(&2, us.Turn, turns), tz),
        ["",
         us.turn.head()],
        us.turn.rows(List.take(&2, us.Turn, turns, 8n), tz),
        ["",
         us.tot.head()],
        us.day.rows(ds),
        [us.tot.row("total", tot),
         "",
         us.k(Ca.ca.total(Ca.ca.sum.u(all))) ++ " input tokens in " ++ Nat.show(Ca.ca.sum.reqs(all)) ++ " requests,",
         Nat.show(with) ++ Bool.pick(String, Nat.is_eq(with, 1n), " day: ", " days: ") ++ us.k(Ca.ca.read(Ca.ca.sum.u(all))) ++ " read from the cache,",
         us.k(Ca.ca.made(Ca.ca.sum.u(all))) ++ " written to it, " ++ us.k(Ca.ca.sent(Ca.ca.sum.u(all))) ++ " with neither."],
        us.from(Ca.ca.sum.reqs(all), us.days.cc(ds, 0n)),
        ["",
         "start: a turn's first request, which finds",
         "the cache warm (half or more of it read)",
         "or cold; those after read what it wrote.",
         "began warm: the chat's turns that did.",
         "all, chat, sums (summaries, goal checks),",
         "agent: the share of their input read.",
         "/cache N shows N days."]]), "\n")

# the page of the days read (the newest first), n days asked
def us.page(+now: Nat, +tz: U32, +ds: List<&2, us.Day>, +n: Nat) -> String:
  us.page.of(Nat.is_eq(us.days.with(ds, 0n), 0n), now, tz, ds, n)

# Files ------------------------------------------------------------------------

def us.dir(+run: String) -> String:
  run ++ "/usage"

def us.file(+run: String, +day: U32) -> String:
  us.dir(run) ++ "/" ++ K.ck.civil(day) ++ ".jsonl"

def us.file.cc(+run: String, +day: U32) -> String:
  us.dir(run) ++ "/" ++ K.ck.civil(day) ++ ".cc.jsonl"

def us.text.got(r: Result<&1, &1, U32 & String, String>) -> String:
  match r:
    case Done{t}:
      t
    case Fail{e}:
      ""

# the files of n days back from `day`, the newest first
def us.load(n: Nat, +run: String, +day: U32) -> IO(List<&2, us.Src>):
  match n:
    case 0n:
      IO.pure(List<&2, us.Src>, [])
    case 1n+k:
      do IO<List<&2, us.Src>>:
        cc : Result<&1, &1, U32 & String, String> <- S.mu.read_file(us.file.cc(run, day))
        own : Result<&1, &1, U32 & String, String> <- S.mu.read_file(us.file(run, day))
        rest : List<&2, us.Src> <- us.load(k, run, (day - 1 : U32))
        return us.Src{day, us.text.got(cc), us.text.got(own)} <> rest

# how many days /cache shows: what is asked (1 to 400), else 7
def us.span(+arg: String) -> Nat:
  +n = Maybe.default(&2, Nat, Nat.read(arg), 7n)
  Bool.pick(Nat, Nat.is_eq(n, 0n), 7n, Nat.min(400n, n))

# the page of the last n days
def us.report(+run: String, +n: Nat) -> IO(String):
  do IO<String>:
    +now : Nat <- S.mu.wall()
    +tz : U32 <- S.mu.tzoff(now)
    +srcs : List<&2, us.Src> <- us.load(n, run, K.ck.local_day(now, tz))
    return us.page(now, tz, us.days(srcs), n)

# Keeping ------------------------------------------------------------------------

def us.append.again(r: Result<&1, &1, U32 & String, Nat>, +run: String, +path: String, +line: String) -> IO(Unit):
  match r:
    case Done{n}:
      IO.pure(Unit, Unit{})
    case Fail{e}:
      do IO<Unit>:
        m : Result<&1, &1, U32 & String, Unit> <- S.mu.mkdirs(us.dir(run))
        a : Result<&1, &1, U32 & String, Nat> <- S.mu.append(path, line, 0)
        return Unit{}

# a request's line at the end of its day's file (the directory made at the
# first)
def us.keep(+run: String, +who: String, +kind: String, +call: String, +model: String, +first: Bool, +u: Ca.ca.U) -> IO(Unit):
  do IO<Unit>:
    +now : Nat <- S.mu.wall()
    tz : U32 <- S.mu.tzoff(now)
    +path : String = us.file(run, K.ck.local_day(now, tz))
    +line : String = us.line(now, who, kind, call, model, first, u)
    r : Result<&1, &1, U32 & String, Nat> <- S.mu.append(path, line, 0)
    us.append.again(r, run, path, line)

def us.keep.if(go: Bool, +run: String, +who: String, +kind: String, +call: String, +model: String, +first: Bool, +u: Ca.ca.U) -> IO(Unit):
  match go:
    case True{}:
      us.keep(run, who, kind, call, model, first, u)
    case False{}:
      IO.pure(Unit, Unit{})

# the tokens a message or a result says (its usage)
def us.u.of(+j: J.Json) -> Ca.ca.U:
  +u = Maybe.default(&2, J.Json, J.js.field(j, "usage"), J.JObj{[]})
  Ca.ca.U{us.n(u, "input_tokens"), us.n(u, "cache_read_input_tokens"), us.n(u, "cache_creation_input_tokens")}

# an output event of Claude Code's (an assistant event: its message, its
# session), kept as a request if its message is another than the last
# kept (an event a content block, each with the request's tokens) and says
# its tokens (agy's says none)
def us.keep.event(+run: String, +who: String, +kind: String, +last: String, +j: J.Json) -> IO(Unit):
  +m = Maybe.default(&2, J.Json, J.js.field(j, "message"), J.JObj{[]})
  +id = us.s(m, "id")
  +u = us.u.of(m)
  us.keep.if(Bool.and(Bool.not(String.eq(id, last)), Nat.is_gt(Ca.ca.total(u), 0n)), run, who, kind, String.take(us.s(j, "session_id"), 8n), us.s(m, "model"), String.is_empty(last), u)

# a result's tokens kept as one request (agy's: its events say none)
def us.keep.result(+run: String, +who: String, +kind: String, +model: String, +j: J.Json) -> IO(Unit):
  +u = us.u.of(j)
  us.keep.if(Nat.is_gt(Ca.ca.total(u), 0n), run, who, kind, String.take(us.s(j, "session_id"), 8n), model, True{}, u)

# A run read whole (a call of one turn: a summary, a goal's check): its
# requests kept, each output event's message once; with none kept (agy's
# events say no tokens), a result's tokens are, as one request.

# the message kept last ("" none yet), how many were kept
type us.Kp is Data:
  us.Kp{last: String, n: Nat}

def us.kp.last(k: us.Kp) -> String:
  match k:
    case us.Kp{l, n}:
      l

def us.kp.n(k: us.Kp) -> Nat:
  match k:
    case us.Kp{l, n}:
      n

def us.out.id(+j: J.Json) -> String:
  us.s(Maybe.default(&2, J.Json, J.js.field(j, "message"), J.JObj{[]}), "id")

def us.out.kept(+j: J.Json, +last: String) -> Bool:
  Bool.and(Bool.not(String.eq(us.out.id(j), last)), Nat.is_gt(Ca.ca.total(us.u.of(Maybe.default(&2, J.Json, J.js.field(j, "message"), J.JObj{[]}))), 0n))

def us.kp.next(kept: Bool, +j: J.Json, +last: String, +n: Nat) -> us.Kp:
  match kept:
    case True{}:
      us.Kp{us.out.id(j), Nat.add(n, 1n)}
    case False{}:
      us.Kp{last, n}

# 0 an output event, 1 a result, 2 another line
def us.out.kind(+j: J.Json) -> Nat:
  +ty = us.s(j, "type")
  Bool.pick(Nat, String.eq(ty, "assistant"), 0n, Bool.pick(Nat, String.eq(ty, "result"), 1n, 2n))

def us.keep.line(k: Nat, +j: J.Json, +run: String, +who: String, +kind: String, +model: String, +last: String, +n: Nat) -> IO(us.Kp):
  match k:
    case 0n:
      IO.bind(Unit, us.Kp, us.keep.event(run, who, kind, last, j), x => IO.pure(us.Kp, us.kp.next(us.out.kept(j, last), j, last, n)))
    case 1n:
      IO.bind(Unit, us.Kp, Bool.pick(IO(Unit), Nat.is_eq(n, 0n), us.keep.result(run, who, kind, model, j), IO.pure(Unit, Unit{})), x => IO.pure(us.Kp, us.Kp{last, n}))
    case _:
      IO.pure(us.Kp, us.Kp{last, n})

def us.keep.out.go(ls: List<&2, String>, +run: String, +who: String, +kind: String, +model: String, +last: String, +n: Nat) -> IO(Unit):
  match ls:
    case []:
      IO.pure(Unit, Unit{})
    case l <> t:
      +j = Maybe.default(&2, J.Json, J.js.read(l), J.JObj{[]})
      do IO<Unit>:
        +kp : us.Kp <- us.keep.line(us.out.kind(j), j, run, who, kind, model, last, n)
        us.keep.out.go(t, run, who, kind, model, us.kp.last(kp), us.kp.n(kp))

def us.keep.out(+run: String, +who: String, +kind: String, +model: String, +out: String) -> IO(Unit):
  us.keep.out.go(String.lines(out), run, who, kind, model, "", 0n)

# whose a call of one turn is, by its control files' name ("" a summary's):
# a summary (run/compact.L.I), else a goal's check
def us.once.kind(+ctl: String) -> String:
  Bool.pick(String, Bool.or(String.is_empty(ctl), String.contains(ctl, "/compact.")), "sum", "check")

# a path's last name
def us.base.go(s: String, +acc: String) -> String:
  match s:
    case SNil{}:
      String.reverse(acc)
    case SCon{Chr{47}, t}:
      us.base.go(t, "")
    case SCon{c, t}:
      us.base.go(t, SCon{c, acc})

def us.base(+path: String) -> String:
  us.base.go(path, "")

# A request by curl (`mugen --api`), kept from the API's answer (its body:
# a message, with its usage): whose it is by the call's control files' name
# (run/main the chat's, where a goal's check counts as a turn; run/compact.L.I
# a summary's; else an agent's)
def us.keep.api(+run: String, +ctl: String, +model: String, +first: Bool, +body: String) -> IO(Unit):
  +j = Maybe.default(&2, J.Json, J.js.read(body), J.JObj{[]})
  +u = us.u.of(j)
  +name = us.base(ctl)
  +sum = Bool.or(String.is_empty(name), String.starts_with(name, "compact."))
  +mine = Bool.or(sum, String.eq(name, "main"))
  us.keep.if(Nat.is_gt(Ca.ca.total(u), 0n), run, Bool.pick(String, mine, "main", name), Bool.pick(String, sum, "sum", Bool.pick(String, mine, "turn", "agent")),
    String.take(String.drop(us.s(j, "id"), 4n), 8n), model, Bool.or(sum, first), u)

# A Gemini Developer REST API request by curl (GeminiApi.bend), kept from
# usageMetadata (promptTokenCount - cachedContentTokenCount, cached, 0)
def us.keep.gapi(+run: String, +ctl: String, +model: String, +body: String) -> IO(Unit):
  +t = Ga.ga.usage(body)
  +u = {Ca.ca.U{Ga.ga.toks.sent(t), Ga.ga.toks.read(t), 0n} : Ca.ca.U}
  +name = us.base(ctl)
  +sum = Bool.or(String.is_empty(name), String.starts_with(name, "compact."))
  +mine = Bool.or(sum, String.eq(name, "main"))
  us.keep.if(Nat.is_gt(Ca.ca.total(u), 0n), run, Bool.pick(String, mine, "main", name), Bool.pick(String, sum, "sum", Bool.pick(String, mine, "turn", "agent")),
    "", model, True{}, u)
