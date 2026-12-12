
import Base
import ../Sys.bend as S
import ../Keys.bend as K
import ../Api.bend as A
import ../Emacs.bend as Em
import ../Screen.bend as Sc

# Emacs's way in (Emacs.bend) and the keys around it (Screen.bend): each
# ask an Emacs writes read as what it is (and what isn't one as Bad); the
# effort's round (/effort next) and the speed's (Shift-Tab, /speed next);
# the screen's keys for it (Shift-Tab the speed, M-m plan or auto, M-e emacs mode); what emacs
# mode lets through and what it keeps for Emacs; the status line's effort
# and speed; then, on a dir of its own (argv's first, made fresh), the asks
# taken from run/emacs/in in their names' order, whole ones only, their
# files gone and a half-written one left. Prints a FAIL line a case that
# fails, then PASS: n / m.

type T is Data:
  T{name: String, got: String, want: String}

def ask.show(a: Em.em.Ask) -> String:
  match a:
    case Em.em.Hello{p}:
      "hello " ++ U32.show(p)
    case Em.em.Bye{p}:
      "bye " ++ U32.show(p)
    case Em.em.Drive{on, p}:
      "drive " ++ Bool.pick(String, on, "on", "off") ++ " " ++ U32.show(p)
    case Em.em.Draft{t, at}:
      "draft [" ++ t ++ "] at " ++ Nat.show(at)
    case Em.em.Send{t}:
      "send [" ++ t ++ "]"
    case Em.em.Stop{}:
      "stop"
    case Em.em.Now{}:
      "now"
    case Em.em.Velocity{to}:
      "velocity [" ++ to ++ "]"
    case Em.em.Bad{w}:
      "bad: " ++ w

def rd(+raw: String) -> String:
  ask.show(Em.em.read(raw))

def shows(xs: List<&2, Em.em.Ask>) -> String:
  match xs:
    case []:
      ""
    case a <> rest:
      ask.show(a) ++ "; " ++ shows(rest)

# what the screen does with a key (empty input, nothing searched, no mark)
def act(+k: K.ky.Key) -> String:
  Nat.show(Sc.sc.key.k(k, False{}, True{}, False{}, False{}, False{}))

def gate(+on: Bool, +k: Nat, +empty: Bool) -> String:
  Nat.show(Sc.sc.em.gate(on, k, empty))

def round(n: Nat, +e: String) -> String:
  match n:
    case 0n:
      e
    case 1n+p:
      e ++ " " ++ round(p, Em.em.next(e))

def sround(n: Nat, +sp: String) -> String:
  match n:
    case 0n:
      sp
    case 1n+p:
      sp ++ " " ++ sround(p, Em.em.speed.next(sp))

def cases() -> List<&2, T>:
  [T{"hello", rd("{\"do\":\"hello\",\"pid\":4242}"), "hello 4242"},
   T{"bye", rd("{\"do\":\"bye\",\"pid\":7}"), "bye 7"},
   T{"drive on", rd("{\"do\":\"drive\",\"on\":true,\"pid\":12}"), "drive on 12"},
   T{"drive off", rd("{\"do\":\"drive\",\"on\":false,\"pid\":12}"), "drive off 12"},
   T{"drive, no on: off", rd("{\"do\":\"drive\",\"pid\":12}"), "drive off 12"},
   T{"draft, its cursor", rd("{\"do\":\"draft\",\"text\":\"hola mundo\",\"at\":4}"), "draft [hola mundo] at 4"},
   T{"draft, no cursor: at its end", rd("{\"do\":\"draft\",\"text\":\"\u{e1}rbol\"}"), "draft [\u{e1}rbol] at 5"},
   T{"send, newlines and quotes", rd("{\"do\":\"send\",\"text\":\"one\\ntwo \\\"three\\\"\"}"), "send [one\ntwo \"three\"]"},
   T{"send, a command", rd("{\"do\":\"send\",\"text\":\"/status\"}"), "send [/status]"},
   T{"stop", rd("{\"do\":\"stop\"}"), "stop"},
   T{"now", rd("{\"do\":\"now\"}"), "now"},
   T{"velocity, the next", rd("{\"do\":\"velocity\"}"), "velocity []"},
   T{"velocity, one named", rd("{\"do\":\"velocity\",\"to\":\"max\"}"), "velocity [max]"},
   T{"an ask it doesn't know", rd("{\"do\":\"dance\"}"), "bad: dance"},
   T{"no do", rd("{\"text\":\"hi\"}"), "bad: an ask with no \"do\""},
   T{"no JSON", rd("hello"), "bad: no JSON: hello"},
   T{"the velocity's round", round(6n, "low"), "low medium high xhigh max low medium"},
   T{"after none of them: low", Em.em.next("turbo"), "low"},
   T{"the speed's round (Shift-Tab)", sround(4n, "slow"), "slow fast slow fast slow"},
   T{"after no speed: slow", Em.em.speed.next("turbo"), "slow"},
   T{"the speeds", String.join(Em.em.speeds(), " "), "slow fast"},
   T{"every speed says how it answers", Bool.pick(String, Bool.or(String.is_empty(Em.em.speed.feel("slow")), String.is_empty(Em.em.speed.feel("fast"))), "no", "yes"), "yes"},
   T{"every effort says how it answers", Bool.pick(String, String.is_empty(String.concat([Em.em.feel("low"), "|", Em.em.feel("medium"), "|", Em.em.feel("high"), "|", Em.em.feel("xhigh"), "|", Em.em.feel("max")])), "no", Bool.pick(String, Bool.or(String.is_empty(Em.em.feel("max")), String.is_empty(Em.em.feel("low"))), "no", "yes")), "yes"},
   T{"a whole ask's name", Bool.pick(String, Em.em.whole("0001795400000000-0001.json"), "yes", "no"), "yes"},
   T{"one being written", Bool.pick(String, Em.em.whole(".0001795400000000-0001.json"), "yes", "no"), "no"},
   T{"not an ask", Bool.pick(String, Em.em.whole("notes.txt"), "yes", "no"), "no"},
   T{"key: Shift-Tab, the speed", act(K.ky.BackTab{}), "27"},
   T{"key: M-m, plan or auto", act(K.ky.Meta{109}), "35"},
   T{"key: M-e, emacs mode", act(K.ky.Meta{101}), "36"},
   T{"emacs mode: an edit takes the input back, then edits", gate(True{}, 0n, False{}), "37"},
   T{"emacs mode: Enter takes it back, then sends", gate(True{}, 1n, False{}), "37"},
   T{"emacs mode: C-c on a text only takes it back", gate(True{}, 2n, False{}), "38"},
   T{"emacs mode: C-c on none leaves", gate(True{}, 2n, True{}), "2"},
   T{"emacs mode: Tab takes it back", gate(True{}, 9n, False{}), "37"},
   T{"emacs mode: the spellcheck's fix takes it back", gate(True{}, 23n, False{}), "37"},
   T{"emacs mode: the mouse's move opens no box", gate(True{}, 28n, False{}), "17"},
   T{"emacs mode: C-g stops mugen", gate(True{}, 4n, False{}), "4"},
   T{"emacs mode: C-s sends now", gate(True{}, 5n, False{}), "5"},
   T{"emacs mode: PgUp scrolls", gate(True{}, 10n, False{}), "10"},
   T{"emacs mode: Shift-Tab, the speed", gate(True{}, 27n, False{}), "27"},
   T{"emacs mode: M-m", gate(True{}, 35n, False{}), "35"},
   T{"emacs mode: M-e gives the input back", gate(True{}, 36n, False{}), "36"},
   T{"not in emacs mode: an edit is an edit", gate(False{}, 0n, False{}), "0"},
   T{"the status line: effort then speed", A.ap.pick.pace(A.ap.Pick{"opus-5.5", "xhigh", "fast"}), "xhigh fast"},
   T{"the status line: the default", A.ap.pick.pace(A.ap.Pick{"opus-5.5", "medium", "slow"}), "medium slow"},
   T{"the status line: Gemini omits fake slow", A.ap.pick.pace(A.ap.Pick{"gemini-4-carbon", "high", "slow"}), "high"},
   T{"models: 13 in the list", Nat.show(List.length(&2, Em.em.Md, Em.em.models())), "13"},
   T{"models: 1 is opus-5.5", Maybe.default(&2, String, Em.em.model.at("1"), "none"), "opus-5.5"},
   T{"models: 4 is gemini-4-carbon", Maybe.default(&2, String, Em.em.model.at("4"), "none"), "gemini-4-carbon"},
   T{"models: 9 is gemini-3.1-pro", Maybe.default(&2, String, Em.em.model.at("9"), "none"), "gemini-3.1-pro"},
   T{"models: 10 is fable-5.2", Maybe.default(&2, String, Em.em.model.at("10"), "none"), "fable-5.2"},
   T{"models: 11 is gpt-6.3-astra", Maybe.default(&2, String, Em.em.model.at("11"), "none"), "gpt-6.3-astra"},
   T{"models: 13 is gpt-6-luna", Maybe.default(&2, String, Em.em.model.at("13"), "none"), "gpt-6-luna"},
   T{"models: 0 and 14 are none", Maybe.default(&2, String, Em.em.model.at("0"), "none") ++ "," ++ Maybe.default(&2, String, Em.em.model.at("14"), "none"), "none,none"},
   T{"models: gpt-6.3-astra is its own id", A.ap.id("gpt-6.3-astra"), "gpt-6.3-astra"},
   T{"models: gpt-6.3-astra has low..max", String.join(Em.em.efforts.for("gpt-6.3-astra"), " "), "low medium high xhigh max"},
   T{"the status line: OpenAI keeps its speed", A.ap.pick.pace(A.ap.Pick{"gpt-6.3-astra", "high", "fast"}), "high fast"},
   T{"models: an OpenAI one, and not", Bool.pick(String, A.ap.openai("gpt-6-luna"), "y", "n") ++ Bool.pick(String, A.ap.openai("gemini-4-carbon"), "y", "n") ++ Bool.pick(String, A.ap.openai("opus-5.5"), "y", "n"), "ynn"},
   T{"models: index of gemini-4-carbon", Nat.show(Em.em.model.index("gemini-4-carbon")), "3"},
   T{"models: fable-5.2 is claude-fable-5-2", A.ap.id("fable-5.2"), "claude-fable-5-2"},
   T{"models: fable-5.2 has low..max", String.join(Em.em.efforts.for("fable-5.2"), " "), "low medium high xhigh max"},
   T{"efforts: carbon has low..high", String.join(Em.em.efforts.for("gemini-4-carbon"), " "), "low medium high"},
   T{"efforts: neon has low..xhigh", String.join(Em.em.efforts.for("gemini-4-neon"), " "), "low medium high xhigh"},
   T{"efforts: 3.1 pro has low, high", String.join(Em.em.efforts.for("gemini-3.1-pro"), " "), "low high"},
   T{"effort fit: xhigh on carbon -> high", Em.em.effort.fit("gemini-4-carbon", "xhigh"), "high"},
   T{"effort fit: medium on 3.1 pro -> low", Em.em.effort.fit("gemini-3.1-pro", "medium"), "low"},
   T{"effort next: wraps at high on carbon", Em.em.next.for("gemini-4-carbon", "high"), "low"},
   T{"picker keys: Up, Down, Enter, 4, Esc", String.join([Nat.show(Sc.sc.md.key.k(K.ky.Nav{1, 0})), Nat.show(Sc.sc.md.key.k(K.ky.Nav{2, 0})), Nat.show(Sc.sc.md.key.k(K.ky.Enter{})), Nat.show(Sc.sc.md.key.k(K.ky.Char{52})), Nat.show(Sc.sc.md.key.k(K.ky.Esc{}))], ","), "1,2,3,4,5"}]

def run(ts: List<&2, T>, +pass: Nat, +n: Nat) -> IO(Unit):
  match ts:
    case []:
      IO.print("PASS: " ++ Nat.show(pass) ++ " / " ++ Nat.show(n))
    case +t <> rest:
      match t:
        case T{+name, +got, +want}:
          +ok = String.eq(got, want)
          do IO<Unit>:
            Unit <- Bool.pick(IO(Unit), ok, IO.pure(Unit, Unit{}), IO.print("FAIL " ++ name ++ "\n  got:  " ++ got ++ "\n  want: " ++ want))
            run(rest, Nat.add(pass, Bool.pick(Nat, ok, 1n, 0n)), Nat.add(n, 1n))

def put(+path: String, +text: String) -> IO(Unit):
  IO.bind(Result<&1, &1, U32 & String, Unit>, Unit, S.mu.save(path, text, 0), r => IO.pure(Unit, Unit{}))

def names(r: Result<&1, &1, U32 & String, List<&2, String>>) -> String:
  match r:
    case Done{ns}:
      String.join(ns, " ")
    case Fail{e}:
      "(none)"

# the asks taken from a dir: three whole ones written out of order (their
# names say it), one half-written, a file that is no ask
def files(+dir: String) -> IO(List<&2, T>):
  +d = Em.em.in(dir)
  do IO<List<&2, T>>:
    r : Result<&1, &1, U32 & String, Unit> <- S.mu.mkdirs(d)
    Unit <- put(d ++ "/0000000000002-0001.json", "{\"do\":\"send\",\"text\":\"second\"}")
    Unit <- put(d ++ "/0000000000001-0001.json", "{\"do\":\"send\",\"text\":\"first\"}")
    Unit <- put(d ++ "/0000000000003-0001.json", "{\"do\":\"velocity\"}")
    Unit <- put(d ++ "/.0000000000004-0001.json", "{\"do\":\"send\",\"te")
    Unit <- put(d ++ "/README", "not an ask")
    xs : List<&2, Em.em.Ask> <- Em.em.take(dir)
    left : Result<&1, &1, U32 & String, List<&2, String>> <- S.mu.ls(d)
    ys : List<&2, Em.em.Ask> <- Em.em.take(dir)
    none : List<&2, Em.em.Ask> <- Em.em.take(dir ++ "/nowhere")
    return [T{"taken: whole ones, in their names' order", shows(xs), "send [first]; send [second]; velocity []; "},
      T{"left: the half-written one, the file that is no ask", names(left), ".0000000000004-0001.json README"},
      T{"taken again: nothing", shows(ys), ""},
      T{"no dir: nothing", shows(none), ""}]

def main() -> IO(Unit):
  do IO<Unit>:
    args : List<String> <- IO.args()
    +dir : String = Maybe.default(&1, String, List.get(&1, String, args, 1n), "/tmp/emacscheck")
    fs : List<&2, T> <- files(dir)
    run(List.append(&2, T, cases(), fs), 0n, 0n)
