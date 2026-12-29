# mugen (無限)

One chat with an AI that never ends, in your terminal: *mugen* (無限) is
Japanese for "endless". It is Victor Taelin's
[UniiChat](https://github.com/VictorTaelin/uniichat) written in
[Bend 2](https://github.com/HigherOrderCO/bend).

Every message is logged verbatim, forever. A cheap model folds the log into a
binary tree of one-line summaries (at most 512 bytes each). Each turn is a
fresh API call that sees a 64 to 128 KB *view* of that tree, with recent
messages in detail and old ones coarse, and it `zoom`s into the tree whenever
it needs more. The chat runs tools on this computer (`shell`, `read`,
`write`, `edit`), starts subagents (`spawn`, `tell`), works toward a `/goal`,
and searches the web.

**[Read the guide](https://mugen.hhefesto.dev/guide.html)**
(https://mugen.hhefesto.dev/guide.html): every key, command and
setting on one page, a live site served by GitHub Pages.

![mugen in a real session: it launches two agents, their tabs show while they work, and their reports come back to one answer](docs/demo.gif)

## Run

mugen runs on one of three backends:

```sh
# On Claude Code's CLI (the default), signed in with a Claude plan
mugen login                          # once: runs `claude auth login`
mugen logout                         # signs it out (`claude auth logout`)
mugen                                # or `nix run github:hhefesto/mugen`

# On the Messages API, with an API key
export ANTHROPIC_API_KEY=...         # curl reads it; it never appears in argv
mugen --api                          # or `nix run github:hhefesto/mugen -- --api`

# Gemini models, through Google's Antigravity CLI (agy), on agy's own sign-in
agy                                  # once: sign in to your Google account (or /logout to switch)

# One reply without opening a chat, even if Claude isn't installed:
mugen agy -p 'What makes a function pure?'
printf '%s\n' 'Give a short example.' | mugen agy --model gemini-4-neon -p

# Or, in a running chat:
# /model                  (choose from the list, or `/model gemini-4-neon`)

# OpenAI's models, through OpenAI's Codex CLI (codex), on its own sign-in
codex login                          # once; then, in the chat:
# /model gpt-6.3-astra

mugen --version                      # e.g. `mugen 0.1.0`
```

**One chat, several terminals (Linux).** Start `mugen serve` once, then
run plain `mugen` or `mugen attach` in each local or SSH terminal as the
same Unix user. Each has its own draft, scroll position and size.
`/quit` detaches a client; the server and its work continue.
[Server operation, web console and limits](docs/server.md).

**One Gemini prompt.** `mugen agy [--model gemini-ID] -p [PROMPT]` uses
`gemini-4-carbon` by default. Omit the argument to send stdin (up to 4 MiB) as
one prompt, preserving line breaks. Prefer that for text you don't want
in your shell history or process list. The command opens a private
workspace, with no chat, MCP tools or history. It sends one user message
to the unmodified CLI in [headless streaming mode](https://antigravity.google/docs/cli/headless/),
then closes stdin. It prints only the final response. A failed exit or
missing, failed or duplicate result returns nonzero without a retry.
A fresh call is independent; the chat's `/model` is unchanged.

By default mugen checks that Claude Code is signed in at chat startup, and if it isn't,
says to run `mugen login`. If the sign-in lapses during a chat, run
`mugen login` in another window (or `/login` in the chat); the chat goes on
with the next message. To switch accounts, run `mugen login` again: it says
who is signed in now, and the account you sign in with takes its place
(`mugen logout` signs out first, if you'd rather). From inside the chat,
`/login` does the same: it shows a link (copied too, on the full screen);
sign in there with the account you want, and if the page shows a code,
paste it as `/login CODE`. The chat's next call goes with that account.

- **Claude Code (default).** mugen drives the official `claude` CLI in
  headless mode (`claude -p`), so it runs on a Pro or Max plan's login.
  Anthropic allows plan logins only in its own apps, which is why mugen calls
  `claude` instead of reusing its login. Claude Code runs each call's tool
  loop, and mugen serves its own tools to it over MCP. The plan's usage limits
  apply, including to the summaries (one Haiku call each). A turn stopped at
  a usage limit goes on by itself a minute after the limit resets, or at
  once when `/login` signs in to another account (if that account is at its
  limit too, it stops again and waits for that one's reset). So does a
  sign-in outside the chat, as `mugen login` in another window: while a
  turn waits at a limit, mugen watches Claude Code's credentials file.
- **API (`--api`, or `MUGEN_WIRE=api`).** mugen calls the Messages API with
  curl and runs the tool loop itself.
- **Gemini models, on agy with its own sign-in.** `/model` opens a list of
  Claude, Gemini and OpenAI models (`opus-5.5`, `sonnet-5.5`, `haiku-5.5`,
  `gemini-4-carbon`, `gemini-4-neon`, `gemini-4-hydrogen`, `gemini-4-argon`,
  `gemini-3.8-flash`, `gemini-3.1-pro`; `/model LABEL` takes any `gemini-` id
  too, as do `MUGEN_PICK` and `MUGEN_COMPACTOR`). Selecting a Gemini model
  runs the chat's calls on the unmodified Google Antigravity CLI (`agy`), on
  either wire above, using `agy`'s own sign-in (`agy` in a terminal to sign
  in with your Google account, `/logout` inside `agy` to switch accounts),
  while automatic summaries stay with Gemini. Auto uses `gemini-3.1-flash-lite`
  when you supply the dedicated paid key below. Otherwise it checks
  `agy models` for `gemini-3.8-flash` at low effort. If unavailable it tells
  you and uses the **Gemini chat model at low effort**, not Claude.
  Both agy routes share Gemini quota. `/compactor auto` checks again.
  A plain `/compactor` opens the picker; `/compactor haiku-5.5` pins Haiku
  even when you switch chat vendors. `/compactor auto` restores the defaults
  (Haiku beside Claude, Luna beside OpenAI, Flash beside Gemini). Auto
  and named choices use low effort by default. To pin another level,
  give it explicitly, e.g. `/compactor gpt-6-luna:medium`. Both
  settings persist in `view.json`, taking precedence over `MUGEN_COMPACTOR`.
  A change starts unfinished summaries on the new model without waiting
  for old calls. An old request already sent may finish and incur usage,
  but its result cannot overwrite a new one or release its slot.

  **Provider Relay** is off by default. `/relay on` starts on the current
  OpenAI model (Astra if elsewhere) with Luna, replacing any summary pin.
  If a chat, goal check or summary exhausts the provider's quota, it continues
  on Gemini Neon + Flash, then Claude Opus + Haiku. Without Flash access,
  the Gemini stage uses Neon at low effort for summaries. Each handoff
  sends chat context to the next provider using your existing access.
  No account rotation, no switch on a generic 429, no automatic loop.
  The stage persists across restarts. `/relay` reports it; `/relay off`
  stays with the current chat and auto summaries. Changing chat models or
  pinning a compactor also leaves Relay. Use `/relay on` to return to the
  first stage. The terminal status bar and mugen-app show the active pair.

  Flash-Lite is opt-in. It sends the summary input, including chat context,
  to Google. For eligible developer use only, supply a **separate** key file
  for a project with active billing under the [Gemini API terms](https://ai.google.dev/gemini-api/terms).
  Use `~/.config/mugen/gemini-paid-api-key` or set `MUGEN_GEMINI_KEY` to
  its path, not the secret. Supplying that file opts Gemini auto into
  paid API calls. The key itself does not
  certify the billing tier. No key is read from agy or the old default file.
  Select `/compactor gemini-3.1-flash-lite` or, if your project has prior
  Gemini 2.5 access, `/compactor gemini-2.5-flash-lite`. A missing key file
  leaves the previous choice in place.

  Under [Antigravity terms, §6](https://antigravity.google/terms/), running
  the unmodified Antigravity CLI in headless mode and configuring it via
  supported mechanisms (custom agents and MCP servers) is permitted; mugen
  never reads, stores or proxies Google OAuth tokens, and unsets
  `GEMINI_API_KEY`, `GOOGLE_API_KEY`, `AGY_ADC_AUTH`, `GOOGLE_GEMINI_BASE_URL`
  and `GOOGLE_APPLICATION_CREDENTIALS` (with `modelProvider: ""`) so calls use
  your Antigravity subscription rather than AI Studio API billing. `/model`
  checks `agy usage --json` and says so if `agy` is not signed in. mugen
  drives `agy` in headless mode, stream-json both ways, as it drives Claude
  Code: `agy` runs each call's tool loop, and mugen serves its own tools to it
  over MCP (`agy`'s own commands, files and pages are denied; its web search
  stays). Each call runs in a workspace of its own (`~/.mugen/run/NAME.agy`):
  the system prompt is a custom agent's (`.agents/agents/mugen.md`), mugen's
  MCP server is in `.agents/mcp_config.json`. An effort a model lacks runs as
  the highest it has under it (`xhigh` on carbon: `high`). `agy` takes text
  only: an image is named by its message's line, not sent. Your Antigravity
  plan's quota applies (`agy usage` shows what is left).
- **OpenAI's models, on codex with its own sign-in.** `/model
  gpt-6.3-astra` (or `gpt-6.2-sol`, `gpt-6-luna`: 11 to 13 in `/model`'s
  list; `/model LABEL`, `MUGEN_PICK` and `MUGEN_COMPACTOR` take any `gpt-`
  id) runs the chat's calls and its summaries (`gpt-6-luna:low`, unless
  `MUGEN_COMPACTOR` is set) on OpenAI's Codex CLI (`codex exec`, the
  equivalent of `claude -p`), on either wire above, with codex's own
  sign-in (`codex login`, a ChatGPT plan): mugen passes it no API key
  (`OPENAI_API_KEY` and `CODEX_API_KEY` are taken out of its environment),
  and `/model` says so if codex is not signed in. codex runs each call's
  tool loop, and mugen serves its own tools to it over MCP; codex's own
  shell, patches, apps, plugins, agents, images, browser, memories and
  hooks are off, its sandbox is read-only, and your codex config and
  project docs are not read (`~/.codex/AGENTS.md` and codex's list of
  skills still reach the model: codex has no switch for them). Its web
  search is on where Claude's is. `/effort` is low to max, `/speed fast`
  OpenAI's priority tier. `codex exec` takes one prompt: a message sent
  while mugen works is taken when its turn ends, and an image is named,
  not sent. OpenAI caches a prompt's start by itself, keyed by codex's
  thread, so a new thread a call would read almost nothing from the cache:
  the chat's turns resume one thread kept for them, and the summaries and
  goal checks share eight (one process writes a thread at a time), each
  thread put back to its first message before a call, which makes a view
  of 116 thousand tokens read 111 thousand from the cache where a thread
  of its own read 3 to 8. The threads are codex sessions
  (`~/.codex/sessions`) kept under `~/.mugen/run/codex`; `/cache` and the
  line after a turn show the share read, as on Claude.

**Caching.** Both backends send the same request layout: the system prompt,
then the view with one cache mark on its last whole 4-line block, then the
new message. The view only grows at its end between compactions, so each
turn reads the previous turn's prefix from the cache. On Claude Code the
marks last an hour. Claude Code's own context (CLAUDE.md, memory, git status)
is kept out of the prompt, so the prefix stays the same from call to call.

**The cache, seen.** When a turn ends, a dim line says what it read from
the cache: `cache 98% read: 3.5M of 3.6M in · start cold 6% · 72.9k
written, 40 new · 11.0k out`. The share is of all the turn's requests
(each tool call is one, and reads what the request before it wrote);
`start` is its first request, the one that finds the cache warm (half or
more of its input read) or cold. On `--api`, the counts come from each
response: if any response omits its usage, that turn's rate is unavailable,
not a percentage computed from only part of the turn.

`/cache` (or `mugen cache` from a shell,
whether a mugen runs or not) shows how it has been: the last turn, whole
and its start, as bars; the eight turns before it; and a row a day, with
how many of the chat's turns began warm and the share read by all
requests, the chat's turns, the summaries and goal checks, the agents
(`/cache 30`: thirty days; 7 if none is said):

```
now    last turn 12-06 19:49, 12 requests
 start █████████░ 98% warm: 231k of 235k
 whole █████████░ 99% 2.9M of 2.9M

 turns        start      whole reqs  input
 12-06 19:49   98% warm    99%   12   2.9M
 12-06 19:30   90% warm    96%   35   5.8M
 12-06 19:25    9% cold    89%   10   763k
 12-06 10:44    6% cold    98%   85  15.9M

days  began warm       all chat sums agent
12-06 ██░░░░     9/22  96%  98%  89%   98%
12-05 ███░░░    39/59  96%  97%  90%   98%
```

mugen keeps each request's tokens as it is made, a line of
`~/.mugen/run/usage/DAY.jsonl` (`{"date", "who": main or an agent,
"kind": turn, agent, sum or check, "call", "model", "first", "in",
"read", "made"}`: the tokens sent anew, read from the cache, written to
it). The requests made before it kept them (before 0.35.0) are in Claude
Code's own transcripts, which Claude Code keeps 30 days: `nix run
github:hhefesto/mugen#usage-import` reads them into `DAY.cc.jsonl` (jq
takes each line's fields, Bend does the rest), and can be run again at
any time: a request is never counted twice, and a day an earlier import
had more of stays as it was. The arithmetic (`bend/Cache.bend`) has its
laws proved (`bend/LAWS.bend`, `bend/PROOF.bend`): a share is never past
100 percent, the three counts are the whole input, and sums add up in
any grouping and order, so the days are summed side by side. No prices
are in mugen, so the page says tokens, not money.

**Transcripts.** On Claude Code, a turn's, an agent's and a goal check's call
are each saved as a Claude Code session (`~/.claude/projects/`), and your
user-level hooks run on them. With `MUGEN_DEBUG_DIR` set, each such call also
writes a Claude Code debug log there.

Status: the tests run offline, against stand-ins for both backends (see
Develop). A short live chat has run on a Max plan through `claude -p`, with a
tool call and cache reads. The `--api` backend has not yet run against the
live API.

On a terminal mugen takes the whole screen (and gives it back as it was
when you leave). It opens with a status (the account, the plan's limits,
the chat and its view, the models, the mode, the work dir, the goal, the
agents) and the chat's last messages, so a restart shows where you were:

```
▸ edit  ~/notes.txt                                       +1 −1
  │ @@ -1,4 +1,4 @@
  │     1   one
  │     2 - tow
  │     2 + two
                                                        21:40
● Fixed: tow is now two.
──────────────────────────────────────────────────────────────
⠼ mugen works · 12s · ▸ shell 9s  nix build .#mugen
⧗ 1 waiting: «and run the tests after» · C-s sends now
opus-5.5 · medium slow · summaries on haiku-5.5 · 87% left · auto
λ
```

Each entry is a block: your message (`❯`), mugen's reply (`●`, with a
little markdown: code, headings, bullets, tables), its summarized
thinking (`✻`, only after `/thoughts on`), and each tool call with its result: the command or
path asked, how it went (`✓ 0.4 s`,
`✗ exit 1`, `✂ cut`), its first lines of output, and for an edit or a
write the diff, with the file's line numbers, each line taken out on red and
each one added on green. Blocks come
open, whole: a click folds or opens one, `M-o` all of them (`C-o` too,
unless tmux takes it as its prefix). `PgUp`,
`PgDn` and the wheel scroll; `Home` on an empty input (or `M-<`) goes to
the top, `End` (or `M->`) back to the end. While scrolled up, nothing that
comes (a new entry, a result under its call, a message you send) moves what
you read, and `M->` follows the end again. Your messages and mugen's
answers show the time they were logged, dim, at the right of the blank row
over them (`21:40`), with the day where it changes (`Fri Nov 27 · 21:40`). `M-↑` and `M-↓` (or Emacs's `M-p` and `M-n`, or `M-{` and `M-}`) go to mugen's
answer before and after the one you read, past its thoughts, its tools and
what they said: the answer comes to the top, under the message it answers, and on back
through every answer of the chat (older ones read from its log). Under the chat:
what runs and for how long (the tool too), the messages waiting for mugen,
the status line (where mugen works, the model, its effort and speed, the
model that writes the memory's summaries, the context left before mugen
folds its oldest lines at 128 KB, the mode), and the input.

Keys:
- `Enter` sends. While mugen works, the message waits, and says so, and
  `↑` on an empty input takes it back to edit (until mugen reads it, at
  its next tool call or its turn's end): only the version you send at last
  is logged and shown.
- `Alt-Enter`: a new line. That is the one that works everywhere;
  `Shift-Enter` and `C-j` reach mugen only where the terminal sends them
  apart from `Enter`, and many send them as a plain `Enter`. A paste comes
  whole, as one message.
- `C-s` (`/now`): send the waiting messages now. A shell command mugen is
  running is cut, and mugen gets its output and your messages; else its
  turn stops and one starts with them. With no turn yet (the messages
  wait for the summaries before them), it says once what holds them: a
  usage limit, when it resets, and that `/login` to another account goes
  on now.
  A message that has waited 5 minutes with no tool returned does this by
  itself when a shell command is what holds it, and tells you.
- `C-g` (`/stop`): stop mugen's turn.
- `Shift-Tab`: the speed, round, the effort staying: `xhigh slow` →
  `xhigh fast` → `xhigh slow` (as `/speed next`). `fast` is the API's
  fast mode (Claude Code's `--fast-mode on`): the answer comes faster,
  each token costs more. The status line says effort and speed after the
  model (`opus-5.5 · xhigh slow`); a line under the chat says what it
  means and what comes next. The effort changes by `/effort` (till 0.25.0
  `Shift-Tab` went round it).
- `M-m`: plan mode, or back to auto mode (as `/plan` and `/auto`;
  `Shift-Tab` did it till 0.24.0, Claude Code's Alt-M does it too); the
  status line and a line under the chat say which.
- `M-e`: emacs mode, the input written from Emacs (below), or yours again.
- `Esc Esc`, `C-d`, `C-c` on an empty input (`/quit`): leave. `C-c` on
  text clears it (`C-y` brings it back).
- Emacs keys (`C-a`, `C-e`, `C-k`, `C-u`, `C-w`, `C-y`, `M-b`, `M-f`,
  `M-d`; `M-<` and `M->`: the text's start and end; `Home` and `End` in a
  text: its line's start and end); the region (`C-SPC` sets the mark,
  `C-w` cuts, `M-w` copies, to the clipboard too, `C-x C-x`, `C-x h`, `C-g`);
  kills that add up and `M-y` after `C-y`; undo and redo (`C-/`, `C-?`);
  `C-t`, `M-u`, `M-l`, `M-c`; the
  history (`↑`, `↓`, `C-p`, `C-n`, `M-r`, kept in `$MUGEN_DIR/history`),
  `Tab` completes a command (a `/help` topic, a word for `/words rm`).
- `Home` and `End` on an empty input: the chat's top and end (`M-<`,
  `M->` too). A drag over the chat copies the text as it is: a wrapped
  line comes as the one line it is.
- The spellcheck: as you write, a word hunspell (en_US) doesn't know is
  underlined in red. Left alone: the word being written (the one the
  cursor ends), code in backticks, a `!` command, paths, URLs and
  addresses, and words with a digit, a `_` or camelCase. Point at a red
  word with the mouse, or put the cursor in it, and its suggestions show in
  a box over it, the first lit: `M-s` takes that one, `M-1`..`M-5` (or a
  click) the one numbered, `Esc` closes the box (and is no first `Esc` of
  the two that leave). `M-S` replaces every red word with its first
  suggestion. **Your words:** `M-a` on a red word adds it to them (and
  its underline goes away), and on a word of yours takes it out; the
  box's `+ add` row does what `M-a` does. They are hunspell's own list,
  `~/.hunspell_en_US`, one word a line, so every mugen chat shares
  them. A word is kept in lowercase, so it may come capitalized too,
  unless it has a capital after its first letter (`GitHub`, `OAuth`).
  `/spell off` and `/spell on` turn the spellcheck off and on. mugen's
  package brings hunspell and its dictionary; run any other way it needs
  `hunspell` and `en_US` on the PATH, and says once if it can't run it.
- The mouse is mugen's: drag over the chat to select text (shown reversed;
  letting go copies it to the clipboard by xclip, and to tmux's buffer, and
  says so under the chat: `✓ copied 3 lines to the clipboard`). Outside
  tmux it also sends the text to the terminal's own clipboard by OSC 52,
  which Windows Terminal (so WSL), kitty, WezTerm, foot and iTerm2 take,
  over ssh too.
  `Shift`-drag is the terminal's own selection; `/mouse` hands the mouse
  to the terminal (and back). A drag held on the chat's top row, or under
  its last, scrolls the chat that way (three rows a tick), the selection
  growing with it, so it can be longer than the screen.
- **Copy mode** moves a point through the whole chat, as in Emacs:
  `C-x o` (Emacs's other window), or `C-SPC` on an empty input, goes into
  it, the point on the last row shown. `C-n` `C-p` `C-f` `C-b` (or the
  arrows), `M-f` `M-b`, `C-a` `C-e`, `C-v` `M-v`, `M-<` `M->` move it, the
  chat following; `C-SPC` sets the mark; `M-w` (or `C-w`, `Enter`, `y`)
  copies the region, as a drag does, and leaves; `C-g` unsets the mark, or
  leaves; `q` or `Esc` leaves, the chat scrolled where the point was. The
  chat holds still meanwhile; what came shows when it ends.
- **Answering mugen's questions**, as mugen-app does: a click on a
  question (a paragraph of an answer ending in `?`) puts its quote in the
  input (`> ` and the question), the cursor under it for your answer; a
  click on an answer it offers (an item of the list under it) puts the
  quote and that answer, and again takes them back. `M-q` goes into copy
  mode on the nearest question above; there `M-p` and `M-n` (`M-↑`
  `M-↓`) go from question to question, `Enter` (no region) or `>` quotes
  the point's, `1` to `9` put the answer of that number, `0` the quote
  alone.
- Agents: while subagents work, tabs follow the status line (`all`,
  `mugen`, each agent, `●` while it works). A click on one, or `M-←` /
  `M-→`, shows only that one's blocks (`all` is the whole chat again). An
  agent's tab shows its whole log, `docs/agent/NAME.jsonl`: as the tab
  opens, its last 128 KiB at once, and the rest, read in the background,
  before them when it comes (the view stays where it is): `Home` there
  reaches its first message, however long it ran (the chat itself keeps
  its last 400 blocks).

Commands:
- `!COMMAND`: run a shell command of your own, at once (mugen working or
  not), in the directory you started mugen in, by a fresh `$SHELL` (so a
  `cd` doesn't last). Its output shows as a block of yours (`[you] shell`),
  and the chat logs it as your message (the command, then its output,
  clipped as mugen's own shell output is), so mugen reads it at its next
  turn; it starts none (one that asks for a password does, below). One runs
  at a time; `/stop !` (or `/stop`) kills it.
  A command that asks for a password (`sudo` in it, or in the alias its
  first word names, as `!ns`) runs in a tmux window of its own beside
  the screen that sent it. For `mugen attach` that is **your tmux session**,
  not the server's private web console. The app shows only the console's
  own password prompts. Type the password at the sudo prompt, never in
  chat. Only sudo reads it; mugen never
  sees it, only what the command prints. mugen says which window (`0:2`:
  from another terminal, `tmux attach -t 0:2`), the window rings the bell,
  and while it runs the status line starts with "!ns waits for your
  password in tmux window 0:2" (sudo gives up after 5 minutes). Enter in
  that window, once the command ends, brings you back. Its end is taken as a
  message of yours is: it starts a turn, or reaches the running one at its
  next tool call, so mugen reads what it printed and its exit (`exit 1, in a
  terminal of its own`; `its window was closed`) and says whether it worked
  without your telling it. mugen asks you to run such commands (it can't type
  a password), and this way it goes on once they end. Outside tmux mugen
  won't run one.
- `/stop [name]`: stop the turn, or one agent (`/stop !`: your own command).
- `/now`: as `C-s`.
- `/goal TEXT`, `/halt`: set a goal, or drop it (`/goal clear` and
  `/goal off` drop it too). After each turn a check
  answers met, not met (mugen is told to keep working, with the next step
  it can take without your OK, and to do every such step before it ends
  the turn) or waiting on you (a note; nothing more till your next
  message), as when mugen's turn ended saying it is blocked and asking its
  questions. Two turns after a nudge that made no progress since your last
  message (no file written or edited, no commit, no new test result, at
  most 2 tool calls) stall the goal: the note "Goal stalled: 2 turns
  without progress.", and nothing more till your next message.
- `/model opus-5.5|sonnet-5.5|haiku-5.5`, `/effort low..max` (`/effort
  next`: the one after), `/speed slow|fast` (`/speed next`: the other,
  as `Shift-Tab`; `/speed` alone says which). `/thoughts on|off`:
  whether mugen asks the model for its thoughts summarized and shows
  them dim between its tool calls. Off at first: no call asks for them,
  so none comes; on or off they are kept nowhere (not in the chat, its
  memory or a file). It holds from the next call on, across restarts.
  Only the
  model picked answers: never an earlier one in its place (Claude Code's
  switch on a refusal or an outage is turned off). A refused turn is
  asked once more by mugen itself, with a note in the chat that says no
  model's thinking or reasoning is to be shown, quoted or asked for;
  refused again, it ends with "No reply: stopped: refusal" and the same
  reminder. A busy or unavailable model is waited and asked again.
- Where a vendor or its model restricts an answer, mugen says so where it
  happened, as a note in the chat: `restricted: KIND · VENDOR MODEL · in
  WHERE · CODE · request ID`. KIND is a refusal (Anthropic's stop_reason
  `refusal`, its stop_details' category; OpenAI's refusal field), blocked
  by a safety filter (Gemini's SAFETY, RECITATION, PROHIBITED_CONTENT,
  BLOCKLIST, SPII or promptFeedback.blockReason; OpenAI's content_filter;
  Anthropic's "Output blocked by content filtering policy"), stopped
  midway by safeguards (Claude Code went on: its notice "... safeguards
  stopped the response above"), or cut off by length (max_tokens and the
  like: no refusal). WHERE is mugen's turn, an agent's call (noted in its
  chat and in mugen's, so mugen can say what was refused), a summary or a
  goal check. The vendor's own words (an explanation, a block message,
  Claude Code's notice) are never put in the chat, which every later call
  reads: they show on the screen only, and are kept with the rest in
  `~/.mugen/docs/restricted.jsonl` (a JSON line each: whose chat, `""`
  mugen's, the note's place in it, when, the kind, vendor, model, code,
  words, request), where mugen-app reads them to show them at the note.
  Only signals a vendor sets are read: a refusal written as plain text is
  not guessed at, and no thinking or reasoning block is ever read for it.
- `/plan`: mugen reads and proposes, changing nothing. `/auto` lets it act.
  `M-m` switches between them.
- `/spell on|off`: the spellcheck (on as mugen starts); `/spell` alone
  switches it.
- `/words`: your words (the spellcheck's, `~/.hunspell_en_US`);
  `/words add WORD…` and `/words rm WORD…` change them (`Tab` completes
  `/words rm`'s).
- `/help`: the whole help: the keys used most, then every topic in full
  (`writing`, `working`, `reading`, `spell`, `modes`, `emacs`, `agents`,
  `meta`, `shell`, `remind`, `cache`, `commands`, `setup`); `/help TOPIC` one of them alone (`Tab` completes
  it); `M-?` opens it. It shows as a block wrapped to the screen, from its
  head when it is longer than the screen, which a click or `M-o` folds.
- `/version`: which mugen this is, as `mugen --version` says.
- `/remind WHEN TEXT`: a reminder. At WHEN (`+90m`, `2h`, `1d`, `30s` from
  now; `HH:MM`, the next one; `YYYY-MM-DD HH:MM` or `MM-DD HH:MM`, local)
  TEXT comes back to the chat as mugen's own message, "(mugen, not the
  user) Reminder #N ...", which starts a turn (or the running one reads it
  between its tool calls). `/remind` alone lists them, `/remind cancel N`
  drops one. mugen sets its own with its tool `remind` (to come back to a
  thing later). They live in `~/.mugen/reminders.json`, so a restart keeps
  them; one whose time passed while mugen was down comes at the start.
- `/image PATH` (or `/image` alone, for the clipboard's image, by xclip): the
  image goes with the message being written, as a line `[image
  docs/images/NAME]` in it (kept in `~/.mugen/docs/images/`). The turn's
  call sends the images its new messages name; `zoom(id, 1)` gives a
  message's images again, and `read` gives an image file whole (png, jpeg,
  gif, webp; 5 MB at most).
- `/login`: Claude Code signed in again, to switch accounts (`/login CODE`
  gives it the code its page shows).
- `/restart`: leave, and start mugen again at once in the same terminal
  with the same chat (after a rebuild, the new mugen).
- `/fresh [MODEL] TASK`: a fresh agent on the task, at once, on MODEL if given (below, Fresh agents).
- `/meta [laws|build] [MODEL] PATH [AIMS]`: Metamorphism Design, a codebase built again from its laws (below).
- `/ana TASK`: ana, the model you train, works on the task in this directory.
  `ana-mugen` (from ana's flake, on your PATH) runs like a `!` command, her
  session comes back as its output, and `/stop !` cuts it.
- `/cache [DAYS]`: the prompt cache, as each request found it (above, The
  cache, seen).
- `/yes [MORE]`: your go-ahead, sent as your message: "Yes, and use your own
  judgment. You may commit, push, update Nix inputs, rebuild this
  workstation and deploy.", then MORE if you add it.
- `/status`, `/mouse`, `/tree`, `/export`, `/quit`.

**Fresh agents.** A subagent sees the view (the chat's summaries) and
your instructions (`MUGEN_RULES`). A *fresh* agent sees neither: it is a
new mugen with no chat behind it, which knows only what its task says and
hands it (the text, the files and paths it names), so nothing in the chat
can steer its work. `/fresh TASK` starts one on your words, and mugen
starts them by its tool `spawn` with `fresh: true` (`{"tasks": [...],
"fresh": true}`). Its call gets a system prompt of its own (no view's
doc, none of your instructions), the devices, and its own log, which
begins `0|note: fresh subagent` and `1|user: TASK`; its tools are the
kit (`shell`, `read`, `write`, `edit`), the web search, and `zoom` on
its own chat only (a zoom of the view or of another agent, or a `date`,
is refused). It starts at once, waiting on no summaries. Its history
folds into the chat as any agent's: its log is
`~/.mugen/docs/agent/NAME.jsonl` (its tab, and `zoom("NAME")` from
mugen), `/fresh` leaves a note in the chat saying you started it and
on what, and its report comes back as a message (`[NAME] ...`) that
starts mugen's turn; `tell` reaches it as any agent, and it stays
fresh after a restart (its log's first note says so). It is clean
context, not a sandbox: its shell runs as you, so its task should name
what it may read.

**An agent's model, and blind agents' colour.** `spawn` takes `model`, a
label of `/model`'s list, for agents on another model than the chat's
(`{"tasks": [...], "fresh": true, "model": "fable-5.2"}`: Claude Fable
5.2, on usage credits); `/fresh MODEL TASK` does the same for a fresh
agent of yours (`/fresh fable-5.2 TASK`). The agent's first note names
it (`0|note: fresh subagent on fable-5.2`, then ` at effort E` if one
was given), and every call of its runs on that model, after a restart
too. A fresh agent is blind to the chat, and shows so: on the screen its
name, its report and its tab are magenta where a subagent's are cyan;
`run/state.json` names the fresh agents mugen knows (`blind`), and
mugen-app shows them in violet.

**Metamorphism Design.** `/meta [MODEL] PATH [AIMS]` builds the code at
PATH again from its laws, in two steps, each a fresh agent on MODEL
(`opus`, `fable`, or any label of `/model`'s list; else the chat's
model). Step 1, the catamorphism: an agent reads PATH and distills what
it defines into Bend laws, in a new directory beside it, `PATH-laws`:
`Spec.bend` (the words), `LAWS.bend` (the laws, over the names an
implementation must give), `README.md` (for the implementer: what to
deliver, the rules) and `flake.nix` (the Bend they are checked with);
PATH stays as it is, and `/meta` won't start when `PATH-laws` is there
already. Step 2, the anamorphism: when step 1's report ends with `LAWS
READY` and `PATH-laws` has `LAWS.bend` and `README.md`, mugen starts a
blind agent on the same model, told to read `PATH-laws` alone, which
builds the implementation there (`impl/`, and `PROOF.bend`: `bend
PROOF.bend --verdict` is the gate); the end of step 1's report says that
step 2 started, or why not. `/meta laws ...` runs step 1 alone, `/meta
build [MODEL] LAWSDIR [AIMS]` step 2 alone. AIMS, the words after PATH,
go to both agents as yours. Blind is an instruction, not a sandbox: the
agent sees nothing of the chat, but its shell runs as you. Each step's
run is kept in `~/.mugen/run/meta/NAME` (`bend/Meta.bend`, the tasks in
`bend/Prompts.bend`; `/help meta`).

For [mugen-web](https://github.com/hhefesto/mugen-web) (the chat in a
browser) and Emacs, mugen writes its state beside the log, in
`~/.mugen/run/`: `state.json` (mode, model, effort, speed, room left,
goal, agents, the messages waiting, account, limits; `"emacs": 1`),
`said.jsonl` (what it shows only on its screen: commands' replies,
`/status`, `/help`, `/cache`, and the line after each turn, kind `usage`), `term.json`
while a `!` command runs in a window of its own, and `usage/DAY.jsonl`
(each request's tokens, for `/cache`).

**From Emacs.** `emacs/mugen.el` (the flake's `packages.emacs-mugen`)
gives Emacs `M-x mugen`: a buffer to write mugen's messages in, beside its
own input, both at once. It finds the running mugen by its lock, and if
none runs says why and what to do (`s` there starts one in tmux). `C-c
C-c` sends (as if typed in mugen: into its history, a command run as one),
`M-p`/`M-n` walk mugen's history, `C-c C-k` stops, `C-c C-s` is `C-s`,
`S-TAB` the speed, `C-c C-p` plan or auto, `C-c C-l` shows the chat,
`C-c ?` every key. Your spelling is checked there too (flyspell on
mugen's hunspell `en_US` and your words, `~/.hunspell_en_US`): `C-c C-w`
fixes the word at point, `C-c C-a` adds it to your words. **Emacs mode** (`C-c C-e` there, or `M-e` here) hands
mugen's input to Emacs: it shows what you write there as you write it,
your own text kept aside till it ends (`M-e` again, or typing here, or
mugen-web's typing, gives it back). Emacs asks through files, a JSON
object each in `run/emacs/in/`, read five times a second and deleted;
nothing listens on a port. The manual: [docs/emacs.md](docs/emacs.md).

Whatever is running when you quit resumes at the next start. Leaving kills
every process the tools started; if mugen dies any other way, a watchdog
kills them within a second, and the next start kills whatever an earlier
one left, so no command outlives it.

In tmux it all works as is (the mouse and `PgUp` reach mugen whether
tmux's `mouse` is on or off; mugen asks for the mouse's moves too, mode
1003, for the spellcheck's box). The spellcheck's underline is curly and
red where tmux knows the terminal under it draws such (its `usstyle`
feature, e.g. `set -as terminal-features ',xterm-256color:usstyle'`), else
plain. mugen turns tmux's `extended-keys` on as it
starts, unless set, so `Shift-Enter` can come apart from `Enter` if the
terminal under tmux sends it apart (many don't: use `Alt-Enter`). It names its window `mugen`, shows
`mugen …` while mugen works, and rings the window's bell when a reply comes
while you look at another window.

A data dir is one chat, with one owner. A second interactive `mugen`
attaches to `mugen serve`; if the owner is a standalone terminal instead,
it reports which one holds the lock. For a separate chat, give it another
dir: `MUGEN_DIR=~/.mugen-2 mugen`.

`MUGEN_PLAIN=1` (or `TERM=dumb`, as in Emacs' shell) goes without the full
screen: lines as they come, a `λ` prompt, and a message of many lines
between two lines of `"""`. From a pipe (stdin not a terminal), each line
is a message, and mugen exits once stdin ends and nothing is running.

[The guide](https://mugen.hhefesto.dev/guide.html), a live page on
GitHub Pages, covers all of it. Its source is `docs/guide.html`: edit
that, push, and the page follows.

## From your phone: Tailscale on NixOS

mugen is a terminal app, so a phone reaches it the way it reaches any
shell: over ssh or mosh, here through a private [Tailscale](https://tailscale.com)
network, with mugen kept running in tmux. Nothing opens to the LAN or the
internet.

On the NixOS machine, in its configuration:

```nix
{
  services.tailscale = {
    enable = true;
    openFirewall = true;                  # tailscaled's UDP 41641: direct links, not relays
    extraSetFlags = [ "--operator=you" ]; # you run `tailscale up/down/set` without sudo
  };

  services.openssh.enable = true;         # ssh itself (port 22)

  # mosh survives the phone sleeping and changing networks; its UDP ports
  # open on the tailnet only.
  programs.mosh.enable = true;
  programs.mosh.openFirewall = false;
  networking.firewall.interfaces.tailscale0.allowedUDPPortRanges = [
    { from = 60000; to = 61000; }
  ];

  users.users.you.openssh.authorizedKeys.keys = [ "ssh-ed25519 AAAA... phone" ];
}
```

Rebuild (`sudo nixos-rebuild switch`), then once:

1. `tailscale login` (or `tailscale up`), open the URL it prints, and sign
   in with the account the phone will use. If it answers "Access denied:
   checkprefs access denied", the operator isn't set yet: run
   `sudo tailscale set --operator=you`.
2. In the admin console (https://login.tailscale.com/admin/machines),
   approve the machine if it asks, and pick "Disable key expiry" from its
   `…` menu, so the login doesn't lapse in 180 days.
3. `tailscale status` lists the machine; its MagicDNS name is its hostname.

On the phone: the Tailscale app, signed in with the same account. Then an
ssh/mosh client (Blink on iOS, Termux on Android) whose public key is in
`authorizedKeys`: `mosh you@HOSTNAME`, `tmux new -A -s main`, `mugen`. The
next time, the same two commands find mugen where you left it, and a reply
that came meanwhile has rung tmux's bell. To land in tmux on every login,
add to your shell's init: `[ -z "$TMUX" ] && [ -n "$SSH_TTY" ] && exec tmux new -A -s main`.
A swipe on the screen scrolls the chat (the phone's terminal sends it as the
wheel; mugen takes Conduit's and other xterm.dart apps' wheel too, which
comes with a Shift that isn't held). mugen notices Conduit when it starts
or a client of another width takes over (`Conduit noticed: swipe to
scroll`); swipe, rather than use Conduit's tmux-scroll key, which scrolls
tmux's history, not the chat.

`tailscaled` starts at boot and keeps the login; `tailscale down` and
`tailscale up` take the machine off the network and back.

## Settings (environment)

| Variable | Default | |
|---|---|---|
| `MUGEN_DIR` | `~/.mugen` | the chat: `main/`, `tree/`, `view.json`, agents' logs |
| `MUGEN_WORK` | `$MUGEN_DIR/work` | the tools' work dir, a dir per agent |
| `MUGEN_PICK` | `opus-5.5:medium:slow` | the chat's model, effort and speed |
| `MUGEN_COMPACTOR` | auto (Claude: Haiku, OpenAI: Luna, Gemini: Flash when available) | initial summaries' model (overridden by `/compactor`) |
| `MUGEN_GEMINI_KEY` | `~/.config/mugen/gemini-paid-api-key` | Paid-Tier Gemini Developer REST API key file for `gemini-*-flash-lite` / `gemini-api:ID` summaries |
| `MUGEN_RULES` | `$MUGEN_DIR/rules.md` | your instructions, appended to the system prompt |
| `MUGEN_JOBS` | `8` (`48` with `--api`) | summaries at once (each is a `claude` process on Claude Code) |
| `MUGEN_SYNC` | `1` | fsync each log write |
| `MUGEN_MAX_TOKENS` | `16000` | a reply's most tokens |
| `MUGEN_LATE` | `300` | seconds a message of yours waits before the shell command keeping mugen from reading it is cut |
| `MUGEN_UNTAKEN` | `10` | seconds mugen waits, after a turn's end, for Claude Code to take a message it was handed; then the call ends (Claude Code's input closed) and the message is the next turn |
| `MUGEN_WEB_SEARCH` | `web_search_20260209` | the web search tool's type (`--api`) |
| `MUGEN_WIRE` | | `api`: the same as `--api` |
| `MUGEN_CLAUDE` | `claude` | the Claude Code CLI to run |
| `MUGEN_AGY` | `agy` | Google's Antigravity CLI to run, for a Gemini model (on its own sign-in, `agy`) |
| `MUGEN_CODEX` | `codex` | OpenAI's Codex CLI to run, for an OpenAI model (on its own sign-in, `codex login`) |
| `MUGEN_TRANSCRIPTS` | `chat` | which calls Claude Code saves as sessions: `chat` (turns, agents, goal checks), `all` (summaries too), `none` |
| `MUGEN_DEBUG_DIR` | | where each chat call's Claude Code debug log goes (none if unset) |
| `MUGEN_PLAIN` | | `1`: not the full screen (lines as they come, a prompt) |
| `MUGEN_SHELL_MEM` | `75%` | each shell command's memory cap (systemd's `MemoryMax`: bytes, `K`/`M`/`G`, or a share of the RAM; no swap), in a scope of its own in `mugen.slice`, so a runaway command is killed alone; `off`: no scope. Needs systemd running your session; without it, commands run uncapped |

The data dir holds the log and the tree as JSON lines, a file per local day
(see AGENTS.md).

## Moving a data dir

Until 0.36.0 mugen kept its replies under the kind `unii`, UniiChat's name
for them. Since then a reply's kind is `mugen`, and the view, a zoom, the
screens and mugen-app know a reply by that alone. A data dir written
before 0.36.0 is moved once, with mugen quit:

```sh
mugen move unii        # the dir is MUGEN_DIR, or ~/.mugen
```

It writes `main/`, `tree/` and the agents' logs (`docs/agent/`) anew, under
`move.new/` in the dir:

- a reply's record gets the kind `mugen`, and its size (the bytes of
  `kind: text`) the difference between the two kinds;
- a message's own line in the tree (level 0) that begins `unii: ` begins
  `mugen: `, its size likewise;
- every other line is copied as it is, a line a crash cut short too.

`main.idx` and `tree.idx` are made for the new files, a slot a line as
mugen's own indexing gives it, and `idx.json` says where each log ends.
Every line changed is read back as JSON beside the line it was: the kind
and the size differ, and nothing else. Only when no line fails that are
the old logs and indexes renamed into `before-move/` (the backup: never
written to, read by nothing) and the new ones put in their place. If a
line fails, nothing is moved: the dir is as it was, with what was written
in `move.new/`.

What it leaves alone:

- The summaries (the tree's lines above a message's own). Their words are
  the model's, and they say `unii` both as a tag (`unii: ...`) and of the
  program by the name it had, which no rule tells apart: the view shows
  them as they were written.
- `view.json`, the input's history, the reminders, the images, the work
  dirs and `run/`.

It refuses to start while a mugen runs on the dir (it takes the dir's
lock), when `move.new/` or `before-move/` is there already, and when
`main/`, `tree/` or `docs/agent/` hold anything but `.jsonl` files. It also
refuses to relabel a user, tool, echo, work, ai or note record. It handles
the older five-field sorted layout and refuses an old reply in a layout
it cannot convert. With no replies of that kind, the files are copied
unchanged and the backup is still made. The renames at its end take a
moment; cut during them, each log or index is whole under one of its two
names: the old one in `before-move/`, the new one in `move.new/` until it
is in place.

The files are taken sixteen at a time and each one's lines turned in four
parts at once, side by side; the reads, the writes and the indexes' slots
are sequential: later entries must win if two records use the same slot.
Before moving a real chat, use a private copy to check the conversion
and allow space for both the originals and the new logs.

After a move, restart mugen-app's server if it runs on the dir (it keeps
the indexes' slots in memory). Keep `before-move/` until you have verified
the result. Do not reopen a moved dir with an older binary.

## Develop

`nix develop`, then see [AGENTS.md](AGENTS.md) for the layout, the tests
(`nix flake check` runs them all, including a step-for-step
test of the memory against recorded traces), and the Bend 2 pitfalls that shaped
the code.

The demo at the top is a real Claude session: `nix run nixpkgs#vhs -- docs/demo.tape`
records it again into `docs/demo.gif`. Then hold its last scene for 8 seconds
before it loops (vhs can't set one frame's delay):

```sh
nix run nixpkgs#gifsicle -- -b docs/demo.gif '#0--2' -d800 '#-1'
```

## License

Apache 2.0, like UniiChat (Copyright 2026 Higher Order Company), whose
design and code mugen ports to Bend 2. Its prompts began as UniiChat's
`prompt.txt`, word for word; they are mugen's own now (`bend/Prompts.bend`).
