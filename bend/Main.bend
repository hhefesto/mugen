
import Base
import ./Sys.bend as S
import ./Text.bend as T
import ./Json.bend as J
import ./Api.bend as A
import ./Hub.bend as H
import ./Client.bend as Cl
import ./Tools.bend as L
import ./Code.bend as C
import ./Agy.bend as Y
import ./Compactor.bend as Cm
# bend-text's hhefesto-text@1.4.0.0 (also pinned in flake.nix)
import 0xd540f80fb3fc67996fd02d84dd2be6c5/Utf8.bend as U
import ./Usage.bend as Us
import ./MoveRun.bend as Mr

# mugen: one chat with an AI that never ends, in the terminal (a port, in
# Bend). It runs on Claude Code's CLI (`claude -p`, the login of a Claude
# plan), or with --api on the Messages API (an API key); `mugen login` signs
# Claude Code in (claude auth login), to another account too, and `mugen
# logout` signs it out. A Gemini model (`/model gemini-4-carbon`) runs on
# Google's Antigravity CLI (agy) with agy's own sign-in (`agy` in a
# terminal; Agy.bend). Its settings come from the environment:
#
#   ANTHROPIC_API_KEY     with --api, the API key (curl reads it; it is never
#                         in argv); Claude Code's calls never see it
#   MUGEN_WIRE         api: as --api
#   MUGEN_CLAUDE       the claude to run (claude)
#   MUGEN_AGY          the agy to run, for a Gemini model (agy), on its own
#                         sign-in (`agy`): no API key or ADC of the
#                         environment's is passed to it
#   MUGEN_CODEX        the codex to run, for an OpenAI model (codex), on
#                         its own sign-in (`codex login`): no API key of
#                         the environment's is passed to it
#   MUGEN_DEBUG_DIR    where a chat call's Claude Code debug log goes (none)
#   MUGEN_TRANSCRIPTS  whose calls Claude Code keeps as sessions: chat (the
#                         turns', agents', goal checks'), all, none
#   MUGEN_DIR          the data dir (~/.mugen): the chat's logs, tree, view
#   MUGEN_WORK         the tools' work dir (DIR/work), a dir per agent
#   MUGEN_PICK         the chat's model:effort[:speed] (opus-5.5:medium:slow;
#                         gemini-4-carbon:high:slow and the like run on
#                         agy with its own sign-in), till /model or /effort
#                         picks another
#   MUGEN_COMPACTOR    the summaries' (haiku-5.5:high:slow on Claude and Gemini,
#                         gpt-6-luna:medium:slow on OpenAI;
#                         overridden live by /compactor)
#   MUGEN_GEMINI_KEY   file holding a Paid-Tier Gemini API key for direct
#                         Flash-Lite / gemini-api: calls (~/.config/mugen/gemini-paid-api-key)
#   MUGEN_RULES        a file of the user's instructions (DIR/rules.md)
#   MUGEN_JOBS         summaries at once (8 on Claude Code, 48 with --api)
#   MUGEN_SYNC         1 (default): each log write is fsynced; 0: not
#   MUGEN_MAX_TOKENS   a reply's most tokens (16000)
#   MUGEN_PLAIN        1: on a terminal, lines as they come and a prompt,
#                         not the full screen (Screen.bend); so for TERM=dumb
#   MUGEN_WEB_SEARCH   the web search tool's type (web_search_20260209)
#   MUGEN_CURL, MUGEN_API_URL, MUGEN_UNIT   for tests: the curl to
#                         run, the endpoint, the ms a second of waiting takes
#
# Every def is prefixed `mn.`.

def mn.nat(+s: String, +d: U32) -> U32:
  U32.from_nat(Maybe.default(&2, Nat, Nat.read(s), U32.to_nat(d)))

def mn.part(+ps: List<&2, String>, +k: Nat, +d: String) -> String:
  +x = Maybe.default(&2, String, List.get(&2, String, ps, k), "")
  Bool.pick(String, String.is_empty(x), d, x)

# model[:effort[:speed]], keeping any `gemini-api:` prefix intact
def mn.pick.split(gapi: Bool, +s: String) -> String & List<&2, String>:
  match gapi:
    case True{}:
      ("gemini-api:", L.tl.split(String.drop(s, 11n), ":"))
    case False{}:
      ("", L.tl.split(s, ":"))

def mn.pick.from(parts: String & List<&2, String>, +dmodel: String, +deffort: String) -> A.ap.Pick:
  match parts:
    case (+pre, +ps):
      +m0 = mn.part(ps, 0n, dmodel)
      +m = Bool.pick(String, String.is_empty(pre), m0, pre ++ m0)
      +e = mn.part(ps, 1n, Bool.pick(String, String.is_empty(deffort), Cm.cm.default.effort(m), deffort))
      A.ap.Pick{m, e, mn.part(ps, 2n, "slow")}

# model:effort[:speed]
def mn.pick(+s: String) -> A.ap.Pick:
  mn.pick.from(mn.pick.split(Cm.cm.is.gapi.prefix(s), s), "opus-5.5", "medium")

def mn.comp.pick(+s: String) -> A.ap.Pick:
  mn.pick.from(mn.pick.split(Cm.cm.is.gapi.prefix(s), s), "haiku-5.5", "")

def mn.text.of(r: Result<&1, &1, U32 & String, String>) -> String:
  match r:
    case Done{s}:
      s
    case Fail{e}:
      ""

def mn.comp.of(r: Result<&1, &1, U32 & String, String>) -> Maybe<&2, A.ap.Pick>:
  match r:
    case Done{+s}:
      +t = T.tx.trim(s)
      Bool.pick(Maybe<&2, A.ap.Pick>, Bool.or(String.is_empty(t), Cm.cm.is.auto(t)), None{}, Some{mn.comp.pick(t)})
    case Fail{e}:
      None{}

# no key, no call: said at once (with a curl of its own, a test's, none is
# needed; on Claude Code, none is)
def mn.key(+api: Bool, +curl: String, r: Result<&1, &1, U32 & String, String>) -> IO(Unit):
  match r:
    case Done{k}:
      IO.pure(Unit, Unit{})
    case Fail{e}:
      Bool.pick(IO(Unit), Bool.and(api, String.eq(curl, "curl")), IO.die(Unit, 1, "mugen: set ANTHROPIC_API_KEY (curl reads it from the environment), or run mugen without --api, on Claude Code"), IO.pure(Unit, Unit{}))

# mugen's version, MAJOR.MINOR.PATCH: it changes when surface behavior does
# (the command line, the screen and its keys, the slash commands, the tools
# and prompts the model sees, the files under ~/.mugen, the wires to the
# API or Claude Code), and only then; see AGENTS.md, Versions
def mn.version() -> String:
  "0.45.1"

def mn.usage() -> String:
  "usage: mugen [serve | attach | --api | login | logout | cache [DAYS] | move KIND | agy [--model gemini-ID] -p [PROMPT] | --version]\n  mugen serve   own one chat, accepting local terminal clients (no network port)\n  mugen attach  attach a terminal to that chat; /quit detaches only this terminal\n  mugen        attaches when a server is running; otherwise runs on Claude Code's CLI (claude -p), signed in with a Claude plan\n  mugen --api  runs on the Messages API, with ANTHROPIC_API_KEY\n  (either way, /model gemini-4-carbon and the like run on Google's Antigravity CLI, agy, with agy's own sign-in; /model gpt-6.3-astra and the like on OpenAI's Codex CLI, codex, with its own sign-in, codex login)\n  mugen agy -p [PROMPT]  ask Gemini once (default gemini-4-carbon; stdin if omitted); uses agy's own sign-in, no chat\n  mugen login  signs Claude Code in to your Claude plan (claude auth login), or to another account\n  mugen logout signs Claude Code out (claude auth logout)\n  mugen cache [DAYS]  prints the prompt cache's page, as /cache does (the last 7 days, or DAYS), whether a mugen runs or not\n  mugen move KIND  migrate old replies with mugen stopped (README: Moving a data dir)\n  mugen --version  says mugen's version"

# a wire's flag (w) after what came before (v): w, unless another came
# before it (the usage)
def mn.wire.flag(+v: U32, +w: U32) -> U32:
  Bool.pick(U32, Bool.or(U32.is_eq(v, 0), U32.is_eq(v, w)), w, 2)

# what the arguments ask: 0 Claude Code, 1 the API (--api), 2 the usage
# (anything else), 3 a sign-in (login, alone), 4 the version (--version or
# -V, alone), 5 a sign-out (logout, alone), 1000 and the days the prompt
# cache's page (cache, alone or with how many days: 1007 with none said).
# (--agy and --agy-key, till
# 0.29.0, are gone: a Gemini model runs on its key by /model)
def mn.flag(+v: U32, +x: String) -> U32:
  Bool.pick(U32, U32.is_ge(v, 1000), Bool.pick(U32, Bool.and(U32.is_eq(v, 1007), Maybe.is_some(&2, Nat, Nat.read(x))), (1000 + U32.from_nat(Us.us.span(x)) : U32), 2),
  Bool.pick(U32, String.eq(x, "cache"), Bool.pick(U32, U32.is_eq(v, 0), 1007, 2),
  Bool.pick(U32, String.eq(x, "--api"), mn.wire.flag(v, 1),
    Bool.pick(U32, String.eq(x, "login"), Bool.pick(U32, U32.is_eq(v, 0), 3, 2),
      Bool.pick(U32, String.eq(x, "logout"), Bool.pick(U32, U32.is_eq(v, 0), 5, 2),
        Bool.pick(U32, Bool.or(String.eq(x, "--version"), String.eq(x, "-V")), Bool.pick(U32, U32.is_eq(v, 0), 4, 2), 2))))))

def mn.flags(xs: List<String>, +v: U32) -> U32:
  match xs:
    case []:
      v
    case +x <> t:
      mn.flags(t, mn.flag(v, x))

def mn.claude.say(k: Nat, +prog: String, +err: String, +acct: String) -> IO(String):
  match k:
    case 2n:
      IO.pure(String, acct)
    case 1n:
      IO.die(String, 1, "mugen: Claude Code is not signed in. Run `mugen login`, then `mugen` again (or `mugen --api` with ANTHROPIC_API_KEY).")
    case _:
      IO.die(String, 1, "mugen: cannot run " ++ prog ++ " (MUGEN_CLAUDE): " ++ err ++ "\nInstall Claude Code and run `mugen login`, or run `mugen --api` with ANTHROPIC_API_KEY.")

def mn.claude.got(+prog: String, o: S.mu.Out) -> IO(String):
  match o:
    case S.mu.Out{status, +out, +err}:
      mn.claude.say(C.cc.signed(out), prog, T.tx.trim(err), C.cc.acct(Maybe.default(&2, J.Json, J.js.read(out), J.JNull{})))

def mn.claude(on: Bool, +prog: String) -> IO(String):
  match on:
    case True{}:
      IO.bind(S.mu.Out, String, S.mu.run("env", ["-u", "ANTHROPIC_API_KEY", "-u", "ANTHROPIC_AUTH_TOKEN", prog, "auth", "status", "--json"], "", 65536, 60000), o => mn.claude.got(prog, o))
    case False{}:
      IO.pure(String, "an API key (ANTHROPIC_API_KEY), on the Messages API")

# who the calls run as, on the wire (0 the API, 1 Claude Code)
def mn.acct(+wire: U32, +claude: String) -> IO(String):
  mn.claude(U32.is_eq(wire, 1), claude)

# the wire: the flag's (1 --api), else MUGEN_WIRE's (api), else Claude
# Code: 0 the API, 1 Claude Code (a Gemini model's calls run on agy with
# its own sign-in, whichever: Api.bend ap.cfg.for)
def mn.wire(+v: U32, +env: String) -> U32:
  Bool.pick(U32, U32.is_eq(v, 1), 0, Bool.pick(U32, String.eq(env, "api"), 0, 1))

def mn.trans(+s: String) -> U32:
  Bool.pick(U32, String.eq(s, "none"), 0, Bool.pick(U32, String.eq(s, "all"), 2, 1))

def mn.run(+home: String, +wr: U32, +server: Bool) -> IO(Unit):
  +api = U32.is_eq(wr, 0)
  do IO<Unit>:
    +dir : String <- S.mu.env("MUGEN_DIR", home ++ "/.mugen")
    +work : String <- S.mu.env("MUGEN_WORK", dir ++ "/work")
    pick : String <- S.mu.env("MUGEN_PICK", "opus-5.5:medium:slow")
    comp : Result<&1, &1, U32 & String, String> <- IO.get_env("MUGEN_COMPACTOR")
    rpath : String <- S.mu.env("MUGEN_RULES", dir ++ "/rules.md")
    rules : Result<&1, &1, U32 & String, String> <- S.mu.read_file(rpath)
    jobs : String <- S.mu.env("MUGEN_JOBS", Bool.pick(String, api, "48", "8"))
    sync : String <- S.mu.env("MUGEN_SYNC", "1")
    max : String <- S.mu.env("MUGEN_MAX_TOKENS", "16000")
    web : String <- S.mu.env("MUGEN_WEB_SEARCH", "web_search_20260209")
    +curl : String <- S.mu.env("MUGEN_CURL", "curl")
    key : Result<&1, &1, U32 & String, String> <- IO.get_env("ANTHROPIC_API_KEY")
    Unit <- mn.key(api, curl, key)
    +claude : String <- S.mu.env("MUGEN_CLAUDE", "claude")
    +agyp : String <- S.mu.env("MUGEN_AGY", "agy")
    +codexp : String <- S.mu.env("MUGEN_CODEX", "codex")
    +acct : String <- mn.acct(wr, claude)
    debug : String <- S.mu.env("MUGEN_DEBUG_DIR", "")
    trans : String <- S.mu.env("MUGEN_TRANSCRIPTS", "chat")
    url : String <- S.mu.env("MUGEN_API_URL", "https://api.anthropic.com/v1/messages")
    gkey : String <- S.mu.env("MUGEN_GEMINI_KEY", home ++ "/.config/mugen/gemini-paid-api-key")
    unit : String <- S.mu.env("MUGEN_UNIT", "1000")
    shell : String <- S.mu.env("SHELL", "/bin/sh")
    plain : String <- S.mu.env("MUGEN_PLAIN", "")
    term : String <- S.mu.env("TERM", "")
    host : String <- S.mu.host()
    i : U32 <- S.mu.isatty(0)
    o : U32 <- S.mu.isatty(1)
    +cc : C.cc.Cfg = C.cc.Cfg{wr, claude, debug, mn.trans(trans), dir ++ "/run", work, agyp, codexp}
    +wire : A.ap.Cfg = A.ap.Cfg{curl, url, mn.nat(max, 16000), web, mn.nat(unit, 1000), cc, gkey}
    +tty : Bool = Bool.and(U32.is_eq(i, 1), U32.is_eq(o, 1))
    +screen : Bool = Bool.and(tty, Bool.not(Bool.or(String.eq(plain, "1"), String.eq(term, "dumb"))))
    +cfg : H.hb.Cfg = H.hb.Cfg{wire, dir, work, host, shell, mn.text.of(rules), mn.comp.of(comp), tty, mn.nat(jobs, 48), mn.nat(sync, 1), home, acct, screen, mn.version()}
    H.hb.start(cfg, mn.pick(pick), server)

# the account Claude Code is signed in with: its email (else "an
# account"), its plan
def mn.who(+j: J.Json) -> String:
  +email = Maybe.default(&2, String, J.js.str(j, "email"), "")
  +plan = Maybe.default(&2, String, J.js.str(j, "subscriptionType"), "")
  Bool.pick(String, String.is_empty(email), "an account", email)
    ++ Bool.pick(String, String.is_empty(plan), "", " (" ++ String.to_upper(String.take(plan, 1n)) ++ String.drop(plan, 1n) ++ " plan)")

# before a sign-in, who is signed in now, if anyone: a line ("" no one)
def mn.login.now(o: S.mu.Out) -> String:
  match o:
    case S.mu.Out{status, +out, err}:
      Bool.pick(String, Nat.is_eq(C.cc.signed(out), 2n),
        "mugen: Claude Code is signed in now, with " ++ mn.who(Maybe.default(&2, J.Json, J.js.read(out), J.JNull{})) ++ "; signing in again switches it to the account you sign in with (`mugen logout` signs it out).\n", "")

# `mugen login`: who is signed in now said, this process becomes Claude
# Code's sign-in, on the terminal (no API key, which would take its place)
def mn.login(+prog: String) -> IO(Unit):
  do IO<Unit>:
    o : S.mu.Out <- S.mu.run("env", ["-u", "ANTHROPIC_API_KEY", "-u", "ANTHROPIC_AUTH_TOKEN", prog, "auth", "status", "--json"], "", 65536, 60000)
    Unit <- IO.print(mn.login.now(o) ++ "mugen: signing Claude Code in to your Claude plan (" ++ prog ++ " auth login). Run `mugen` once it says you are in.")
    e : U32 <- S.mu.exec("env", ["-u", "ANTHROPIC_API_KEY", "-u", "ANTHROPIC_AUTH_TOKEN", prog, "auth", "login"])
    IO.die(Unit, 1, "mugen: cannot run " ++ prog ++ " (MUGEN_CLAUDE), error " ++ U32.show(e))

# `mugen logout`: this process becomes Claude Code's sign-out
def mn.logout(+prog: String) -> IO(Unit):
  do IO<Unit>:
    Unit <- IO.print("mugen: signing Claude Code out (" ++ prog ++ " auth logout). `mugen login` signs it in again, with any account.")
    e : U32 <- S.mu.exec("env", ["-u", "ANTHROPIC_API_KEY", "-u", "ANTHROPIC_AUTH_TOKEN", prog, "auth", "logout"])
    IO.die(Unit, 1, "mugen: cannot run " ++ prog ++ " (MUGEN_CLAUDE), error " ++ U32.show(e))

# `mugen cache [DAYS]`: the prompt cache's page (/cache's, Usage.bend),
# read from the chat's run/usage; it takes no lock, so it runs beside mugen
def mn.cache(+home: String, +days: Nat) -> IO(Unit):
  do IO<Unit>:
    dir : String <- S.mu.env("MUGEN_DIR", home ++ "/.mugen")
    text : String <- Us.us.report(dir ++ "/run", days)
    IO.print(text)

def mn.go(+v: U32, +home: String, +wire: String, +prog: String) -> IO(Unit):
  Bool.pick(IO(Unit), U32.is_ge(v, 1000), mn.cache(home, U32.to_nat((v - 1000 : U32))),
  Bool.pick(IO(Unit), U32.is_eq(v, 2), IO.print(mn.usage()),
    Bool.pick(IO(Unit), U32.is_eq(v, 4), IO.print("mugen " ++ mn.version()),
    Bool.pick(IO(Unit), U32.is_eq(v, 3), mn.login(prog),
    Bool.pick(IO(Unit), U32.is_eq(v, 5), mn.logout(prog), mn.run(home, mn.wire(v, wire), False{}))))))

# mugen agy -p ------------------------------------------------------------
#
# A standalone command, not a chat with a prompt queued. No chat lock,
# history, rules, tools or other provider. The official CLI consumes one
# user event followed by EOF (its documented headless streaming mode).
# No CLI stderr, intermediate events or partial answers on stdout.

def mn.print.usage() -> IO(Unit):
  IO.die(Unit, 2, "usage: mugen agy [--model gemini-ID] -p [PROMPT] (or pipe a prompt on stdin)")

def mn.print.emit(r: Maybe<&2, String>, +status: U32) -> IO(Unit):
  match r:
    case Some{+s}:
      IO.write(s ++ Bool.pick(String, String.ends_with(s, "\n"), "", "\n"))
    case None{}:
      IO.die(Unit, 1, Bool.pick(String, U32.is_eq(status, 127), "mugen: cannot start agy (check MUGEN_AGY and PATH)",
        "mugen: agy did not return a single successful answer (exit " ++ U32.show(status) ++ "); if not signed in, run `agy` in a terminal"))

def mn.print.done(o: S.mu.Out) -> IO(Unit):
  match o:
    case S.mu.Out{+st, out, err}:
      mn.print.emit(Y.ay.answer(st, out), st)

# The workspace is private to this call; agy inherits the user's own sign-in
# (with API keys and ADC unset).
def mn.print.in(ok: Bool, +ws: String, +id: String, +prompt: String) -> IO(Unit):
  match ok:
    case False{}:
      IO.die(Unit, 1, "mugen: cannot create a private workspace for agy")
    case True{}:
      do IO<Unit>:
        prog : String <- S.mu.env("MUGEN_AGY", "agy")
        Unit <- C.cc.ay.files(ws, "Answer the user's prompt directly.", Y.ay.no.mcp(), False{})
        args : List<String> = C.cc.list(Y.ay.args(prog, id, "", ws))
        o : S.mu.Out <- S.mu.run("env", List.append(&1, String, ["-C", ws], args), Y.ay.user([Y.ay.text(prompt)]), 67108864, 960000)
        Unit <- C.cc.ay.rm(True{}, ws)
        mn.print.done(o)

def mn.print.dir(o: S.mu.Out, +id: String, +prompt: String) -> IO(Unit):
  match o:
    case S.mu.Out{st, out, err}:
      +ws = T.tx.trim(out)
      +ok = Bool.and(U32.is_eq(st, 0), Bool.and(String.starts_with(ws, "/tmp/mugen-agy."), Bool.not(String.contains(String.drop(ws, 15n), "/"))))
      mn.print.in(ok, ws, id, prompt)

def mn.print.run(+id: String, +prompt: String) -> IO(Unit):
  +ok = Bool.and(Bool.and(A.ap.gemini(id), Nat.is_gt(String.length(id), 7n)), Bool.not(String.is_empty(T.tx.trim(prompt))))
  Bool.pick(IO(Unit), ok,
    IO.bind(S.mu.Out, Unit, S.mu.run("mktemp", ["-d", "/tmp/mugen-agy.XXXXXXXXXX"], "", 4096, 5000), o => mn.print.dir(o, id, prompt)),
    mn.print.usage())

# A pipe supplies bytes, not lines or guaranteed UTF-8 boundaries. Decode
# once, after EOF, and never send a prefix if a read fails or exceeds 4 MiB.
def mn.print.read(fuel: Nat, +left: Nat, chunks: List<&2, List<&2, U32>>, r: File & Result<&1, &1, U32 & String, List<&2, U32>>) -> IO(String):
  match fuel r:
    case _ Tuple{file, Done{Nil{}}}:
      do IO<String>:
        Unit <- File.close(file)
        return U.tx.utf8.lenient(List.concat(&2, U32, List.reverse(&2, List<&2, U32>, chunks)))
    case 1n+f Tuple{file, Done{+bs}}:
      +n = List.length(&2, U32, bs)
      do IO<String>:
        Unit <- Bool.pick(IO(Unit), Nat.is_gt(n, left), IO.die(Unit, 2, "mugen: prompt exceeds 4 MiB"), IO.pure(Unit, Unit{}))
        more : File & Result<&1, &1, U32 & String, List<&2, U32>> <- File.read_bytes(file, 65536)
        mn.print.read(f, Nat.sub(left, n), bs <> chunks, more)
    case _ Tuple{file, _}:
      do IO<String>:
        Unit <- File.close(file)
        IO.die(String, 1, "mugen: stdin read failed or prompt exceeds 4 MiB")

def mn.print.pipe(tty: Bool, +id: String) -> IO(Unit):
  match tty:
    case True{}:
      mn.print.usage()
    case False{}:
      do IO<Unit>:
        f : File <- S.mu.must(File, "stdin", File.open("/dev/stdin", "r"))
        first : File & Result<&1, &1, U32 & String, List<&2, U32>> <- File.read_bytes(f, 65536)
        prompt : String <- mn.print.read(4194305n, 4194304n, [], first)
        mn.print.run(id, prompt)

def mn.print.args(p: Bool, xs: List<String>, +id: String) -> IO(Unit):
  match p xs:
    case True{} Nil{}:
      IO.bind(U32, Unit, S.mu.isatty(0), tty => mn.print.pipe(U32.is_eq(tty, 1), id))
    case True{} prompt <> Nil{}:
      mn.print.run(id, prompt)
    case _ _:
      mn.print.usage()

def mn.print.model(named: Bool, +flag: String, xs: List<String>) -> IO(Unit):
  match named xs:
    case True{} id <> p <> rest:
      mn.print.args(String.eq(p, "-p"), rest, id)
    case False{} rest:
      mn.print.args(String.eq(flag, "-p"), rest, "gemini-4-carbon")
    case _ _:
      mn.print.usage()

def mn.command(agy: Bool, +cmd: String, xs: List<String>, +home: String, +wire: String, +prog: String) -> IO(Unit):
  match agy xs:
    case True{} +flag <> rest:
      mn.print.model(String.eq(flag, "--model"), flag, rest)
    case True{} Nil{}:
      mn.print.usage()
    case False{} rest:
      mn.go(mn.flags(cmd <> rest, 0), home, wire, prog)

# Only this subcommand opens the offline migration path. The one-shot
# agy command keeps its own argument parser and never opens a data dir.
def mn.choose(move: Bool, +cmd: String, xs: List<String>, +home: String, +wire: String, +prog: String) -> IO(Unit):
  match move xs:
    case True{} kind <> Nil{}:
      do IO<Unit>:
        dir : String <- S.mu.env("MUGEN_DIR", home ++ "/.mugen")
        Mr.mr.run(dir, kind, "mugen")
    case True{} _:
      IO.die(Unit, 2, "usage: mugen move KIND")
    case False{} rest:
      mn.command(String.eq(cmd, "agy"), cmd, rest, home, wire, prog)

# An interactive bare invocation prefers the running owner. Managed
# hosts require it (an override data dir is still useful for standalone
# tests); explicit attach never takes a lock or calls a provider.
def mn.linked(+home: String, +dir: String, +wire: String, +required: Bool, r: Result<&1,&1,U32 & String,U32>) -> IO(Unit):
  match r:
    case Done{fd}:
      Cl.cl.run(home,dir,fd)
    case Fail{(+code,err)}:
      +absent = U32.is_eq(code,2) || U32.is_eq(code,111)
      Bool.pick(IO(Unit),required || Bool.not(absent),
        IO.die(Unit,1,"mugen: cannot attach to server (" ++ err ++ "); check mugen.service or start mugen serve"),
        mn.run(home,mn.wire(0,wire),False{}))

def mn.terminal(tty: Bool, +attach: Bool, +home: String, +wire: String) -> IO(Unit):
  match tty:
    case False{}:
      Bool.pick(IO(Unit),attach,IO.die(Unit,2,"mugen attach requires a terminal"),mn.run(home,mn.wire(0,wire),False{}))
    case True{}:
      do IO<Unit>:
        +dir : String <- S.mu.env("MUGEN_DIR",home ++ "/.mugen")
        require : String <- S.mu.env("MUGEN_SERVER","")
        mode : Bool = attach || (String.eq(require,"required") && String.eq(dir,home ++ "/.mugen"))
        result : Result<&1,&1,U32 & String,U32> <- S.mu.link(dir ++ "/lock",0)
        mn.linked(home,dir,wire,mode,result)

def mn.interactive(+attach: Bool, home: String, wire: String) -> IO(Unit):
  do IO<Unit>:
    i : U32 <- S.mu.isatty(0)
    o : U32 <- S.mu.isatty(1)
    mn.terminal(U32.is_eq(i,1) && U32.is_eq(o,1),attach,home,wire)

def mn.dispatch(xs: List<String>, +home: String, +wire: String, +prog: String) -> IO(Unit):
  match xs:
    case exe <> "serve" <> Nil{}:
      mn.run(home,mn.wire(0,wire),True{})
    case exe <> "attach" <> Nil{}:
      mn.interactive(True{},home,wire)
    case exe <> +cmd <> rest:
      mn.choose(String.eq(cmd, "move"), cmd, rest, home, wire, prog)
    case _:
      mn.interactive(False{},home,wire)

def main() -> IO(Unit):
  do IO<Unit>:
    home : String <- S.mu.env("HOME", "/tmp")
    wire : String <- S.mu.env("MUGEN_WIRE", "")
    prog : String <- S.mu.env("MUGEN_CLAUDE", "claude")
    args : List<String> <- IO.args()
    mn.dispatch(args, home, wire, prog)
