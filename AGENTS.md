# mugen: notes for agents working on it

mugen is one chat that never ends, its memory a binary tree of one-line
summaries, in Bend 2, as one terminal process. It began as a port of a
TypeScript program (README.md, License): most modules name the function
of it they port (`Memory.fit`, `Chat.take`), and comments follow its terse
style. What that program did is recorded in `tests/reference` (the checks
`memdiff`, `merge`, `goldens`); the flake check `name` keeps its name out of
every file but README.md. Read the module headers first: each says what it
owns.

## Layout

| Module | What it is |
|---|---|
| `bend/Sys.bend`, `bend/effs/mu.c` | C effects Base lacks (files by path, index slots, flock, isatty, kill, wall clock) |
| `Text`, `Json`, `Clock` | JS semantics: UTF-16 units, `\s`, `JSON.stringify`/`parse`, dates |
| `IMap`, `Tree`, `View` | U32 trie, tree arithmetic, views and their merge (pure) |
| `Store`, `Memory` | the logs and indexes; Memory.ts one to one |
| `Api`, `Compact` | a call's step, by curl (`--api`) or Claude Code's CLI (one turn); compaction jobs |
| `Code`, `Mcp` | Claude Code's CLI (`claude -p`, the default wire): argv, stream-json, the launch; our tools as an MCP server |
| `Agy` | Google's Antigravity CLI (`agy`, for a Gemini model, `/model gemini-4-neon`, on agy's own sign-in: Api.bend `ap.cfg.for`), run by Code as Claude Code is: API keys and ADC unset (`ay.env`), its argv, its workspace (the system prompt as a custom agent's, our MCP server), its messages, and its events read as Claude Code's (`ay.feed`; Agent.bend's relay `ag.ay.relay`, and `ag.cc.said.id` for the messages it takes) |
| `Codex` | OpenAI's Codex CLI (`codex exec`, for an OpenAI model, `/model gpt-6.3-astra`, on codex's own sign-in: Api.bend `ap.cfg.for`), run by Code as Claude Code is (wire 3): its argv (the model, effort and speed, the system prompt as its instructions, a read-only sandbox, codex's own features off, our MCP server approved), the wrapper (`cx.sh`: the call's thread kept and resumed so that OpenAI's prompt cache, keyed by the thread, is read; the chat's own thread, eight shared by the summaries, a lock each), the prompt (one, in a file: a later message goes as the next turn), and its events read as Claude Code's (`cx.feed`, through Agent.bend's relay `ag.ay.relay`; the usage with what the cache gave) |
| `Restrict` | where a vendor or its model restricted an answer (pure, on Base, Text and Json): each vendor's signal read as one (Anthropic's stop_reason and stop_details, Claude Code's own refusal message and its notice of an answer stopped midway, OpenAI's refusal field, refusal part, content_filter and policy errors, codex's failures, Gemini's finish and block reasons, any of them by length), never a thinking block; the chat's line (`rx.line`: no vendor's words, which go to `docs/restricted.jsonl`, Hub.bend `hb.rx`); Agent.bend tells the hub of one between a call's messages (`ag.rx`), Api.bend's steps carry one (`ap.step.rx`), Compact.bend's ends and outcomes too |
| `Tail` | an agent's log read from its end (pure, on Base alone, with laws in `LAWS.bend`): where the tail starts, its whole lines, the rest's lines; Store's `st.agent.tail` and `st.agent.rest` read the files, Screen's agent's tab shows the tail at once and puts the rest, read in the background, before it |
| `Move`, `MoveRun` | `mugen move OLD`, for a data dir from before 0.36.0 (README, Moving a data dir): a log's lines with the replies' kind made `mugen` (Move: pure, on Base alone; the kind and the size of a message's record, of a message's own line in the tree; a summary left as it is), and the dir's move (MoveRun: the logs written anew under `move.new/`, their indexes made as Store's indexing makes them, every line changed read back as JSON beside the one it was, then the old ones renamed into `before-move/` and the new ones into place; sixteen files at once, a file's lines in four parts) |
| `Cache`, `Usage` | the prompt cache: its arithmetic (pure, on Base alone: a request's tokens sent anew, read, written; the share read; sums), with laws (`LAWS.bend`, `PROOF.bend`); each request kept as a line of `run/usage/DAY.jsonl` as it is made (Code's one-turn calls, Agent's outputs, Api's steps), the days read side by side, `/cache`'s page and the line said after a turn |
| `Ev`, `Tools`, `Diff`, `Agent` | events to the hub; local tools; unified diffs; the tool loop (`ag.api.run`), or Claude Code's call (`ag.cc.run`) |
| `Hub`, `Term`, `Main` | the chat (Server.ts Chat); the terminal off the full screen (lines, pipes); settings from the environment |
| `Keys`, `Edit`, `Pretty`, `Screen` | the full screen: raw keys (Shift-Enter, pastes, the mouse); the input, emacs keys and history; entries as rows (tool blocks, diffs, markdown); the screen itself |
| `Ask` | mugen's questions (pure), as mugen-app finds them: which lines of an answer ask, the answers they offer, their quotes (`> ` and the question), what an answer does to the input; Screen's Questions finds the line a click or copy mode's point is on |
| `Spell` | the input's spellcheck (pure): its words, `hunspell -a`'s answer, the underline, the box, the fixes, your words (`~/.hunspell_en_US`); Screen runs hunspell and reads and writes the file |
| `Help` | `/help`'s pages (markdown): the whole help, or one of its topics; the hub shows them |
| `Emacs` | what an Emacs asks (`run/emacs/in/*.json`: a message, a stop, the velocity, emacs mode's drafts), read and deleted; the velocity's round (Shift-Tab); the hub's watch hands the asks to the screen (`sc.em.*`, emacs mode) |
| `emacs/mugen.el` | Emacs's side (Emacs Lisp, the one place it must be): `M-x mugen`, its keys and manual; `emacs/mugen-tests.el` its ERT tests |
| `Prompts` | every prompt mugen sends, word for word: a turn's and a compaction's system prompt, a subagent's, the view's doc, the devices, a turn's head, the goal check's, the agents' names, /meta's two tasks; edit them here |
| `Meta` | Metamorphism Design (`/meta`, pure): a /meta's words (the steps, the model, the paths, the aims), why one can't start, when step 1 is ready (`LAWS READY` and the laws' files), the runs' records (`run/meta/NAME`) and the notes; the hub (`hb.meta.*`) starts the agents, step 2 from step 1's end (`hb.agent.next`) |
| `tools/Order`, `tools/Plus` | the source's helpers (`nix run .#order`, `nix run .#plus`): defs before callers, `+` marks (the traps below) |
| `tools/UsageImport` | `nix run .#usage-import`: the requests made before mugen kept them (0.35.0), from Claude Code's transcripts, into `run/usage/DAY.cc.jsonl` (what a transcript's lines mean; `tools/usage-import.sh` lists the transcripts and has jq take each line's fields, `tools/usage-import.jq`) |

## Tests (all are flake checks: `nix flake check`)

- `memdiff`: Memory.bend against the recorded memory, step for step
  (`tools/memdiff/run.sh`, with run/memgen and run/memdrive built from
  bend/tests/MemGen.bend and MemDrive.bend; it must print the recorded
  trace, `tests/reference/memory/trace.K`, and leave the recorded files,
  `files.K`). Run it after any change to Memory, View, Store, Tree, Text or
  Json.
- `merge`: View.merge against the recorded merges of random views
  (`tests/reference/merge.jsonl`).
- `goldens`: Text/Json/Diff and the local tools against the recorded cases
  (`tests/reference/text.jsonl.xz`, `tests/reference/tools.jsonl`).
- `name`: no file but README.md names the program mugen was ported from.
- `api`: Api/Compact against `tools/fakeapi.ts` (a stand-in for curl).
- `spell`: Spell.bend's words, answers and fixes, the keys the spellcheck,
  Shift-Tab and Home take (Keys.bend's decoding, Screen.bend's map), and
  the real hunspell (`bend/tests/SpellCheck.bend`), with a words file too.
- `find`: the chat's search (`bend/tests/FindCheck.bend`): where a text is
  found, the walk up and down the rows, where the view goes, the paint, its keys.
- `help`: every command Tab completes and every key the screen takes is
  named in Help.bend's pages, and `/help` alone has every topic in full
  (`bend/tests/HelpCheck.bend`). A new key or command needs its line there.
- `ask`: Ask.bend (`bend/tests/AskCheck.bend`): which lines of an answer
  are questions and which the answers they offer, found from the line as
  the screen draws it; their quotes; an answer put in, replaced, taken
  back. `copy` has the screen's side (a line's wrapped rows joined, the
  keys, M-p and M-n's walk).
- `meta`: Metamorphism Design (`bend/tests/MetaCheck.bend`): what a
  /meta's words ask (the steps, the model by its label or short name, the
  paths, the aims, what is wrong), why one can't start, when step 1 is
  ready, the runs' records read back as written, the tasks and the notes.
  The scenario `meta` runs both steps (on the fakes) end to end.
- `usage`: the prompt cache (`bend/tests/UsageCheck.bend`): the share
  read and its bounds, a turn's start warm or cold, tokens in few
  characters, the bar, a request's line read back as written, a date that
  is none (never read: `K.ck.parse` of one is a number past any Nat's,
  which ends the program), a day's sums with the imported lines only up to
  where mugen's own start, the chat's turns, the days side by side as one
  by one, the line said after a turn, `/cache`'s page whole (42 columns at
  most), the import's fields as requests. `usage-import`: the import on
  transcripts of its own (`tests/usage-import`: jq's fields, a line cut
  short, the day files, an import done again, a transcript gone). The
  scenario `basic` checks the lines a chat's turns leave.
- `capcheck` (not a flake check: it needs systemd running the user's
  session, which the sandbox has not; `tools/capcheck.sh`): the shell
  tool's scope and memory cap (`tests/reference/tools-cap.jsonl`): a job
  in `mugen.slice` at an OOM score of 500, one past the cap killed alone
  and said so, the next as ever. Run it after any change to
  `tl.shell.script`.
- `laws`: `bend/PROOF.bend --verdict`, the laws of Cache, Tail, Print and Move
  (below, Laws).
- `tail`: an agent's tab read from its log's end (`bend/tests/TailCheck.bend`):
  the tail and the rest read at every byte of a log with wide characters,
  never more than asked; a tab on a long log, its tail at once, the rest
  from the background put before it with a call taken meanwhile, the tail's
  ids kept; an answer of no load under way, two switches, a tab left
  before its rest came; a short log whole at once.
- `move`: `mugen move OLD` (`bend/tests/MoveCheck.bend`): the lines as
  Move.bend makes them (the kind, a size that gains or loses a digit,
  a sorted-key record, text naming a kind and size, another kind, one starting
  like the old one, a summary, a line with no size), and a dir moved: two
  days of `main/` and `tree/` and two agents' logs, with a slot written
  twice, a line a crash cut short in a file and at its end; the files are
  the ones Store writes for the kind `mugen`, the indexes Store's own slot
  for slot, the backup what the dir held. The scenario `move` runs the
  command, its refusals, and mugen on the moved dir. The laws cover
  the unselected and missing-size branches, not the parser or the I/O.
  Each changed line is also checked as the move runs.
- `agy`: Agy.bend (`bend/tests/AgyCheck.bend`): agy's events read as
  Claude Code's (headless mode's own examples, our tools and agy's, errors
  and their status), a message as agy takes it, its arguments (API keys and
  ADC unset, `modelProvider: ""`, agy's own sign-in), the effort a model
  has, the workspace's agent and MCP config. The scenario `gemini-compact`
  runs chat turns and summaries with a fake agy. The `agy-print` check uses
  a separate stand-in to test one prompt, stdin, ambient-key stripping and
  failure handling without real keys or a network.
- `codex`: Codex.bend (`bend/tests/CodexCheck.bend`): codex's events read
  as Claude Code's (`codex exec --json`'s own lines: an answer, our tool,
  its thoughts, its web search and what it found, a model it has not, the
  API's error and status), the usage with the cache's share, the prompt,
  the arguments (a thread of its own, the chat's, one of the summaries',
  fast, a search, our MCP server), the wrapper's lines. The scenario
  `codex` runs the wire end to end against a stand-in (`fakecodex`, in its
  `run`): the threads made once and resumed, the summaries on gpt-6-luna.
  A live run is `MUGEN_PICK=gpt-6-luna:low:slow mugen` in pipe mode, signed
  in with `codex login`; after a codex upgrade, check there that a thread
  put back still resumes (`run/codex/*/*/status` is 0) and that `/cache`
  shows the view read.
- `restrict`: Restrict.bend (`bend/tests/RestrictCheck.bend`): each vendor's
  signal of a restricted answer, on Claude Code's own lines and on recorded
  and synthetic API bodies (Anthropic, OpenAI's two APIs, codex's words,
  Gemini's reasons), none where there is no signal (a plain-text "can't
  help", an answer done), no thinking block read, the chat's line with no
  vendor's words, a restriction read back as written. The scenario
  `restricted` runs one end to end: an agent refused (its chat and
  mugen's), mugen's answer cut by length, `docs/restricted.jsonl`.
- `emacs`: Emacs's asks read as what they are, the velocity's round, the
  keys around them (Shift-Tab, M-m, M-e) and what emacs mode lets through,
  the status line's effort and speed, and the asks taken from a dir in
  order, half-written ones left (`bend/tests/EmacsCheck.bend`).
- `elisp`: `emacs/mugen.el` byte-compiles with no warning, and its ERT
  tests pass (`emacs/mugen-tests.el`: finding mugen or saying why not, the
  asks it writes, history, emacs mode, the chat, every key in the manual).
  The scenario `emacs` runs it in batch against the real mugen.
- The full screen has no flake check (it needs a terminal); drive it in a
  tmux server of its own: `tmux -L t new-session -d -x 110 -y 40 "MUGEN_DIR=...
  MUGEN_CLAUDE=... run/mugen"`, then `send-keys` (`S-Enter`, `-H` bytes for
  the mouse) and `capture-pane -p`. Pure modules run fast on the JS lane
  (`bend bend/tests/PrettyShow.bend`, `EditShow.bend`).
- `scenarios`: the app in pipe mode on both wires (`WIRE=claude`, the
  default, against `tools/fakeclaude.ts`, a stand-in for Claude Code's CLI
  that plays fakeapi.ts's scripts and calls our MCP server; `WIRE=api`
  against `tools/fakeapi.ts`), with the same `expect` for both
  (`tests/scenarios/*`: `input` or `run`, the fake's scripts, `expect`,
  `expect.<wire>` if a wire differs, optional `check`).

Outside nix: `nix develop` gives `bend`, `bun` and `jq`; build a
test with `bend bend/tests/X.bend -o run/x` (run/ is ignored by git).

## Laws

`bend/LAWS.bend` states what must hold of the prompt cache's arithmetic
(`bend/Cache.bend`, pure, on Base alone), `bend/PROOF.bend` proves each:
a request's input is its three counts and what was read is never more
than all of it; a share is never past 100 percent; counts and sums add up
in any grouping and order, nothing added changes nothing, and the input
of a sum is the sum of the inputs (so Usage.bend may sum the days side by
side). And of an agent's log read from its end (`bend/Tail.bend`): the
tail never starts past the log nor holds more than asked, a log no longer
than that is read whole, the tail's lines are the whole log's last (its
first, cut, dropped), and the rest's lines then the tail's are the whole
log's. `bend bend/PROOF.bend` checks the proofs (ALL PROOFS CHECK);
`--verdict` checks them again with BendTT's kernel, which upstream's bend
builds with Lean: the check `laws` runs it with bend-frp's bend (the
kernel built in the store), and by hand it is `nix run
github:hhefesto/bend-frp#bend -- bend/PROOF.bend --verdict`. A law is
proved only when that says ALL PROOFS CHECK; what a check or a scenario
shows is tested, not proved. Laws go where a module is pure and imports
no Sys (a foreign def is a promise the kernel refuses): Cache.bend,
Tail.bend, Print.bend (the gate for `mugen agy -p`: only one
successful result on a clean exit), and Move.bend (the outcomes after
selecting a record or failing to find its size). Not proofs of the
CLI, the JSON parser, or I/O.

## What is not Bend, and why

Everything that can be Bend is (the user, 11-28: "Port to bend anything
that can be written in bend"). What is not:

- `bend/effs/mu.c`: C effects Base lacks (a foreign effect is C, or JS, by
  Bend's design).
- `emacs/*.el`: Emacs's side, which runs inside Emacs.
- `tools/fakeclaude.ts`: the stand-in for Claude Code's CLI. It keeps
  stream-json open both ways with mugen while it runs mugen's MCP server as
  a child and talks JSON-RPC to it a line at a time; Base runs a child only
  to its end (`Process.run`), so a port needs C effects for a live child's
  pipes first.
- `tools/fakeapi.ts`: the stand-in for curl. fakeclaude.ts plays the same
  scripts with the same defaults and replies in its own process, and the
  scenarios' `expect` is one for both wires: it moves to Bend with
  fakeclaude.ts, not alone.
- Shell (`tools/*.sh`, `tools/memdiff/run.sh`): thin drivers of the checks
  (they start the programs and compare what they print and leave).
- The wrappers a CLI starts in (`cc.launch`, `cx.sh`: strings in
  Code.bend, Codex.bend): what must happen in the call's own
  process before the CLI takes its place (its group and files, codex's
  thread locked, put back and resumed).
- `tools/usage-import.sh` and `tools/usage-import.jq`: the import's
  driver, and jq taking a few fields from each line of Claude Code's
  transcripts (a transcript holds the whole view at every turn: 5 GB a
  month here, which jq reads in half a minute on all cores, and Bend's
  strings, a list a character, would not). What the fields mean, and
  everything after them, is `bend/tools/UsageImport.bend`.
- Python: none. `bend/tools/` holds what were tools/prompts.py, order.py
  and plus.py; `bend/tests/MemGen.bend`, what was tools/memdiff/gen.ts
  (`memdiff`'s random stream, the same bytes).

## Bend 2 traps (each cost real time here)

- **`Bool.pick` evaluates both arms, fully.** A recursive call in an arm is
  always made (exponential if both arms recurse; a scan that never stops if
  the recursion is meant to end). Worse, an arm holding a long structure
  that shares a tail with the other copies that whole tail: `tl.split` took
  48 s on 60 KB until its choice became a match. Branch with `match` on a
  Bool (or a Nat verdict) passed as a parameter; keep `Bool.pick` for small
  values.
- **A Nat is at most 2^48-1**, and a larger one ends the program ("a Nat
  past the largest immediate"). `K.ck.parse` of a text that is no date
  makes one (its U32 subtractions wrap), so a date read from a file is
  checked first (`Usage.bend us.date.ok`), in a `match`: `Bool.pick` works
  out the arm not taken too, and so the parse of what is no date.
- **No mutual recursion.** Loops are one function; "what comes next" is a
  parameter (a Nat verdict, or a small Data type like `ag.Next`). A helper
  that calls back into its caller is refused ("unfilled law is a dead claim").
- **Defs before callers.** `nix run .#order -- --fix FILE` reorders
  (`nix run .#order -- FILE` lists the calls to defs below their callers).
- **`match` only on parameters, in binder order, before any `let`.** Give a
  computed value its own def (`hb.take` → `hb.take.on(hb.turn(s), ...)`).
- **`+x` marks a Data value used more than once.** `nix run .#plus --
  FILE` adds them as the checker asks (it stops at the first other
  error). Types (pairs `A & B`, functions, `List<String>` from IO.args)
  can't be `+`: destructure pairs in a helper's
  `match`, never with `+` inside a tuple pattern, and pass Chans (Data) where
  a callback would be needed.
- **Annotate constructor literals bound by `+x = ...`** (`{ap.Ask{...} :
  ap.Ask}`) when the checker can't infer them.
- **`IO.now` is monotonic** (time since boot); dates use `mu.wall`.
- **Lists of pairs aren't Data**: use a record (`df.P{a, b}`).
- **Strings are lists of code points**: a lone surrogate can't exist, so
  where JS would keep half a pair we hold U+FFFD (the memdiff harness
  compares zooms through `toWellFormed`).
- **Literals**: `"\u{1B}"`, not `"\x1b"`; dotted names (`a.b`) are never
  binders.
- **Pairs are Type**: `+p = f(x)` fails when f answers `A & B` ("expected
  Data"); answer a small Data record instead (`pp.Two{a, b}`).
- **`[]` is no pattern in a match of many scrutinees**: write `Nil{}`
  (`case Nil{} _:`).
- **A `do` block's let needs its type**: `+x : T = v`.
- **`Bool.pick` again**: on the screen it is a render in an arm that costs
  (every block drawn anew at each key); a verdict parameter and a `match`
  (`pp.body.k`, `sc.attach`) keep the work to the arm taken.
- **A def or a continuation takes at most 247 words** ("an arity over
  247", naming neither). Records and sum types are unboxed into their
  fields' words, and `sc.S` is near the limit: add no field to it (new
  state goes in a field of a record of its own, as a list of one: `sc.Tr`'s
  `ag`), keep one `sc.S` live in a `do` block (take what you need of it
  before the next step consumes it: `tests/TailCheck.bend`), and change
  a part in a def that takes that part alone (`sc.ag.merge.tr`).

## Claude Code's wire

- A chat call is a background `claude -p` (Code.bend `cc.launch`): stdin is
  the FIFO `run/<who>.cc.in`, events go to `.cc.out` (read by polling, never
  a blocking open), MCP goes through `.cc.mcp.in`/`.cc.mcp.out` and a relay of
  `tail` and `cat`, and the group's leader is in `.cc.pid`. Don't reuse
  `run/<who>.out`, `.code` or `.pid`: the shell tool owns them.
- Our messages carry one cache mark (the first marked block). Claude Code
  adds three (its identity line, the system prompt, the last message), which
  makes the four the API allows. Marks are `ttl: 1h`, matching Claude Code's
  on a plan (`CLAUDE_CODE_PROMPT_CACHE_TTL=1h`).
- A message whose last text block starts with `/` and the name of one of
  Claude Code's own commands (`/goal`, `/model`, `/status`, ...) is run as
  that command, `--disable-slash-commands` or not (2.1.319): it never
  follows tool results, its answer is Claude Code's own (an output with
  `local_command_source`), and it is never said back. `cc.safe` (Code.bend)
  puts a space before every text block that starts with `/`. A result's
  `user_message_uuids` names the messages its turn used: one never said
  back ends the call (Agent.bend `ag.cc.result`), and a turn's end with a
  message still untaken waits `MUGEN_UNTAKEN` seconds at most
  (`ag.cc.clock`), then closes Claude Code's stdin (it still runs what it
  queued). Both go again as the next turn. Claude Code says a message back
  when its turn's API answer comes (a message after tool results: at once;
  several queued for a turn: each, the last one with all their texts).
  `tools/fakeclaude.ts` plays all of this.
- What Claude Code does with stream-json input (marks kept, mid-turn messages
  after tool results, ids said back with `--replay-user-messages`, as the
  next API answer comes) is its internal behaviour. Re-check it after an
  upgrade against a local capture server (`ANTHROPIC_BASE_URL`, a dummy
  key).

## Versions

`mn.version()` in `bend/Main.bend` is the one place the version lives
(`mugen --version`, `/version`). It is MAJOR.MINOR.PATCH, and it changes when
surface behavior changes, and only then: the command line, the screen and its keys,
the slash commands, what is printed, the tools and prompts the model sees,
the files under `~/.mugen`, the wires to the API or Claude Code. A refactor,
a test, a doc or a comment changes nothing. While it is 0.x: a change that
breaks something (a file format, a removed command or flag) bumps MINOR and
zeroes PATCH; an added or changed behavior bumps MINOR too; a fix with no
new behavior bumps PATCH. A small change takes the smallest bump, PATCH,
even when it shows: how a thing is drawn (a markdown table set as a table),
a color, a wording, a fix. MINOR is for what is new to use or breaks: a
command, a key, a flag, a file, a wire. Bump it in the commit that makes
the change, and add a line to `CHANGELOG.md`.

## Conventions

- Every def in a module is prefixed (`me.`, `hb.`, ...): a program's defs share
  one namespace.
- State is Data with accessor and `with.*` setter defs; events go through the
  hub, which is the only writer of the logs. stdout is the hub's off the full
  screen; on it, the screen's (Screen.bend), which the hub tells what to show
  (sc.Put, sc.State) and which sends it the lines typed (ev.Line).
- The JSONL records match the recorded ones byte for byte (`memdiff`
  checks).
- Nix sees only git-tracked files: `git add` new files before `nix build`.
