
import Base
import ../Meta.bend as Mt
import ../MetaPrompts.bend as Pr

# Metamorphism Design's words and verdicts (Meta.bend): what a /meta asks
# (the steps, the model by its label or its short name, the path from home,
# from where mugen started or as it is, the laws' dir, the aims, what is
# wrong), why one can't start, when step 1 is ready, the record read back
# as written, the steps' records, the tasks and the texts. Prints a FAIL
# line a case that fails, then PASS: n / m.

type T is Data:
  T{name: String, got: String, want: String}

def ids() -> List<&2, String>:
  ["opus-5.5", "sonnet-5.5", "haiku-5.5", "gemini-4-carbon", "gemini-3.1-pro", "fable-5.2"]

def home() -> String:
  "/home/u"

def cwd() -> String:
  "/home/u/src"

def p(+rest: String) -> Mt.mt.Ask:
  Mt.mt.parse(ids(), home(), cwd(), rest)

# an ask as a line: [err] step [model] [path] [laws] [aims]
def show(+a: Mt.mt.Ask) -> String:
  "[" ++ Mt.mt.ask.err(a) ++ "] " ++ Nat.show(Mt.mt.ask.step(a)) ++ " [" ++ Mt.mt.ask.model(a) ++ "] [" ++ Mt.mt.ask.path(a) ++ "] [" ++ Mt.mt.ask.laws(a) ++ "] [" ++ Mt.mt.ask.aims(a) ++ "]"

def rec.show(m: Maybe<&2, Mt.mt.Rec>) -> String:
  match m:
    case Some{+r}:
      "[" ++ Mt.mt.rec.step(r) ++ "] [" ++ Mt.mt.rec.next(r) ++ "] [" ++ Mt.mt.rec.model(r) ++ "] [" ++ Mt.mt.rec.path(r) ++ "] [" ++ Mt.mt.rec.laws(r) ++ "] [" ++ Mt.mt.rec.aims(r) ++ "] [" ++ Mt.mt.rec.by(r) ++ "]"
    case None{}:
      "none"

def yes(b: Bool) -> String:
  match b:
    case True{}:
      "yes"
    case False{}:
      "no"

def rec0() -> Mt.mt.Rec:
  Mt.mt.rec.of(p("fable ~/code keep \"names\""))

def cases() -> List<&2, T>:
  +usage = Mt.mt.usage()
  +r = rec0()
  [T{"both, the chat's model", show(p("~/code")), "[] 0 [] [/home/u/code] [/home/u/code-laws] []"},
   T{"short name", show(p("fable ~/code")), "[] 0 [fable-5.2] [/home/u/code] [/home/u/code-laws] []"},
   T{"opus", show(p("opus /abs/x")), "[] 0 [opus-5.5] [/abs/x] [/abs/x-laws] []"},
   T{"a label whole", show(p("gemini-3.1-pro x")), "[] 0 [gemini-3.1-pro] [/home/u/src/x] [/home/u/src/x-laws] []"},
   T{"a family's first", show(p("gemini x")), "[] 0 [gemini-4-carbon] [/home/u/src/x] [/home/u/src/x-laws] []"},
   T{"no model word", show(p("nosuch x")), "[] 0 [] [/home/u/src/nosuch] [/home/u/src/nosuch-laws] [x]"},
   T{"laws alone", show(p("laws opus ./lib/ keep it small")), "[] 1 [opus-5.5] [/home/u/src/lib] [/home/u/src/lib-laws] [keep it small]"},
   T{"build alone: its path is the laws' dir", show(p("build fable ~/code-laws/ fast on the GPU")), "[] 2 [fable-5.2] [/home/u/code-laws] [/home/u/code-laws] [fast on the GPU]"},
   T{"aims kept as written", show(p("~/code   two  spaces")), "[] 0 [] [/home/u/code] [/home/u/code-laws] [two  spaces]"},
   T{"., the dir mugen started in", show(p(".")), "[] 0 [] [/home/u/src] [/home/u/src-laws] []"},
   T{"~ alone", show(p("~")), "[] 0 [] [/home/u] [/home/u-laws] []"},
   T{"slashes at the end", show(p("/a/b///")), "[] 0 [] [/a/b] [/a/b-laws] []"},
   T{"nothing", show(p("")), "[" ++ usage ++ "] 0 [] [/home/u/src] [/home/u/src-laws] []"},
   T{"a model alone", Mt.mt.ask.err(p("fable")), usage},
   T{"a step alone", Mt.mt.ask.err(p("laws")), usage},
   T{"a step and a model alone", Mt.mt.ask.err(p("build opus")), usage},
   T{"/ alone", Mt.mt.ask.err(p("/")), "/meta takes a directory other than /."},
   T{"why: none", Mt.mt.ask.why(p("~/code"), True{}, False{}, False{}), ""},
   T{"why: no codebase", Mt.mt.ask.why(p("~/code"), False{}, False{}, False{}), "/meta: there is no /home/u/code."},
   T{"why: laws' dir there", Mt.mt.ask.why(p("laws ~/code"), True{}, True{}, True{}), "/meta: /home/u/code-laws is there already, and step 1 writes a new one, never over one: move it away, or build on it with /meta build /home/u/code-laws."},
   T{"why: the words first", Mt.mt.ask.why(p("fable"), False{}, True{}, False{}), usage},
   T{"why: build, no LAWS.bend", Mt.mt.ask.why(p("build ~/x"), True{}, True{}, False{}), "/meta build: /home/u/x has no LAWS.bend (step 2 builds on a laws' dir; step 1 makes one: /meta laws PATH)."},
   T{"why: build, laws there", Mt.mt.ask.why(p("build ~/x"), False{}, False{}, True{}), ""},
   T{"last line", Mt.mt.last.line("a\nb\n\n  LAWS READY  \n\n"), "LAWS READY"},
   T{"last line of one", Mt.mt.last.line("LAWS READY"), "LAWS READY"},
   T{"ready", Mt.mt.why(False{}, ["first", "the laws\n\nLAWS READY"], True{}, True{}, "/d"), ""},
   T{"ready: stopped", Mt.mt.why(True{}, ["LAWS READY"], True{}, True{}, "/d"), "it was stopped"},
   T{"ready: failed", Mt.mt.why(False{}, ["LAWS READY", "failed: no network"], True{}, True{}, "/d"), "its call failed"},
   T{"ready: an earlier reply's mark is not the last's", Mt.mt.why(False{}, ["LAWS READY", "fixed one more"], True{}, True{}, "/d"), "its report doesn't end with LAWS READY"},
   T{"ready: the mark inside a line", Mt.mt.why(False{}, ["not LAWS READY yet"], True{}, True{}, "/d"), "its report doesn't end with LAWS READY"},
   T{"ready: no replies", Mt.mt.why(False{}, [], True{}, True{}, "/d"), "its report doesn't end with LAWS READY"},
   T{"ready: no LAWS.bend", Mt.mt.why(False{}, ["LAWS READY"], False{}, True{}, "/d"), "/d has no LAWS.bend"},
   T{"ready: no README.md", Mt.mt.why(False{}, ["LAWS READY"], True{}, False{}, "/d"), "/d has no README.md"},
   T{"record: both", rec.show(Some{r}), "[laws] [build] [fable-5.2] [/home/u/code] [/home/u/code-laws] [keep \"names\"] []"},
   T{"record: laws alone", rec.show(Some{Mt.mt.rec.of(p("laws ~/code"))}), "[laws] [] [] [/home/u/code] [/home/u/code-laws] [] []"},
   T{"record: build alone", rec.show(Some{Mt.mt.rec.of(p("build ~/code-laws"))}), "[build] [] [] [/home/u/code-laws] [/home/u/code-laws] [] []"},
   T{"record: read back as written", rec.show(Mt.mt.rec.read(Mt.mt.rec.write(r))), rec.show(Some{r})},
   T{"record: written", Mt.mt.rec.write(r), "{\"step\":\"laws\",\"next\":\"build\",\"model\":\"fable-5.2\",\"path\":\"/home/u/code\",\"laws\":\"/home/u/code-laws\",\"aims\":\"keep \\\"names\\\"\",\"by\":\"\"}\n"},
   T{"record: step 2's", rec.show(Some{Mt.mt.rec.built(r)}), "[build] [] [fable-5.2] [/home/u/code] [/home/u/code-laws] [keep \"names\"] []"},
   T{"record: step 1's after", rec.show(Some{Mt.mt.rec.with.by(r, "BlueOwl")}), "[laws] [] [fable-5.2] [/home/u/code] [/home/u/code-laws] [keep \"names\"] [BlueOwl]"},
   T{"record: not JSON", rec.show(Mt.mt.rec.read("nope")), "none"},
   T{"record: no laws' dir", rec.show(Mt.mt.rec.read("{\"step\":\"laws\"}")), "none"},
   T{"record: no file", rec.show(Mt.mt.rec.got(Fail{(2, "ENOENT")})), "none"},
   T{"task: step 1's", yes(String.eq(Mt.mt.task(p("~/code")), Pr.pr.meta.laws("/home/u/code", "/home/u/code-laws", ""))), "yes"},
   T{"task: laws alone, step 1's", yes(String.eq(Mt.mt.task(p("laws ~/code x")), Pr.pr.meta.laws("/home/u/code", "/home/u/code-laws", "x"))), "yes"},
   T{"task: build alone, step 2's", yes(String.eq(Mt.mt.task(p("build ~/code-laws x")), Pr.pr.meta.build("/home/u/code-laws", "x"))), "yes"},
   T{"task: after step 1, step 2's", yes(String.eq(Mt.mt.rec.task(r), Pr.pr.meta.build("/home/u/code-laws", "keep \"names\""))), "yes"},
   T{"task: step 1 asks for the mark", yes(String.contains(Pr.pr.meta.laws("/c", "/c-laws", ""), "\n\nLAWS READY\n\n")), "yes"},
   T{"task: step 1 leaves the codebase", yes(String.contains(Pr.pr.meta.laws("/c", "/c-laws", ""), "change nothing there")), "yes"},
   T{"task: step 2 never names the codebase", yes(String.contains(Mt.mt.rec.task(r), "/home/u/code/")), "no"},
   T{"task: step 2 is blind", yes(String.contains(Pr.pr.meta.build("/c-laws", ""), "Read nothing outside /c-laws")), "yes"},
   T{"task: aims", yes(String.contains(Pr.pr.meta.build("/c-laws", "be fast"), "The user's aims, in their words: be fast\n\n")), "yes"},
   T{"task: no aims", yes(String.contains(Pr.pr.meta.build("/c-laws", ""), "aims")), "no"},
   T{"note: both", Mt.mt.started("RedOwl", p("fable ~/code")), "The user started RedOwl, step 1 of Metamorphism Design (/meta), a fresh agent on fable-5.2: it distills /home/u/code into Bend laws in /home/u/code-laws, and leaves /home/u/code as it is. When its report ends with LAWS READY and /home/u/code-laws has LAWS.bend and README.md, mugen starts step 2: a blind agent on fable-5.2 that builds an implementation from /home/u/code-laws alone."},
   T{"note: laws alone", Mt.mt.started("RedOwl", p("laws ~/code be brief")), "The user started RedOwl, step 1 of Metamorphism Design (/meta laws), a fresh agent on the chat's model: it distills /home/u/code into Bend laws in /home/u/code-laws, and leaves /home/u/code as it is. Step 2 waits for /meta build /home/u/code-laws.\n\nThe user's aims: be brief"},
   T{"note: build alone", Mt.mt.started("RedOwl", p("build opus ~/code-laws")), "The user started RedOwl, step 2 of Metamorphism Design (/meta build), a blind agent on opus-5.5: it builds an implementation from the laws in /home/u/code-laws alone (impl/ and PROOF.bend there)."},
   T{"report: built", Mt.mt.built(r, "BlueOwl"), "\n\nMetamorphism Design: step 1 is ready (LAWS READY, and /home/u/code-laws has LAWS.bend and README.md), so step 2 started: BlueOwl, a blind agent on fable-5.2 that builds an implementation from /home/u/code-laws alone."},
   T{"report: not built", Mt.mt.not.built(r, "it was stopped"), "\n\nMetamorphism Design: step 2 did not start: it was stopped. It starts when this agent reports again with all of it, or by /meta build fable-5.2 /home/u/code-laws."},
   T{"report: not built, the chat's model", Mt.mt.not.built(Mt.mt.rec.of(p("~/code")), "x"), "\n\nMetamorphism Design: step 2 did not start: x. It starts when this agent reports again with all of it, or by /meta build /home/u/code-laws."}]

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
