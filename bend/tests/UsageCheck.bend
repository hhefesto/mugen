
import Base
import ../Clock.bend as C
import ../Json.bend as J
import ../Cache.bend as Ca
import ../Usage.bend as U
import ../tools/UsageImport.bend as I

# The prompt cache (Cache.bend, Usage.bend, tools/UsageImport.bend): the
# share read and its bounds, a turn's start warm or cold, the tokens in few
# characters, the bar; a request's line read back as written; whose a
# request is; a day's requests summed, the imported ones only up to where
# mugen's own start; the chat's turns; the line said after a turn; the
# page, whole; how many days /cache shows; the import's fields read as
# requests (a message's blocks one request, the first after a prompt, a
# summary's, a goal check's, an agent's). The clock is fixed: now is
# 2026-12-06 19:40 in Mexico City (UTC-6: tz 1440 - 360). Prints a FAIL
# line a case that fails, then PASS: n / m.

type T is Data:
  T{name: String, got: String, want: String}

def now() -> Nat:
  C.ck.parse("2026-12-07T01:40:00.000Z")

def tz() -> U32:
  1080

def yes(b: Bool) -> String:
  match b:
    case True{}:
      "yes"
    case False{}:
      "no"

def u(+s: Nat, +r: Nat, +m: Nat) -> Ca.ca.U:
  Ca.ca.U{s, r, m}

# a request's line at a UTC date
def ln(+date: String, +who: String, +kind: String, first: Bool, +s: Nat, +r: Nat, +m: Nat) -> String:
  U.us.line(C.ck.parse(date), who, kind, "c0ffee12", "claude-opus-5-5", first, u(s, r, m))

def row(m: Maybe<&2, U.us.Row>) -> String:
  match m:
    case Some{U.us.Row{at, who, kind, first, Ca.ca.U{s, r, m}}}:
      C.ck.iso(at) ++ " " ++ who ++ " " ++ kind ++ " " ++ yes(first) ++ " " ++ Nat.show(s) ++ " " ++ Nat.show(r) ++ " " ++ Nat.show(m)
    case None{}:
      "none"

def sum(s: Ca.ca.Sum) -> String:
  match s:
    case Ca.ca.Sum{n, Ca.ca.U{s, r, m}, st, w, Ca.ca.U{fs, fr, fm}}:
      Nat.show(n) ++ " reqs " ++ Nat.show(s) ++ "/" ++ Nat.show(r) ++ "/" ++ Nat.show(m) ++ ", " ++ Nat.show(w) ++ " of " ++ Nat.show(st) ++ " warm " ++ Nat.show(fs) ++ "/" ++ Nat.show(fr) ++ "/" ++ Nat.show(fm)

def tot(t: Ca.ca.Tot) -> String:
  match t:
    case Ca.ca.Tot{c, s, a}:
      "chat " ++ sum(c) ++ "; sums " ++ sum(s) ++ "; agents " ++ sum(a)

def turns(ts: List<&2, U.us.Turn>) -> String:
  match ts:
    case []:
      ""
    case U.us.Turn{+at, n, k, f, all} <> rest:
      U.us.hm(at, tz()) ++ " " ++ Nat.show(n) ++ " " ++ yes(k) ++ " " ++ Nat.show(Ca.ca.hit(f)) ++ " " ++ Nat.show(Ca.ca.hit(all)) ++ "; " ++ turns(rest)

# 12-06: four imported lines (the last two are mugen's own first two as
# the transcripts date them, one of them before mugen's: not counted, being
# within a minute of where mugen's own start), then mugen's own: a cold turn of three requests, a summary,
# an agent's two, a warm turn of one
def cc6() -> String:
  ln("2026-12-06T15:00:00.000Z", "main", "turn", True{}, 2n, 900n, 100n)
    ++ ln("2026-12-06T15:00:05.000Z", "main", "turn", False{}, 2n, 1000n, 50n)
    ++ ln("2026-12-06T19:59:58.000Z", "main", "turn", True{}, 2n, 4658n, 49770n)
    ++ ln("2026-12-06T20:00:01.000Z", "main", "turn", False{}, 2n, 54428n, 2608n)

def own6() -> String:
  ln("2026-12-06T20:00:00.000Z", "main", "turn", True{}, 2n, 4658n, 49770n)
    ++ ln("2026-12-06T20:00:09.000Z", "main", "turn", False{}, 2n, 54428n, 2608n)
    ++ ln("2026-12-06T20:00:20.000Z", "main", "sum", True{}, 2n, 18366n, 656n)
    ++ ln("2026-12-06T20:00:30.000Z", "RoughJay", "agent", True{}, 2n, 0n, 78253n)
    ++ ln("2026-12-06T20:00:40.000Z", "RoughJay", "agent", False{}, 2n, 78253n, 4071n)
    ++ ln("2026-12-06T20:00:50.000Z", "main", "turn", False{}, 2n, 57036n, 1000n)
    ++ ln("2026-12-07T01:30:00.000Z", "main", "turn", True{}, 2n, 57638n, 5363n)
    ++ "not a line\n"

# 12-05: imported lines alone: a turn that began the day before, a check
def cc5() -> String:
  ln("2026-12-05T07:00:00.000Z", "main", "turn", False{}, 2n, 30000n, 10n)
    ++ ln("2026-12-05T08:00:00.000Z", "main", "check", True{}, 2n, 0n, 60000n)

def day6() -> U32:
  C.ck.local_day(now(), tz())

def d6() -> U.us.Day:
  U.us.day(U.us.Src{day6(), cc6(), own6()})

def d5() -> U.us.Day:
  U.us.day(U.us.Src{(day6() - 1 : U32), cc5(), ""})

def srcs() -> List<&2, U.us.Src>:
  [U.us.Src{day6(), cc6(), own6()}, U.us.Src{(day6() - 1 : U32), cc5(), ""}, U.us.Src{(day6() - 2 : U32), "", ""}]

def days() -> List<&2, U.us.Day>:
  U.us.days(srcs())

def dstr(ds: List<&2, U.us.Day>) -> String:
  match ds:
    case []:
      ""
    case U.us.Day{+n, t, ts, c} <> rest:
      U.us.md(n) ++ " " ++ tot(t) ++ " | " ++ turns(ts) ++ " | " ++ Nat.show(c) ++ "\n" ++ dstr(rest)

def dnames(ds: List<&2, U.us.Day>) -> String:
  match ds:
    case []:
      ""
    case U.us.Day{+n, t, ts, c} <> rest:
      U.us.md(n) ++ " " ++ dnames(rest)

def cc.of(d: U.us.Day) -> String:
  match d:
    case U.us.Day{n, t, ts, c}:
      Nat.show(c)

# a turn's result, as Claude Code says it
def res() -> J.Json:
  Maybe.default(&2, J.Json, J.js.read("{\"type\":\"result\",\"usage\":{\"input_tokens\":40,\"cache_creation_input_tokens\":191612,\"cache_read_input_tokens\":3436909,\"output_tokens\":10957},\"first_request_input_tokens\":169717,\"first_request_cache_read_input_tokens\":3144}"), J.JNull{})

def res.old() -> J.Json:
  Maybe.default(&2, J.Json, J.js.read("{\"type\":\"result\",\"usage\":{\"input_tokens\":2,\"cache_creation_input_tokens\":595,\"cache_read_input_tokens\":3900,\"output_tokens\":30}}"), J.JNull{})

def tab() -> String:
  "\t"

def f(xs: List<&2, String>) -> String:
  String.join(xs, tab()) ++ "\n"

# the fields of four sessions: a turn's (a message of two blocks, tool
# results, another message, a prompt, a third message, an output with no
# tokens), a summary's, a goal check's, an agent's
def fields() -> String:
  f(["u", "2026-12-06T20:00:00.000Z", "aaaaaaaa-1", "main", "1", "0"])
    ++ f(["s", "", "aaaaaaaa-1", "main", "10", "0"])
    ++ f(["a", "2026-12-06T20:00:02.000Z", "aaaaaaaa-1", "main", "msg_1", "claude-opus-5-5", "2", "4658", "49770"])
    ++ f(["a", "2026-12-06T20:00:03.000Z", "aaaaaaaa-1", "main", "msg_1", "claude-opus-5-5", "2", "4658", "49770"])
    ++ f(["u", "2026-12-06T20:00:04.000Z", "aaaaaaaa-1", "main", "0", "0"])
    ++ f(["a", "2026-12-06T20:00:05.000Z", "aaaaaaaa-1", "main", "msg_2", "claude-opus-5-5", "2", "54428", "2608"])
    ++ f(["u", "2026-12-06T20:01:00.000Z", "aaaaaaaa-1", "main", "1", "0"])
    ++ f(["a", "2026-12-06T20:01:02.000Z", "aaaaaaaa-1", "main", "msg_3", "claude-opus-5-5", "2", "57036", "1000"])
    ++ f(["a", "2026-12-06T20:01:03.000Z", "aaaaaaaa-1", "main", "msg_4", "<synthetic>", "0", "0", "0"])
    ++ f(["u", "2026-12-07T06:30:00.000Z", "bbbbbbbb-2", "main", "1", "1"])
    ++ f(["s", "", "bbbbbbbb-2", "main", "0", "0"])
    ++ f(["a", "2026-12-07T06:30:01.000Z", "bbbbbbbb-2", "main", "msg_5", "claude-haiku-5-5", "2", "18366", "656"])
    ++ f(["u", "2026-12-07T06:31:00.000Z", "cccccccc-3", "main", "1", "0"])
    ++ f(["s", "", "cccccccc-3", "main", "0", "1"])
    ++ f(["a", "2026-12-07T06:31:01.000Z", "cccccccc-3", "main", "msg_6", "claude-opus-5-5", "2", "0", "60000"])
    ++ f(["u", "2026-12-07T06:32:00.000Z", "dddddddd-4", "RoughJay", "1", "0"])
    ++ f(["a", "2026-12-07T06:32:01.000Z", "dddddddd-4", "RoughJay", "msg_7", "claude-opus-5-5", "2", "0", "78253"])

def outs(os: List<&2, I.ui.Out>) -> String:
  match os:
    case []:
      ""
    case I.ui.Out{day, line} <> rest:
      C.ck.civil(day) ++ " " ++ line ++ outs(rest)

# the longest of some lines
def widest(ls: List<&2, String>, +w: Nat) -> Nat:
  match ls:
    case []:
      w
    case l <> t:
      widest(t, Nat.max(w, String.length(l)))

def page() -> String:
  U.us.page(now(), tz(), days(), 3n)

def page.want() -> String:
  String.join([
    "cache: input read from the prompt cache",
    "instead of sent anew · 12-06 19:40",
    "",
    "now    last turn 12-06 19:30, 1 request",
    " start █████████░ 91% warm: 57.6k of 63.0k",
    " whole █████████░ 91% 57.6k of 63.0k",
    "",
    " turns        start      whole reqs  input",
    " 12-06 19:30   91% warm    91%    1  63.0k",
    " 12-06 14:00    8% cold    68%    3   169k",
    " 12-06 09:00   89% warm    92%    2   2.0k",
    " 12-05 01:00     ?         99%    1  30.0k",
    "",
    "days  began warm       all chat sums agent",
    "12-06 ███░░░      2/3  65%  74%  96%   48%",
    "12-05 ░░░░░░        -  33%  99%   0%     -",
    "total ███░░░      2/3  59%  77%  23%   48%",
    "",
    "504k input tokens in 11 requests,",
    "2 days: 302k read from the cache,",
    "201k written to it, 22 with neither.",
    "7 kept by mugen as they were made,",
    "4 from Claude Code's transcripts.",
    "",
    "start: a turn's first request, which finds",
    "the cache warm (half or more of it read)",
    "or cold; those after read what it wrote.",
    "began warm: the chat's turns that did.",
    "all, chat, sums (summaries, goal checks),",
    "agent: the share of their input read.",
    "/cache N shows N days."], "\n")

def cases() -> List<&2, T>:
  [T{"pct: of nothing", Nat.show(Ca.ca.pct(0n, 0n)), "0"},
   T{"pct: rounded down", Nat.show(Ca.ca.pct(2n, 3n)), "66"},
   T{"pct: all", Nat.show(Ca.ca.pct(5n, 5n)), "100"},
   T{"pct: never past 100", Nat.show(Ca.ca.pct(7n, 5n)), "100"},
   T{"total", Nat.show(Ca.ca.total(u(2n, 18366n, 656n))), "19024"},
   T{"hit", Nat.show(Ca.ca.hit(u(2n, 18366n, 656n))), "96"},
   T{"hit: billions", Nat.show(Ca.ca.hit(u(176820n, U32.to_nat(4000000000), U32.to_nat(267442762)))), "93"},
   T{"cold", yes(Ca.ca.warm(u(2n, 4658n, 49770n))), "no"},
   T{"warm", yes(Ca.ca.warm(u(2n, 57638n, 5363n))), "yes"},
   T{"warm: half", yes(Ca.ca.warm(u(0n, 50n, 50n))), "yes"},
   T{"add", Nat.show(Ca.ca.total(Ca.ca.add(u(1n, 2n, 3n), u(10n, 20n, 30n)))), "66"},
   T{"k: under a thousand", U.us.k(999n), "999"},
   T{"k: a thousand", U.us.k(1000n), "1.0k"},
   T{"k: thousands", U.us.k(14250n), "14.2k"},
   T{"k: a hundred thousand", U.us.k(162100n), "162k"},
   T{"k: millions", U.us.k(U32.to_nat(3549000)), "3.5M"},
   T{"k: billions", U.us.k(Nat.mul(U32.to_nat(1290000000), 10n)), "12.9B"},
   T{"bar: none", U.us.bar(0n, 8n), "\u{2591}\u{2591}\u{2591}\u{2591}\u{2591}\u{2591}\u{2591}\u{2591}"},
   T{"bar: a little is one cell", U.us.bar(1n, 8n), "\u{2588}\u{2591}\u{2591}\u{2591}\u{2591}\u{2591}\u{2591}\u{2591}"},
   T{"bar: half", U.us.bar(50n, 8n), "\u{2588}\u{2588}\u{2588}\u{2588}\u{2591}\u{2591}\u{2591}\u{2591}"},
   T{"bar: nearly all is not all", U.us.bar(98n, 8n), "\u{2588}\u{2588}\u{2588}\u{2588}\u{2588}\u{2588}\u{2588}\u{2591}"},
   T{"bar: all", U.us.bar(100n, 8n), "\u{2588}\u{2588}\u{2588}\u{2588}\u{2588}\u{2588}\u{2588}\u{2588}"},
   T{"line", ln("2026-12-07T01:14:53.386Z", "main", "turn", True{}, 2n, 18366n, 656n),
     "{\"date\":\"2026-12-07T01:14:53.386Z\",\"who\":\"main\",\"kind\":\"turn\",\"call\":\"c0ffee12\",\"model\":\"claude-opus-5-5\",\"first\":true,\"in\":2,\"read\":18366,\"made\":656}\n"},
   T{"line read back", row(U.us.row(ln("2026-12-07T01:14:53.386Z", "RoughJay", "agent", False{}, 2n, 18366n, 656n))), "2026-12-07T01:14:53.386Z RoughJay agent no 2 18366 656"},
   T{"no line", row(U.us.row("oops")), "none"},
   T{"no date", row(U.us.row("{\"who\":\"main\"}")), "none"},
   T{"a date that is none", row(U.us.row("{\"date\":\"0000-00-00T00:00:00.000Z\",\"who\":\"main\",\"kind\":\"turn\"}")), "none"},
   T{"a date of other characters", row(U.us.row("{\"date\":\"not a date, but as long\",\"who\":\"main\"}")), "none"},
   T{"a count gone wrong: a billion at most", row(U.us.row("{\"date\":\"2026-12-07T01:14:53.386Z\",\"who\":\"main\",\"kind\":\"turn\",\"first\":true,\"in\":2,\"read\":281474976710655,\"made\":7}")), "2026-12-07T01:14:53.386Z main turn yes 2 1000000000 7"},
   T{"date: ok", yes(U.us.date.ok("2026-12-07T01:14:53.386Z")), "yes"},
   T{"date: no month", yes(U.us.date.ok("2026-13-07T01:14:53.386Z")), "no"},
   T{"date: short", yes(U.us.date.ok("2026-12-07")), "no"},
   T{"class: a turn", Nat.show(U.us.class("turn")), "0"},
   T{"class: a summary", Nat.show(U.us.class("sum")), "1"},
   T{"class: a check", Nat.show(U.us.class("check")), "1"},
   T{"class: an agent", Nat.show(U.us.class("agent")), "2"},
   T{"a day: its sums", tot(U.us.day.tot(d6())),
     "chat 6 reqs 12/175660/58891, 2 of 3 warm 6/63196/55233; sums 1 reqs 2/18366/656, 1 of 1 warm 2/18366/656; agents 2 reqs 4/78253/82324, 0 of 1 warm 2/0/78253"},
   T{"a day: the imported up to mugen's own", cc.of(d6()), "2"},
   T{"a day: its turns, the newest first", turns(U.us.day.turns(d6())), "19:30 1 yes 91 91; 14:00 3 yes 8 68; 09:00 2 yes 89 92; "},
   T{"a day of imported lines alone", tot(U.us.day.tot(d5())), "chat 1 reqs 2/30000/10, 0 of 0 warm 0/0/0; sums 1 reqs 2/0/60000, 0 of 1 warm 2/0/60000; agents 0 reqs 0/0/0, 0 of 0 warm 0/0/0"},
   T{"a turn begun the day before", turns(U.us.day.turns(d5())), "01:00 1 no 0 99; "},
   T{"days side by side as one by one", dstr(days()), dstr(U.us.days.seq(srcs()))},
   T{"days: the newest first", dnames(days()), "12-06 12-05 12-04 "},
   T{"said", U.us.said(res()), "cache 94% read: 3.4M of 3.6M in \u{b7} start cold 1% \u{b7} 191k written, 40 new \u{b7} 10.9k out"},
   T{"said: no first request told", U.us.said(res.old()), "cache 86% read: 3.9k of 4.4k in \u{b7} 595 written, 2 new \u{b7} 30 out"},
   T{"API: no response", U.us.meter.line(Ca.ca.Empty{}), ""},
   T{"API: missing counts", U.us.meter.line(Ca.ca.follow(Ca.ca.sample(u(2n, 98n, 0n), 1n), U.us.meter.of(J.JObj{[]}))), "cache hit unavailable: incomplete turn usage"},
   T{"API: a warm start, then all misses", U.us.meter.line(Ca.ca.follow(Ca.ca.sample(u(0n, 2n, 0n), 7n), Ca.ca.sample(u(13n, 0n, 5n), 2n))),
     "cache 10% read: 2 of 20 in · start warm 100% · 5 written, 13 new · 9 out"},
   T{"span: none said", Nat.show(U.us.span("")), "7"},
   T{"span: thirty", Nat.show(U.us.span("30")), "30"},
   T{"span: no days", Nat.show(U.us.span("0")), "7"},
   T{"span: too many", Nat.show(U.us.span("9999")), "400"},
   T{"span: no number", Nat.show(U.us.span("all")), "7"},
   T{"once: a summary", U.us.once.kind("/d/run/compact.1.71362"), "sum"},
   T{"once: no ctl", U.us.once.kind(""), "sum"},
   T{"once: a goal's check", U.us.once.kind("/d/run/main"), "check"},
   T{"base", U.us.base("/d/run/RoughJay"), "RoughJay"},
   T{"import", outs(I.ui.file(I.ui.In{fields(), tz()})),
     "2026-12-06 {\"date\":\"2026-12-06T20:00:02.000Z\",\"who\":\"main\",\"kind\":\"turn\",\"call\":\"aaaaaaaa\",\"model\":\"claude-opus-5-5\",\"first\":true,\"in\":2,\"read\":4658,\"made\":49770}\n"
       ++ "2026-12-06 {\"date\":\"2026-12-06T20:00:05.000Z\",\"who\":\"main\",\"kind\":\"turn\",\"call\":\"aaaaaaaa\",\"model\":\"claude-opus-5-5\",\"first\":false,\"in\":2,\"read\":54428,\"made\":2608}\n"
       ++ "2026-12-06 {\"date\":\"2026-12-06T20:01:02.000Z\",\"who\":\"main\",\"kind\":\"turn\",\"call\":\"aaaaaaaa\",\"model\":\"claude-opus-5-5\",\"first\":true,\"in\":2,\"read\":57036,\"made\":1000}\n"
       ++ "2026-12-07 {\"date\":\"2026-12-07T06:30:01.000Z\",\"who\":\"main\",\"kind\":\"sum\",\"call\":\"bbbbbbbb\",\"model\":\"claude-haiku-5-5\",\"first\":true,\"in\":2,\"read\":18366,\"made\":656}\n"
       ++ "2026-12-07 {\"date\":\"2026-12-07T06:31:01.000Z\",\"who\":\"main\",\"kind\":\"check\",\"call\":\"cccccccc\",\"model\":\"claude-opus-5-5\",\"first\":true,\"in\":2,\"read\":0,\"made\":60000}\n"
       ++ "2026-12-07 {\"date\":\"2026-12-07T06:32:01.000Z\",\"who\":\"RoughJay\",\"kind\":\"agent\",\"call\":\"dddddddd\",\"model\":\"claude-opus-5-5\",\"first\":true,\"in\":2,\"read\":0,\"made\":78253}\n"},
   T{"page: none", U.us.page(now(), tz(), U.us.days([U.us.Src{day6(), "", ""}]), 7n),
     "cache: no request kept in the last 7 days (run/usage has none). mugen keeps each from 0.35.0 on; `nix run github:hhefesto/mugen#usage-import` reads the ones before from Claude Code's transcripts."},
   T{"page", page(), page.want()},
   T{"page: 42 columns at most", yes(Nat.is_le(widest(String.lines(page()), 0n), 42n)), "yes"}]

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
