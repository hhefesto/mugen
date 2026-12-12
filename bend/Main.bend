
import Base
import ./Sys.bend as S
import ./Text.bend as T
import ./Json.bend as J
import ./Api.bend as A
import ./Hub.bend as H
import ./Tools.bend as L
import ./Code.bend as C
import ./Usage.bend as Us

# mugen: one chat with an AI that never ends, in the terminal (UniiChat, in
# Bend). It runs on Claude Code's CLI (`claude -p`, the login of a Claude
# plan), or with --api on the Messages API (an API key); `mugen login` signs
# Claude Code in (claude auth login), to another account too, and `mugen
# logout` signs it out. A Gemini model (`/model gemini-4-carbon`) runs on
# Google's Antigravity CLI (agy) with a Gemini API key only, from its file,
# never a Google sign-in (Agy.bend). Its settings come from the
# environment:
#
#   ANTHROPIC_API_KEY     with --api, the API key (curl reads it; it is never
#                         in argv); Claude Code's calls never see it
#   MUGEN_GEMINI_KEY   the Gemini API key's file, for a Gemini model's calls
#                         (~/.config/mugen/gemini-api-key: the key alone,
#                         chmod 600); agy's environment has the key from it,
#                         never its argv; GEMINI_API_KEY is never read
#   MUGEN_WIRE         api: as --api
#   MUGEN_CLAUDE       the claude to run (claude)
#   MUGEN_AGY          the agy to run, for a Gemini model (agy)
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
#                         agy with the key), till /model or /effort picks
#                         another
#   MUGEN_COMPACTOR    the summaries' (haiku-5.5:high:slow on Claude,
#                         gemini-4-hydrogen:low:slow on Gemini)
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

# model:effort[:speed]
def mn.pick(+s: String) -> A.ap.Pick:
  +ps = L.tl.split(s, ":")
  A.ap.Pick{mn.part(ps, 0n, "opus-5.5"), mn.part(ps, 1n, "medium"), mn.part(ps, 2n, "slow")}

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
      Bool.pick(Maybe<&2, A.ap.Pick>, String.is_empty(t), None{}, Some{mn.pick(t)})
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
  "0.35.5"

def mn.usage() -> String:
  "usage: mugen [--api | login | logout | cache [DAYS] | --version]\n  mugen        runs on Claude Code's CLI (claude -p), signed in with a Claude plan\n  mugen --api  runs on the Messages API, with ANTHROPIC_API_KEY\n  (either way, /model gemini-4-carbon and the like run on Google's Antigravity CLI, agy, with the Gemini API key in ~/.config/mugen/gemini-api-key only; /model gpt-6.3-astra and the like on OpenAI's Codex CLI, codex, with its own sign-in, codex login)\n  mugen login  signs Claude Code in to your Claude plan (claude auth login), or to another account\n  mugen logout signs Claude Code out (claude auth logout)\n  mugen cache [DAYS]  prints the prompt cache's page, as /cache does (the last 7 days, or DAYS), whether a mugen runs or not\n  mugen --version  says mugen's version"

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

def mn.argv(xs: List<String>) -> U32:
  match xs:
    case []:
      0
    case x <> t:
      mn.flags(t, 0)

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
# the key, whichever: Api.bend ap.cfg.for)
def mn.wire(+v: U32, +env: String) -> U32:
  Bool.pick(U32, U32.is_eq(v, 1), 0, Bool.pick(U32, String.eq(env, "api"), 0, 1))

def mn.trans(+s: String) -> U32:
  Bool.pick(U32, String.eq(s, "none"), 0, Bool.pick(U32, String.eq(s, "all"), 2, 1))

def mn.run(+home: String, +wr: U32) -> IO(Unit):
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
    +gkey : String <- S.mu.env("MUGEN_GEMINI_KEY", home ++ "/.config/mugen/gemini-api-key")
    +acct : String <- mn.acct(wr, claude)
    debug : String <- S.mu.env("MUGEN_DEBUG_DIR", "")
    trans : String <- S.mu.env("MUGEN_TRANSCRIPTS", "chat")
    url : String <- S.mu.env("MUGEN_API_URL", "https://api.anthropic.com/v1/messages")
    unit : String <- S.mu.env("MUGEN_UNIT", "1000")
    shell : String <- S.mu.env("SHELL", "/bin/sh")
    plain : String <- S.mu.env("MUGEN_PLAIN", "")
    term : String <- S.mu.env("TERM", "")
    host : String <- S.mu.host()
    i : U32 <- S.mu.isatty(0)
    o : U32 <- S.mu.isatty(1)
    +cc : C.cc.Cfg = C.cc.Cfg{wr, claude, debug, mn.trans(trans), dir ++ "/run", work, agyp, gkey, codexp}
    +wire : A.ap.Cfg = A.ap.Cfg{curl, url, mn.nat(max, 16000), web, mn.nat(unit, 1000), cc}
    +tty : Bool = Bool.and(U32.is_eq(i, 1), U32.is_eq(o, 1))
    +screen : Bool = Bool.and(tty, Bool.not(Bool.or(String.eq(plain, "1"), String.eq(term, "dumb"))))
    +cfg : H.hb.Cfg = H.hb.Cfg{wire, dir, work, host, shell, mn.text.of(rules), mn.comp.of(comp), tty, mn.nat(jobs, 48), mn.nat(sync, 1), home, acct, screen, mn.version()}
    H.hb.start(cfg, mn.pick(pick))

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
    Bool.pick(IO(Unit), U32.is_eq(v, 5), mn.logout(prog), mn.run(home, mn.wire(v, wire)))))))

def main() -> IO(Unit):
  do IO<Unit>:
    home : String <- S.mu.env("HOME", "/tmp")
    wire : String <- S.mu.env("MUGEN_WIRE", "")
    prog : String <- S.mu.env("MUGEN_CLAUDE", "claude")
    args : List<String> <- IO.args()
    mn.go(mn.argv(args), home, wire, prog)
