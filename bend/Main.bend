
import Base
import ./Sys.bend as S
import ./Text.bend as T
import ./Json.bend as J
import ./Api.bend as A
import ./Hub.bend as H
import ./Tools.bend as L
import ./Code.bend as C

# mugen: one chat with an AI that never ends, in the terminal (UniiChat, in
# Bend). It runs on Claude Code's CLI (`claude -p`, the login of a Claude
# plan), or with --api on the Messages API (an API key); `mugen login` signs
# Claude Code in (claude auth login), to another account too, and `mugen
# logout` signs it out. With --agy it runs on Gemini, on Google's
# Antigravity CLI (agy, signed in with a Google account: `agy` signs it
# in), and with --agy-key on agy with a Gemini API key (Agy.bend). Its
# settings come from the environment:
#
#   ANTHROPIC_API_KEY     with --api, the API key (curl reads it; it is never
#                         in argv); Claude Code's calls never see it
#   GEMINI_API_KEY     with --agy-key, the Gemini API key (agy reads it);
#                         with --agy, agy never sees it
#   MUGEN_WIRE         api: as --api; agy: as --agy; agy-key: as --agy-key
#   MUGEN_CLAUDE       the claude to run (claude)
#   MUGEN_AGY          the agy to run (agy)
#   MUGEN_DEBUG_DIR    where a chat call's Claude Code debug log goes (none)
#   MUGEN_TRANSCRIPTS  whose calls Claude Code keeps as sessions: chat (the
#                         turns', agents', goal checks'), all, none
#   MUGEN_DIR          the data dir (~/.mugen): the chat's logs, tree, view
#   MUGEN_WORK         the tools' work dir (DIR/work), a dir per agent
#   MUGEN_PICK         the chat's model:effort[:speed] (opus-5.5:medium:slow;
#                         on agy gemini-4-carbon:high:slow), till /model or
#                         /effort picks another
#   MUGEN_COMPACTOR    the summaries' (haiku-5.5:high:slow; on agy
#                         gemini-4-hydrogen:high:slow)
#   MUGEN_RULES        a file of the user's instructions (DIR/rules.md)
#   MUGEN_JOBS         summaries at once (8 on Claude Code or agy, 48 with --api)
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
  "0.29.0"

def mn.usage() -> String:
  "usage: mugen [--api | --agy | --agy-key | login | logout | --version]\n  mugen        runs on Claude Code's CLI (claude -p), signed in with a Claude plan\n  mugen --api  runs on the Messages API, with ANTHROPIC_API_KEY\n  mugen --agy  runs on Gemini, on Google's Antigravity CLI (agy), signed in with a Google account (run `agy` once to sign in)\n  mugen --agy-key  runs on Gemini, on agy, with GEMINI_API_KEY\n  mugen login  signs Claude Code in to your Claude plan (claude auth login), or to another account\n  mugen logout signs Claude Code out (claude auth logout)\n  mugen --version  says mugen's version"

# a wire's flag (w) after what came before (v): w, unless another came
# before it (the usage)
def mn.wire.flag(+v: U32, +w: U32) -> U32:
  Bool.pick(U32, Bool.or(U32.is_eq(v, 0), U32.is_eq(v, w)), w, 2)

# what the arguments ask: 0 Claude Code, 1 the API (--api), 2 the usage
# (anything else), 3 a sign-in (login, alone), 4 the version (--version or
# -V, alone), 5 a sign-out (logout, alone), 6 agy signed in with Google
# (--agy), 7 agy with a Gemini API key (--agy-key)
def mn.flag(+v: U32, +x: String) -> U32:
  Bool.pick(U32, String.eq(x, "--api"), mn.wire.flag(v, 1),
    Bool.pick(U32, String.eq(x, "--agy"), mn.wire.flag(v, 6),
      Bool.pick(U32, String.eq(x, "--agy-key"), mn.wire.flag(v, 7),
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

# agy there to run (its version said), the account it runs with; agy has no
# sign-in status to ask, so a sign-in missing is said by the first call
def mn.agy.got(+key: Bool, +prog: String, o: S.mu.Out) -> IO(String):
  match o:
    case S.mu.Out{status, +out, +err}:
      +v = T.tx.trim(out)
      Bool.pick(IO(String), U32.is_eq(status, 0),
        IO.pure(String, Bool.pick(String, key, "a Gemini API key (GEMINI_API_KEY)", "your Google account (agy's sign-in)") ++ ", on agy " ++ v),
        IO.die(String, 1, "mugen: cannot run " ++ prog ++ " (MUGEN_AGY): " ++ T.tx.trim(err) ++ "\nInstall Google's Antigravity CLI (agy), sign it in by running `agy` once, then run `mugen --agy` (or `mugen --agy-key` with GEMINI_API_KEY)."))

# with a key, the key there (agy reads it from the environment)
def mn.agy.key(key: Bool, r: Result<&1, &1, U32 & String, String>) -> IO(Unit):
  match key r:
    case True{} Fail{e}:
      IO.die(Unit, 1, "mugen: set GEMINI_API_KEY (agy reads it from the environment), or run `mugen --agy` with agy signed in to your Google account")
    case _ _:
      IO.pure(Unit, Unit{})

def mn.agy(+key: Bool, +prog: String) -> IO(String):
  do IO<String>:
    r : Result<&1, &1, U32 & String, String> <- IO.get_env("GEMINI_API_KEY")
    Unit <- mn.agy.key(key, r)
    o : S.mu.Out <- S.mu.run(prog, ["--version"], "", 65536, 60000)
    mn.agy.got(key, prog, o)

# who the calls run as, on the wire (0 the API, 1 Claude Code, 2 agy, 3 agy
# with a key)
def mn.acct(+wire: U32, +claude: String, +agy: String) -> IO(String):
  Bool.pick(IO(String), U32.is_ge(wire, 2), mn.agy(U32.is_eq(wire, 3), agy), mn.claude(U32.is_eq(wire, 1), claude))

# the wire: the flag's (1 --api, 6 --agy, 7 --agy-key), else MUGEN_WIRE's
# (api, agy, agy-key), else Claude Code: 0 the API, 1 Claude Code, 2 agy
# signed in with Google, 3 agy with GEMINI_API_KEY
def mn.wire(+v: U32, +env: String) -> U32:
  Bool.pick(U32, U32.is_eq(v, 1), 0, Bool.pick(U32, U32.is_eq(v, 6), 2, Bool.pick(U32, U32.is_eq(v, 7), 3,
    Bool.pick(U32, String.eq(env, "api"), 0, Bool.pick(U32, String.eq(env, "agy"), 2, Bool.pick(U32, String.eq(env, "agy-key"), 3, 1))))))

def mn.trans(+s: String) -> U32:
  Bool.pick(U32, String.eq(s, "none"), 0, Bool.pick(U32, String.eq(s, "all"), 2, 1))

def mn.run(+home: String, +wr: U32) -> IO(Unit):
  +api = U32.is_eq(wr, 0)
  +agy = U32.is_ge(wr, 2)
  do IO<Unit>:
    +dir : String <- S.mu.env("MUGEN_DIR", home ++ "/.mugen")
    +work : String <- S.mu.env("MUGEN_WORK", dir ++ "/work")
    pick : String <- S.mu.env("MUGEN_PICK", Bool.pick(String, agy, "gemini-4-carbon:high:slow", "opus-5.5:medium:slow"))
    comp : String <- S.mu.env("MUGEN_COMPACTOR", Bool.pick(String, agy, "gemini-4-hydrogen:high:slow", "haiku-5.5:high:slow"))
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
    +acct : String <- mn.acct(wr, claude, agyp)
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
    +cc : C.cc.Cfg = C.cc.Cfg{wr, Bool.pick(String, agy, agyp, claude), debug, mn.trans(trans), dir ++ "/run", work}
    +wire : A.ap.Cfg = A.ap.Cfg{curl, url, mn.nat(max, 16000), web, mn.nat(unit, 1000), cc}
    +tty : Bool = Bool.and(U32.is_eq(i, 1), U32.is_eq(o, 1))
    +screen : Bool = Bool.and(tty, Bool.not(Bool.or(String.eq(plain, "1"), String.eq(term, "dumb"))))
    +cfg : H.hb.Cfg = H.hb.Cfg{wire, dir, work, host, shell, mn.text.of(rules), mn.pick(comp), tty, mn.nat(jobs, 48), mn.nat(sync, 1), home, acct, screen, mn.version()}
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

def mn.go(+v: U32, +home: String, +wire: String, +prog: String) -> IO(Unit):
  Bool.pick(IO(Unit), U32.is_eq(v, 2), IO.print(mn.usage()),
    Bool.pick(IO(Unit), U32.is_eq(v, 4), IO.print("mugen " ++ mn.version()),
    Bool.pick(IO(Unit), U32.is_eq(v, 3), mn.login(prog),
    Bool.pick(IO(Unit), U32.is_eq(v, 5), mn.logout(prog), mn.run(home, mn.wire(v, wire))))))

def main() -> IO(Unit):
  do IO<Unit>:
    home : String <- S.mu.env("HOME", "/tmp")
    wire : String <- S.mu.env("MUGEN_WIRE", "")
    prog : String <- S.mu.env("MUGEN_CLAUDE", "claude")
    args : List<String> <- IO.args()
    mn.go(mn.argv(args), home, wire, prog)
