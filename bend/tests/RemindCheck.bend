
import Base
import ../Clock.bend as C
import ../Remind.bend as Rd

# Reminders (Remind.bend): the times as written (from now, the next time of
# day, a local day and time; what names none), a /remind's words, the file
# read back as written, the due and the later, a cancel, the texts. The
# clock is fixed: now is 2026-11-22 10:41:00 in Mexico City (UTC-6: tz
# 1440 - 360), so each answer is a local time. Prints a FAIL line a case
# that fails, then PASS: n / m.

type T is Data:
  T{name: String, got: String, want: String}

def now() -> Nat:
  C.ck.parse("2026-11-22T16:41:00.000Z")

def tz() -> U32:
  1080

def at(m: Maybe<&2, Nat>) -> String:
  match m:
    case Some{+a}:
      Rd.rd.hhmm(a, tz())
    case None{}:
      "none"

def w(+s: String) -> String:
  at(Rd.rd.when(s, now(), tz()))

def p(+s: String) -> String:
  +x = Rd.rd.split(s)
  "[" ++ Rd.rd.p.when(x) ++ "] [" ++ Rd.rd.p.text(x) ++ "]"

def ids(rs: List<&2, Rd.rd.R>) -> String:
  match rs:
    case []:
      ""
    case r <> t:
      U32.show(Rd.rd.r.id(r)) ++ " " ++ ids(t)

def f0() -> Rd.rd.F:
  +n = now()
  Rd.rd.add(Rd.rd.add(Rd.rd.add(Rd.rd.empty(), Nat.add(n, 3600000n), n, "mugen", "hub names"), Nat.sub(n, 60000n), n, "you", "past one"), Nat.add(n, 60000n), n, "mugen", "soon")

def cases() -> List<&2, T>:
  +n = now()
  +f = f0()
  +back = Rd.rd.read(Rd.rd.write(f))
  [T{"+90m", w("+90m"), "2026-11-22 12:11"},
   T{"2h", w("2h"), "2026-11-22 12:41"},
   T{"1d", w("1d"), "2026-11-23 10:41"},
   T{"30s", w("+30s"), "2026-11-22 10:41"},
   T{"HH:MM still today", w("23:05"), "2026-11-22 23:05"},
   T{"HH:MM tomorrow", w("01:20"), "2026-11-23 01:20"},
   T{"H:MM", w("9:30"), "2026-11-23 09:30"},
   T{"a day and a time", w("2026-11-23 01:20"), "2026-11-23 01:20"},
   T{"ISO's T", w("2026-12-01T08:00"), "2026-12-01 08:00"},
   T{"MM-DD this year", w("12-24 18:00"), "2026-12-24 18:00"},
   T{"no unit", w("+90"), "none"},
   T{"a word", w("tomorrow"), "none"},
   T{"25:00", w("25:00"), "none"},
   T{"13th month", w("2026-13-01 10:00"), "none"},
   T{"empty", w(""), "none"},
   T{"split: one word", p("+2h check the hub"), "[+2h] [check the hub]"},
   T{"split: a day and a time", p("2026-11-23 01:20 retry the names"), "[2026-11-23 01:20] [retry the names]"},
   T{"split: a time alone", p("01:20 retry"), "[01:20] [retry]"},
   T{"soonest first", ids(Rd.rd.f.rs(f)), "2 3 1 "},
   T{"next number", U32.show(Rd.rd.f.next(f)), "4"},
   T{"read back as written", Rd.rd.write(back), Rd.rd.write(f)},
   T{"not JSON: none", ids(Rd.rd.f.rs(Rd.rd.read("{oops"))), ""},
   T{"due", ids(Rd.rd.due(Rd.rd.f.rs(f), n)), "2 "},
   T{"later", ids(Rd.rd.later(Rd.rd.f.rs(f), n)), "3 1 "},
   T{"cancel", ids(Rd.rd.drop(Rd.rd.f.rs(f), 3)), "2 1 "},
   T{"is", Bool.pick(String, Rd.rd.is(Rd.rd.f.rs(f), 1), "yes", "no"), "yes"},
   T{"is not", Bool.pick(String, Rd.rd.is(Rd.rd.f.rs(f), 9), "yes", "no"), "no"},
   T{"left", Rd.rd.left(Nat.add(n, 52680000n), n), "in 14 h 38 min"},
   T{"left: minutes", Rd.rd.left(Nat.add(n, 300000n), n), "in 5 min"},
   T{"left: hours", Rd.rd.left(Nat.add(n, 7200000n), n), "in 2 h"},
   T{"say", Rd.rd.say(Rd.rd.R{7, Nat.add(n, 3600000n), n, "mugen", "retry the hub names"}, tz()),
     "(mugen, not the user) Reminder #7, for 2026-11-22 11:41, set 2026-11-22 10:41 by mugen: retry the hub names"},
   T{"say: the user's", Rd.rd.say(Rd.rd.R{8, n, n, "you", "call"}, tz()), "(mugen, not the user) Reminder #8, for 2026-11-22 10:41, set 2026-11-22 10:41 by the user: call"},
   T{"list", Rd.rd.list(Rd.rd.later(Rd.rd.f.rs(f), n), n, tz()), "Reminders:\n#3 2026-11-22 10:42 (in 1 min, mugen's): soon\n#1 2026-11-22 11:41 (in 1 h, mugen's): hub names"},
   T{"list: none", Rd.rd.list([], n, tz()), "No reminders. /remind WHEN TEXT sets one (/help remind)."},
   T{"set: past", U32.show(U32.from_nat(Rd.rd.set.k(Some{Nat.sub(n, 1n)}, n, "x"))), "1"},
   T{"set: no text", U32.show(U32.from_nat(Rd.rd.set.k(Some{Nat.add(n, 1n)}, n, "  "))), "2"},
   T{"set: ok", U32.show(U32.from_nat(Rd.rd.set.k(Some{Nat.add(n, 1n)}, n, "x"))), "3"},
   T{"set: no time", U32.show(U32.from_nat(Rd.rd.set.k(None{}, n, "x"))), "0"}]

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
