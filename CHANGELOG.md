# Changelog

A version changes when surface behavior does (AGENTS.md, Versions).

## 0.49.1 (2026-12-29)

- Prompt wording (the user, 12-29: OK to edits 1-4 of the audit for
  wording that could read as a request for a model's internal process):
  the note after a refusal says only "The user wants results, actions and
  short conclusions only, in replies, files, tool calls and agents'
  tasks." (`bend/Hub.bend` `hb.refusal.rule`); a compaction retry's note
  ends "with nothing before or after it" (`bend/Tree.bend` `tr.only`);
  the compaction rules say "the reasons the user gave" and "skip it"
  (`bend/Prompts.bend` `pr.master`); `spawn`'s `effort` reads "Their
  effort level; by default, yours." (`bend/Tools.bend`).

## 0.49.0 (2026-12-29)

- A goal no longer nudges a stalled turn all night (the user, 12-29: one
  shell command a turn, "The goal isn't satisfied yet: keep working." all
  night). The goal check answers `no: STEP`, the next step mugen can take
  without the user's OK, and the nudge carries it, with what a turn does
  before it ends: every step that needs no OK, then end only when the goal
  is met or everything left needs the user (said once, with the
  questions). The check answers wait too when mugen's turn ended saying it
  is blocked and asking its questions. Two turns after a nudge, since the
  user's last message, that made no progress (no file written or edited,
  no commit, no new test result, at most 2 tool calls) stall the goal: the
  note "Goal stalled: 2 turns without progress." and no nudge till the
  user's next message (`bend/Hub.bend` `hb.stall.*`, `hb.goal.step`;
  `bend/Prompts.bend` `pr.goal`, `pr.goal.no`; the scenarios `goal-stall`,
  `goal-progress`).
  mugen.el's version header says 0.49.0 again (0.48.1 left it at 0.48.0).

## 0.48.1 (2026-12-28)

- M-Up (and M-p, M-{) at the top of the loaded chat goes on to older
  answers from the log when the chat's oldest block is an answer of
  mugen's (the user, 12-28: at today's start of the loaded chat it did
  nothing). The chat keeps its newest 400 blocks and, before them, only
  the messages and answers, so after a long day its oldest block is often
  an answer: M-Up found that answer again, already on the top row, and
  the chat did not move. An answer M-Up would not move to now counts as
  none above, so the log is read as when there is none
  (`bend/Screen.bend` `sc.ans.above`; the check `find`).

## 0.48.0 (2026-12-22)

- Where a vendor or its model restricts an answer, the chat says so where
  it happened (the user, 12-22: "I want mugen and mugen-app to explicitly
  show where anthropic or any model is restricting a response"): a note
  `restricted: KIND · VENDOR MODEL · in WHERE · CODE · request ID`, for a
  refusal (Anthropic's stop_reason and stop_details, Claude Code's own
  refusal message, and the refusal it falls back from to another model;
  OpenAI's refusal field and refusal part), a safety
  filter's block (Gemini's finish and block reasons, OpenAI's
  content_filter and content_policy_violation, Anthropic's content
  filtering error), an answer Claude Code's safeguards stopped midway and
  went on from, and one cut off by length, in mugen's turn, an agent's call
  (in its chat and mugen's), a summary or a goal check. The vendor's words
  show on the screen only and go, with the rest, to the new
  `docs/restricted.jsonl`, never into the chat. `bend/Restrict.bend`, the
  check `restrict`. The stand-in for Claude Code says an API's refusal as
  Claude Code 2.1.347 does (its own message, the API's stop_details).

## 0.47.4 (2026-12-21)

- Default every automatic and named compactor to low effort. Keep
  explicit levels and report the live compactor effort to mugen-app.

## 0.47.3 (2026-12-20)

- Luna summaries default to low effort, both automatically and when
  chosen by name or number. Explicit efforts and saved pins still win.

## 0.47.2 (2026-12-18)

- The shell tool keeps a command's `${name}`: since 0.46.1 systemd, which
  runs each command in a scope of its own, replaced every `${name}` in the
  command with its own variable of that name, mostly nothing, before the
  shell saw it (`x=1; echo "${x}"` printed an empty line; `$x`,
  `${x:-y}` and `${x:+y}` were kept). The scope is now started with
  `--expand-environment=no`. A script in a file was never touched: only
  the command's own text was. A result of a command with `${name}` in it,
  run between 0.46.1 (12-15) and this, may be wrong.

## 0.47.1 (2026-12-16)

- A screen that attaches, or reattaches after a `/restart`, shows the
  version of the mugen that answers it (`mugen 0.47.1`), under `attached to
  mugen` (the user, 12-16: "After a restart mugen should show the mugen
  version"). The server says it, to that screen alone, so a screen of an
  older mugen left running across the restart shows the new version too.

## 0.47.0 (2026-12-16)

- The model's thoughts are off: no call asks for them (Claude Code runs
  without `--thinking-display`, the API with `display: omitted`, codex
  with `model_reasoning_summary="none"`), so none comes and none shows.
  `/thoughts on` asks for them summarized again and shows them dim, as
  before; `/thoughts off` stops; `/thoughts` alone says which, and so
  does `/status`. The choice is kept across restarts (in `view.json`,
  with the pick) and holds from the next call on. A summary or a goal
  check never asks for them.
- Thoughts are written nowhere: `~/.mugen/run/thoughts.jsonl` (what
  mugen-app showed them from; 51 MB by 12-16) is no longer written. An
  old one can be deleted.

## 0.46.4 (2026-12-16)

- A summary's line is the summarizer's own words only: a block of
  deliberation a model wrote before it as text (`<thinking>...`,
  `<think>`, `<reasoning>`, ...) is dropped, never kept in the memory and
  never sent back to a model. Before, a line too long was pasted back
  whole with "write the whole line again": with such a block in it, that
  asked a model to write reasoning out again, and the model's safeguards
  refused it (category `reasoning_extraction`). Measured on the 62904
  such retries up to 12-16: 13668 of the 15041 whose line began with such
  a tag were refused, 152 of the other 47863; of the 9711 calls refused
  since 12-07, 9506 were these. An answer that was all block is asked
  again with a note that holds none of it.
- A turn the model's safeguards refused is asked once more by mugen
  itself, in a new call, with a note kept in the chat: no reasoning
  extraction of any kind (no model's thinking or reasoning shown, quoted,
  restated, summarized, asked for, or read from session logs). Refused
  again, the turn ends with its "No reply" note, which says the same.

## 0.46.3 (2026-12-16)

- Answering a question puts a blank line between its quote and the
  answer, which closes the quote: the answer is no longer drawn inside
  it. An answer right under its quote, as before, is still read,
  replaced and taken back.

## 0.46.2 (2026-12-16)

- A Claude Code refusal (a model's safeguards declining a request) is shown
  on the screen and in mugen-app, and no longer saved to the chat as
  mugen's reply: its explanation, saved, went into every later request.
  The turn's "No reply" note says "stopped: a refusal" and that the
  details are on the screen (the API wire's note is as before).
- A refused summary or call is `fail`, not `down`: before, a refused
  summary was asked again every minute, holding its job slot, until
  mugen was restarted.
- Prompt wording: the system prompt, the zoom tool and the
  interrupted-turn note no longer ask to restate things "close to
  verbatim", "word for word" or from a "whole chat" or "transcript".

## 0.46.1 (2026-12-14)

- Run each shell command (the model's, and your `!command`) in a systemd
  scope of its own in `mugen.slice`, capped at `MUGEN_SHELL_MEM` (default
  75% of RAM, no swap; `off` for none), at an OOM score of 500. A command
  past its cap is killed alone, and the call ends with “out of memory,
  killed”. Before, an OOM kill of a command made systemd stop mugen's
  whole group, mugen with it. Without a user systemd, commands run as
  before.

## 0.46.0 (2026-12-14)

- Add opt-in provider Relay (`/relay on`): OpenAI + Luna, Neon +
  Flash, then Opus + Haiku. Hard quota failures advance the route;
  ordinary service errors and stops do not. Publish the stage in the
  terminal and to mugen-app.

- Keep auto summaries on the chat provider: Claude Haiku, OpenAI Luna,
  Gemini 3.1 Flash-Lite with a configured paid key, otherwise 3.8 Flash
  if listed by agy or the signed-in Gemini chat model at low effort.
- Start unfinished summaries on a newly selected model immediately.
  Discard late results from the old model. Let the app switch models via
  the command inbox even on a headless server or with a busy terminal.

## 0.45.1 (2026-12-13)

- Restore the `!ns` password window beside the attached terminal that
  sent the command, even across different tmux servers. A missing pane
  refuses the command instead of silently opening it in the web console.
  Commands from the web console keep their tailnet-only prompt.
- Fix the missing end-of-turn cache report on `--api`. The screen and
  mugen-app get one weighted hit rate across all requests in the turn,
  including tool calls, and a separate first-request rate. A missing
  measurement yields “unavailable”, not a partial hit rate.

## 0.45.0 (2026-12-13)

- `/compactor [LABEL[:EFFORT] | auto]` (alias `/summaries`) sets the memory
  summary model live at any time, across vendors, persisted in `view.json`,
  and cancels/restarts in-flight summaries when the summary model changes.
  Plain `/compactor` opens a picker across terminal (`Screen.bend`), Emacs
  (`C-c C-u` / `mugen-compactor`), and `mugen-app`. `/compactor auto`
  restores per-vendor defaults and overrides `MUGEN_COMPACTOR`.
- Paid-Tier Gemini Developer REST API wire (`GeminiApi.bend`) for
  `gemini-*-flash-lite` (`gemini-2.5-flash-lite`, `gemini-3.1-flash-lite`,
  `gemini-3.5-flash-lite`) and explicit `gemini-api:ID` summary models via
  `curl` using `~/.config/mugen/gemini-paid-api-key` (`MUGEN_GEMINI_KEY`, never
  passed in argv and never touching `agy`'s OAuth sign-in). Implicit prefix
  cache hits (`cachedContentTokenCount`) are logged to `run/usage/DAY.jsonl`.
- Auto summaries beside a Gemini chat now default to `haiku-5.5` (instead of
  `gemini-4-hydrogen`, which ran at ~0.4% cache hit on `agy` and burned
  Antigravity's shared Gemini quota). `Compactor.bend` routing and precedence
  invariants are proved in `LAWS.bend` / `PROOF.bend`.

## 0.44.0

- `mugen serve` owns a chat on Linux. Use `mugen attach` or just
  `mugen` in each terminal, local or over SSH. Independent screens
  share turns and status; /quit detaches an attached screen, and
  attached screens reattach by themselves after a /restart.

## 0.43.0 (2026-12-12)

- The usage-limit note shows reset and automatic retry side by side on
  the same 24-hour clock, including the date across midnight.
- `/yes [MORE]` sends the user's go-ahead as their message: "Yes, and use
  your own judgment. You may commit, push, update Nix inputs, rebuild this
  workstation and deploy.", then MORE if given (the user, 12-12: "I want a
  mugen command '/yes' that tells the working model 'Yes and use your
  criteria. You can commit, push, update nix inputs, build current
  workstation and deploy'"). Tab completes it, Emacs' `mugen-command`
  offers it, `/help` names it; scenario `yes`.
- The line after a turn (the share read from the prompt cache, as the
  screen shows it dimmed) is written to `run/said.jsonl` too, as kind
  `usage`, so mugen-app shows it (the user, 12-12: "I'm also not seeing the
  cache hits in mugen-app"). Scenario `basic` checks one a turn.

## 0.42.0 (2026-12-12)

- Gemini models (`/model gemini-4-neon`, `gemini-4-carbon`, etc., and
  `mugen agy -p`) now run on the unmodified Google Antigravity CLI (`agy`)
  using `agy`'s own sign-in (your personal Google Antigravity subscription,
  permitted under Antigravity Terms §6 for headless CLI + custom agents +
  MCP), instead of forcing `modelProvider: "gemini"` and
  `~/.config/mugen/gemini-api-key` (`MUGEN_GEMINI_KEY` is removed).
- `agy` runs with `GEMINI_API_KEY`, `GOOGLE_API_KEY`, `AGY_ADC_AUTH`,
  `GOOGLE_GEMINI_BASE_URL` and `GOOGLE_APPLICATION_CREDENTIALS` unset and
  `modelProvider: ""`, so ambient API keys never override your Antigravity
  subscription; mugen never reads or touches Google OAuth tokens.
- `/model` checks `agy usage --json` (mirroring `codex login status`),
  `/status` reports `agy`'s own sign-in, and `/login` while on Gemini
  explains to run `agy` in a terminal (or `/login claude` for Claude Code).

## 0.41.0 (2026-12-12)

- `mugen move KIND`: with the chat closed, convert pre-0.36 replies
  and their level-zero tree labels, rebuild both indexes and keep the
  original logs and indexes in `before-move/`. Summaries stay intact.
  See README, Moving a data dir. This also works on a copy via MUGEN_DIR.

## 0.40.0 (2026-12-12)

- `mugen agy [--model gemini-ID] -p [PROMPT]` asks Google's official
  Antigravity CLI once, from an argument or stdin. It prints just the
  reply and never loads the chat, its tools or another provider's login.
  Gemini stays API-key-only, including in the chat. Start agy with a clean
  environment and refuse empty, shared or malformed key files.

## 0.39.0 (2026-12-11)

- OpenAI's models, on OpenAI's Codex CLI (the user, 12-11: "add
  integration for openai models into mugen. I want to test the new Astra
  within mugen with codex. Use the equivalent to `claude -p` for `codex`"):
  `/model gpt-6.3-astra` (or `gpt-6.2-sol`, `gpt-6-luna`, any `gpt-` id;
  11 to 13 in `/model`'s list) runs the chat's calls on `codex exec`, on
  either wire, with codex's own sign-in (`codex login`, a ChatGPT plan: no
  API key of the environment's is passed on). codex runs each call's tool
  loop and mugen serves its tools to it over MCP, as with Claude Code and
  agy; codex's own shell, patches, apps, plugins, agents, images, browser,
  memories and hooks are off, its sandbox read-only, and none of your
  codex config is read (your `~/.codex/AGENTS.md` and codex's skills' list
  still reach the model: codex has no switch for them). Its own web search
  is on where Claude's is, and shows as a tool with what it found.
  `/effort` is low to max, `/speed fast` is OpenAI's priority tier.
  `MUGEN_CODEX` names the codex to run.
- Summaries beside an OpenAI model are on `gpt-6-luna` at medium (the
  user: "An equivalent to Haiku also has to be chosen for the openai
  stack"), unless `MUGEN_COMPACTOR` is set; the status line and `/status`
  say it.
- The prompt cache on codex (the user: "you should also be able to show
  cache hit and adjust for that"). Shown: a turn's line and `/cache` count
  what codex says the cache gave (`cached_input_tokens`), as they do
  Claude's. Adjusted: OpenAI keys its cache by codex's thread, and a new
  thread a call (`codex exec`'s way) read 3 to 8 thousand tokens of a view
  of 119 thousand; so the chat's turns resume one thread kept for them,
  and the summaries and goal checks share eight (codex lets one process
  write a thread at a time), each put back to its first message before a
  call: the same view then read 111 of 116 thousand from the cache. The
  threads are sessions of codex's (`~/.codex/sessions`, one a thread, its
  file put back each call) kept under `~/.mugen/run/codex`.
- What codex can't do yet: a message sent while it works is taken when its
  turn ends, not between its tool calls (`codex exec` reads one prompt);
  an image is named, not sent; a usage limit of the plan's is said as
  codex says it, and mugen does not go on by itself when it resets.

## 0.38.2 (2026-12-11)

- The status line says which model writes the memory's summaries (the
  user, 12-11: the bar "should also include which model is doing the
  summaries for mugen's memory"): `fable-5.2 · xhigh slow · summaries on
  haiku-5.5 · 46% left · auto`. It is the compactor in force, as `/status`
  and `/model` already said it: `MUGEN_COMPACTOR`'s, else haiku-5.5 beside
  a Claude model and gemini-4-hydrogen beside a Gemini one, so it changes
  with `/model` (Hub.bend `hb.status.sum`). mugen-web reads the same
  model from `run/state.json`'s `compactor`, which was already there.

## 0.38.1 (2026-12-11)

- An agent's tab opens at once, however long its log (the user, 12-11,
  asked whether a switch should read only the log's end: "Yes, and have
  the rest be loaded asynchronous in the background. Add laws for
  this."). A switch read the agent's whole log
  (`docs/agent/NAME.jsonl`) and parsed it before the tab showed, seconds
  for a log of megabytes; now it reads the log's last 128 KiB
  (`bend/Tail.bend` `ta.most`, Store.bend `st.agent.tail`: its whole
  lines, the first, cut, dropped) into the tab at once, and the rest is
  read and parsed in the background (`st.agent.rest`, its halves on
  their own cores) and sent to the screen (`sc.AgRest`), which makes the
  tab's blocks again: the rest's, then the tail's and the calls the tab
  took meanwhile, each with the id it had, so the view held on a row
  stays there. A switch while the rest is read starts a load of its own,
  and an earlier load's rest, or one of a tab left, is dropped
  (`sc.ld.gen`). Before the rest comes the tab's colour is the hub's
  word on the agent; the log's first note sets it once the rest is in.
- Laws (`bend/LAWS.bend`, proved in `bend/PROOF.bend`, ALL PROOFS CHECK
  and `--verdict` too): the tail never starts past the log nor holds
  more than asked, a log no longer than that is read whole, the tail's
  lines are the whole log's last, and the rest's lines then the tail's
  are the whole log's (`tail_from_le`, `tail_from_size`, `tail_size_le`,
  `tail_short_whole`, `lines_cut`, `tail_lines`, `rest_app`,
  `rest_tail`, `rest_whole`, `rest_one`).
- The flake check `tail` (`bend/tests/TailCheck.bend`): the tail and the
  rest at every byte of a log with wide characters (a tail starting
  inside one), never more read than asked; the tab on a long log, its
  tail at once, the rest put before it with a call taken meanwhile, ids
  kept; a stale answer, two switches, a tab left before its rest came; a
  short log whole at once with no rest read.
- AGENTS.md: the Tail module, the `tail` check, the laws, and the trap
  of a def or continuation of over 247 words (`sc.S` is near it, so the
  tab's load state is a list of one in `sc.Tr`).

## 0.38.0 (2026-12-10)

- Metamorphism Design, `/meta [laws|build] [MODEL] PATH [AIMS]` (the
  user, 12-10: "the workflow we did for telomare-laws for any given
  codebase. First step is to distill the codebase’s definitions into bend
  laws, and then give those laws to a blind agent to do the
  implementation of those laws ... I also want to be able to choose the
  model (opus, fable)"). Two fresh agents on MODEL (`opus`, `fable`, or
  any label of `/model`'s list; else the chat's). Step 1, the
  catamorphism: an agent reads PATH and writes the laws into a new dir
  beside it, `PATH-laws` (`Spec.bend`, `LAWS.bend`, `README.md` with its
  section for the implementer, `flake.nix`), PATH left as it is; `/meta`
  refuses when `PATH-laws` is there already, or PATH isn't. Step 2, the
  anamorphism: when step 1's report ends with `LAWS READY` and
  `PATH-laws` has `LAWS.bend` and `README.md`, the hub starts a blind
  agent on the same model, told to read `PATH-laws` alone (an
  instruction, not a sandbox), which builds `impl/` and `PROOF.bend`
  there; step 1's report ends with a line that says step 2 started, or
  why not (stopped, failed, no `LAWS READY`, a file missing), and a later
  report of the same agent tries again. `/meta laws` runs step 1 alone,
  `/meta build [MODEL] LAWSDIR` step 2 alone. The words after PATH are the
  user's aims, handed to both. Each step's run is kept in
  `run/meta/NAME` (step, next, model, path, laws, aims, by). The tasks
  are in `bend/Prompts.bend`, the words and verdicts in `bend/Meta.bend`
  (pure; the flake check `meta`), `/help meta`, Tab completes `/meta`,
  `/meta laws`, `/meta build`, and Emacs's `mugen-command` offers it. The
  scenario `meta` runs both steps end to end on the fakes.

## 0.37.0 (2026-12-10)

- An agent on a model of its own, and blind agents in a colour of their
  own (the user, 12-10: "Are we able to make a blind subagent that's fable
  (and not opus as what the general chat is). If not, work on that. I also
  want blind agents to show differently to regular subagents (a different
  color could do)"). `spawn` takes `model`, a label of `/model`'s list:
  `fable-5.2` (Claude Fable 5.2, on usage credits) is new there, last, so
  the others keep their numbers. `/fresh MODEL TASK` starts a fresh agent
  on it (`/fresh MODEL` alone asks for the task). The agent's first note
  says it ("fresh subagent on fable-5.2", then " at effort E" if one was
  given), and its calls run on that model whatever the chat's, after a
  restart too (the note is read back), at an effort that model has. A
  model not in the list is refused ("No model X; one of ..."). /model's
  list numbers past 9 line up, and its prompt says how many there are.
- A fresh agent (blind: it sees nothing of the chat) shows in magenta
  where a subagent shows in cyan: its name on its blocks, its report and
  its tab. The hub names them to the screen (a fresh agent's first note
  does too, at once), `run/state.json` has `blind` (the fresh agents the
  chat knows) for mugen-app, and an agent's tab of an earlier run reads
  its log's first note.

## 0.36.0 (2026-12-09)

- mugen is mugen everywhere (the user, 12-09: the old name "shouldn't be in
  my nix files nor in my bend files (in any file other than the README)",
  and replies "should be tagged with mugen"). A reply's kind is `mugen`:
  in the log (`main/`, `tree/`, the agents' logs), in the view, in a zoom,
  in an agent's chat, in a pipe's lines, in Emacs and in mugen-app. The
  prompts are mugen's own, written in `bend/Prompts.bend` (no longer
  generated, no name swapped in when they are sent); the goal check's moved
  there. Breaks the data dir: a log from before 0.36.0 needs its replies'
  kind rewritten (and its indexes made anew) before 0.36.0 opens it.
- The checks that ran the program mugen was ported from (`memdiff`,
  `merge`, `goldens`, `prompts`) now check against what it did, recorded
  once in `tests/reference` from the same streams and cases (all passing
  there, both sides); its flake input is gone. `prompts` is gone with the
  generator; a new check, `name`, fails if any file but README.md (its
  credit) names that program.

## 0.35.0 (2026-12-06)

- The prompt cache, seen (the user, 12-06: "work on showing in mugen the
  cache hit. (I want a simple way to visualize if I'm getting and have
  been getting cache hits and how much)"). mugen keeps each request's
  tokens as it is made (sent anew, read from the cache, written to it),
  a line of `$MUGEN_DIR/run/usage/DAY.jsonl`: a turn's and an agent's
  from Claude Code's outputs (a message once, the first of its turn
  marked), a summary's and a goal check's from its run, a step's on
  `--api`, a result's on agy. The line after a turn says the share read
  and how the turn began: `cache 98% read: 3.5M of 3.6M in · start cold
  6% · 72.9k written, 40 new · 11.0k out` (it was `cache: 3.5M read,
  72.9k written, 40 new in, 11.0k out`). `/cache [DAYS]` (and `mugen
  cache [DAYS]` from a shell) shows the last turn, whole and its start,
  as bars, the eight turns before it, and a row a day (how many of the
  chat's turns began warm, the share read by all requests, the chat's
  turns, the summaries and goal checks, the agents), 42 columns wide so
  mugen-app's card shows it on a phone. `nix run .#usage-import` reads
  the requests made before (Claude Code's transcripts, 30 days) into
  `DAY.cc.jsonl`. `bend/Cache.bend` (pure, `ca.`) with its laws proved
  (`bend/LAWS.bend`, `bend/PROOF.bend`, the check `laws` with
  `--verdict`), `bend/Usage.bend` (`us.`), `bend/tools/UsageImport.bend`;
  checks `usage`, `usage-import`, `laws`; `/help cache`.

## 0.34.0 (2026-12-05)

- mugen's questions quoted into the input, as mugen-app does (the user,
  12-05: "In mugen (terminal version) I want to be able to navigate to a
  question (either with point or a mouse click) and have that question be
  quoted in the edit text box for an easy copy-paste substitute. Similar to
  what mugen-app already does."). A question is found as mugen-app finds
  it: a paragraph (or a list's item) of an answer, outside code, ending in
  `?`; it offers the items of the list under it (2 to 9), else `Yes` and
  `No` when it asks leave. A click on one of its lines puts its quote in
  the input (`> ` and the question, white space squashed, cut to 200
  characters: mugen-app's), the cursor on the line under it; a click on an
  answer it offers puts the quote and that answer, again takes them back;
  a quote already there keeps what is written under it. `M-q` goes into
  copy mode on the nearest question above; in copy mode `M-p` and `M-n`
  (`M-Up`, `M-Down`, `M-{`, `M-}`) go to the question before and after,
  `Enter` with no region (or `>`) quotes the point's, `1` to `9` put the
  answer of that number, `0` the quote alone, and copy mode ends.
  `bend/Ask.bend` (pure, `ak.`), the screen's Questions; checks `ask`
  (bend/tests/AskCheck.bend) and more cases in `copy`.

## 0.33.0 (2026-12-04)

- Fresh agents (the user, 12-04: "I want to be able to spawn subagents
  with no extra context other than something explicitly given. Make a
  command for that too. This subagent should act like a brand new mugen
  with no transcript history and also should fold into the general mugen
  parent's history"), as telomare-laws' implementer was started, sealed
  off with only the laws and a brief. `/fresh TASK` starts one on the
  user's words, at once; mugen starts them by its tool `spawn` with
  `fresh: true`. A fresh agent's call has a system prompt of its own (a
  new mugen, its task all it is given: no view's doc, none of the user's
  instructions, `MUGEN_RULES`), the devices, and its own log (its first
  note `fresh subagent`, then its task); no view. Its tools: the kit, the
  web search, and `zoom` on its own chat only; the hub refuses its zoom of
  the view or another agent, and its `date`. It starts at once (no wait on
  summaries), and stays fresh when told more (`tell`) or after a restart
  (its log's first note says so). It folds into the chat as any agent:
  its log in `docs/agent/NAME.jsonl`, its tab, `zoom("NAME")`, its report a
  message that starts mugen's turn; `/fresh` also leaves a note in the
  chat, who started it and on what. Clean context, not a sandbox: its
  shell runs as the user. (Hub.bend `hb.fresh.*`, `hb.agent.*`, the agent's
  `clean`; Tools.bend `tl.fresh`; scenarios `fresh`, `fresh-cmd`,
  `fresh-tell`.)

## 0.32.0 (2026-12-01)

- No more freeze in a search (the user, 12-01: "I had to kill mugen because
  it became unresponsive. I couldn't type anything or copy anything ... one
  of my cpu cores working heavily"). A search of the chat (`C-r`, or `C-s`
  on an empty input with nothing waiting) for text the chat lacks read the
  log back by itself, 4000 messages at a time, to its first, laying out and
  searching again all it had read each round, on mugen's one loop: on a
  copy of the real log (125,000 messages) one core at 100% for minutes, and
  `C-g` taking 4 s after 150 s, while every key typed went into the search.
  (Each round read back only to the answer before, so a search ran through
  every answer of the log, one round each.) Now typing, `Backspace` and
  older messages' coming look in the chat only; past its top a miss says
  `not in the chat (C-r reads 50 older answers of the log)`, and each `C-r`
  reads that one batch, 4000 messages at most (Screen.bend `sc.fd.look`,
  its `fetch`; Ev.bend `Older` takes how many answers back).
- A width change (a phone's tmux client and a desktop's taking turns) lays
  every block out again at once, split over all the cores (a parallel call,
  32 tasks), where `M-p`/`M-n`, the search, the held view and a click on the
  pinned prompt each laid out again every block they passed and kept none:
  `M-p` after a resize, with 300 large tool outputs, 5.4 s of the loop a
  press, now 11 ms (Screen.bend `sc.size`, `sc.fresh.par`).

## 0.31.0 (2026-12-01)

- `/model` alone prompts from a list of Claude and Gemini models (`↑`/`↓`,
  `1`–`9`, `Enter` or a click on the full screen; `1`–`9` in plain mode and
  mugen-web; `C-c C-m` or `C-c /` `/model` in Emacs; `/model 1`–`9` works
  directly too), including `gemini-3.8-flash` and `gemini-3.1-pro` beside the
  four `gemini-4-*` models (the user, 12-01: "When I type `/model` I should be
  prompted by mugen to choose from a list").
- Summaries follow the chat's vendor onto Gemini (`gemini-4-hydrogen:low` on
  the Gemini API key, unless `MUGEN_COMPACTOR` is set), each compaction runs
  in a workspace of its own (`run/compact.L.I.once.agy`), switching vendors
  stops in-flight compactions on the old vendor so they restart on the new
  one, and Claude Code's `limits.json` no longer blocks or mislabels Gemini
  turns, summaries, `/now` or `/status` (the user, 12-01: "mugen gets
  confused. It thinks it has a usage limit when it should be using gemini
  models. Maybe summaries stayed in haiku, they should have been made with
  something google provides").
- Switching to a Gemini model fits the effort to one the model actually has
  (`xhigh` on `gemini-4-carbon` becomes `high`), `/effort` cycles and checks
  that model's efforts, Gemini's status line and `/status` omit Claude's
  `slow`/`fast` speed (`Shift-Tab` and `/speed` say Gemini has no fast mode),
  and `run/state.json` carries `what` and `compactor` with the active
  account's limits.

## 0.30.0 (2026-11-30)

- Gemini on a Gemini API key only, by `/model` (the user, 11-30: "Google
  has strict ToS and it only allows custom ai harness to use gemini over an
  api key ... remove being able to login with my subscription and just keep
  the api key access", "With `/model` I should be able to select google
  models which should ONLY connect with the api key"). `/model
  gemini-4-carbon` (`gemini-4-neon`, `gemini-4-hydrogen`, `gemini-4-argon`,
  any `gemini-` id; Tab completes the four) runs the chat's calls on agy,
  whichever wire mugen started on; a Claude model's go on as before. The
  key is read from `~/.config/mugen/gemini-api-key` (`MUGEN_GEMINI_KEY`
  another file) by the shell that starts agy, into its environment, never
  its argv; agy runs in a home of its own (`run/agy`: no Google sign-in in
  it; no `GEMINI_API_KEY`, `GOOGLE_*` credentials or D-Bus of the user's),
  its provider the Gemini API; no key there, the call fails, saying where it
  goes, and `/model` says so too. An effort a model lacks runs as the
  highest it has under it (`xhigh` on carbon: `high`). `--agy` (the Google
  sign-in) and `--agy-key` are gone, with `MUGEN_WIRE=agy`, `agy-key`;
  `/login` is Claude Code's only. A pick kept is taken whatever wire kept
  it. The status says the chat's Gemini calls are billed to the key.

## 0.29.0 (2026-11-29)

- Gemini, on Google's Antigravity CLI (the user, 11-29: "add antigravity
  compatibility ('agy -p' or whatever fits best) i want to be able to use
  gemini 4 with mugen", and of the sign-in, "both modes"): `mugen --agy`
  runs the chat on `agy` signed in with your Google account (run `agy` once
  to sign in), `mugen --agy-key` on `agy` with `GEMINI_API_KEY`
  (`MUGEN_WIRE=agy`, `agy-key`; `MUGEN_AGY` the agy to run). agy runs as
  Claude Code does: stream-json both ways, its tool loop its own, mugen's
  tools over the same MCP relay (every tool eager; agy's own commands,
  files and pages denied for the run; its web search kept when a call
  searches). A call runs in a workspace of its own (`run/NAME.agy`): the
  system prompt is the custom agent `mugen`'s, the MCP server is in
  `.agents/mcp_config.json`. agy's events are read as Claude Code's
  (Agy.bend `ay.feed`): a response's deltas joined into one reply, a user
  input taken as the oldest message sent, agy's own tools logged as calls
  and results, its result's error with its HTTP status (429 and 5xx wait,
  as busy). The models default to `gemini-4-carbon:high` and, for the
  summaries, `gemini-4-hydrogen:high`; a pick kept by `/model` names its
  vendor, and one wire doesn't take the other's. agy takes text only: an
  image is named by its line, not sent. `/login` on agy says to sign in with
  `agy`; the status says what pays (the Google account's plan, or the key).

## 0.28.0 (2026-11-28)

- Times on the chat (the user, 11-28: "timestamps on answers (mugen's
  bullet points) and my inputs (make it pretty and not bulky)"): your
  messages and mugen's answers show the local time they were logged, dim,
  at the right end of the blank row over them, so a time costs no row:
  `21:40`, and with the day where it is not the day of the one before (or
  on the first the chat shows): `Fri Nov 27 · 21:40`. The times are the
  log's own (every message's `date`): the chat's last messages as it opens,
  the older ones `M-↑` reads from the log, each new one as it is logged.
  An agent's tab, tools, thoughts and notes show none. Screen.bend: the
  blocks keep the time and whether the day shows (Times), `sc.PutAt` and
  `sc.OldM` bring them; Hub.bend `hb.put.now`, `hb.at.of`.
- Sending holds the view (the user: "send mugen ... while at not the end
  of the transcript and have mugen respect the position I'm at (so no
  moving me to the end when I write something)"): `Enter` no longer takes
  the chat to its end; scrolled up, what you read stays, the message and
  what answers it come below (the rule says how many rows), and `M->` or
  `End` goes there; at the end, the end is followed as before. mugen-web's
  typing and Emacs's sends are sends too.

## 0.27.1 (2026-11-28)

- No lag on a burst typed without the terminal's paste marks (the user,
  11-27: "Something in mugen seems to be lagging sometimes"): a read's keys
  go to the screen as one message, taken in order (each as before) and
  drawn once after them, where each was a message and a draw of the whole
  input; a key no longer spellchecks the whole input to keep a box Esc
  closed closed (only when one was), a character typed no longer builds
  and compares the whole input to see that it changed, nor an empty
  input's test the whole text. tmux send-keys -l into a fresh mugen, the
  loop's CPU until the screen shows the last character: 2000 characters
  180 -> 56 ms, 4000 701 -> 116 ms, 8000 3002 -> 326 ms (0.25.0 -> 0.27.1;
  through mugen-web, 4000 characters had cost 6.9 s, 11-27).
- The agents' shell commands run at nice 10 (and what they start: builds,
  tests), so mugen's one loop, at 0, is not starved by them (at a load of
  30 it waited for a CPU a quarter as long again as it ran).

## 0.27.0 (2026-11-22)

- Copy mode (the user: "move my point within mugen with a simple key
  binding and be able to select and copy just like if I was in emacs"):
  `C-x o`, or `C-SPC` on an empty input, makes the chat a buffer with a
  point (the terminal's cursor), the point on the last row shown. `C-n`
  `C-p` `C-f` `C-b` (the arrows), `M-f` `M-b`, `C-a` `C-e` (`Home` `End`),
  `C-v` `M-v` (`PgDn` `PgUp`), `M-<` `M->` move it, the chat following;
  `C-SPC` sets the mark; `M-w` (`C-w`, `Enter`, `y`) copies the region to
  the clipboard as a drag's copy does (the same text: a wrapped line whole)
  and leaves; `C-g` unsets the mark or leaves; `q`, `Esc` leave, the chat
  scrolled where the point was. The mouse in it: a press puts the point, a
  drag selects, its let go copies and leaves, the wheel scrolls. It holds
  the chat's rows as they were when it began (what comes meanwhile shows
  when it ends).
- A drag past the screen (the user: "selecting with the mouse large
  quantities of text (can't get to text that overflows the current
  terminal window view)"): held on the chat's top row or under its last,
  it goes on in copy mode and the chat scrolls three rows a tick that way,
  the selection growing; letting go copies it all.
- Check `copy` (CopyCheck.bend, 35); help `reading` and the keys' list.

## 0.26.0 (2026-11-22)

- Reminders (the user: "Add to mugen the ability to get reminders"):
  `/remind WHEN TEXT` sets one, and mugen sets its own with a new tool,
  `remind` (`{at, text}`; `{cancel: N}` drops one; `{}` lists them). At
  WHEN (`+90m`, `2h`, `1d`, `30s` from now; `HH:MM`, the next one;
  `YYYY-MM-DD HH:MM`, `MM-DD HH:MM`, local) TEXT comes back as mugen's own
  message, "(mugen, not the user) Reminder #N, for ..., set ... by ...:
  TEXT", which starts a turn, or reaches the running one between its tool
  calls. `/remind` alone lists them; `/remind cancel N`. They live in the
  data dir's `reminders.json`, so a restart keeps them; one whose time
  passed while mugen was down comes as soon as it starts. A wait looks at
  the wall clock every 10 minutes at most (a suspend can't make one late
  by more). Help topic `remind`; check `remind` (RemindCheck.bend, 38);
  scenarios `remind`, `remind-restart`.
- Emacs: `*mugen*` checks your spelling as you write (flyspell on mugen's
  own hunspell `en_US` and your words, `~/.hunspell_en_US`, the file
  `/words` keeps): `C-c C-w` fixes the word at point (hunspell's guesses;
  `i` adds it to your words), `C-c C-a` adds it to your words, `C-c C-t`
  turns it off and on. `mugen-spell`, `mugen-spell-program` (the flake's
  `emacs-mugen` names mugen's hunspell), `mugen-spell-dictionary`,
  `mugen-spell-words`. ERT 25.

## 0.25.0 (2026-11-22)

- `Shift-Tab` goes round the speed, not the effort (the user: "Shift-Tab
  to change speeds, not effort level"): at `xhigh`, `xhigh slow` →
  `xhigh fast` → `xhigh slow`; the line under the chat says what it means
  and what comes next. Emacs's `S-TAB`/`C-c C-v` the same (`C-u C-c C-v`
  picks the speed). The effort changes by `/effort` alone.
- `/speed slow|fast|next` sets the chat's speed and keeps it (as `/effort`
  and `/model`, in the memory's kept pick); `/speed` alone says which.
- On Claude Code the speed is no longer only said: each call is given
  `--fast-mode on` or `off` (Claude Code's hidden flag, as its `/fast`).
  fakeclaude.ts puts `speed: "fast"` in its body, as the API wire does.

## 0.24.0 (2026-11-22)

- Emacs: `emacs/mugen.el` (the flake's `packages.emacs-mugen`) gives
  `M-x mugen`, a buffer to write mugen's messages in beside its own input,
  both at once. It finds the running mugen by `$MUGEN_DIR/lock`; if none
  runs it says why (no lock, its pid gone, a mugen older than this) and
  what to do, and `s` there starts one in tmux. A message sent from there
  comes as one typed and sent (the history keeps it, a command shows as
  one), the input as it was. Keys: `C-c C-c` sends, `M-p`/`M-n`/`M-r`
  mugen's history, `C-c C-k` stop, `C-c C-s` now, `S-TAB`/`C-c C-v` the
  velocity, `C-c C-p` plan or auto, `C-c C-e` emacs mode, `C-c /` a
  command, `C-c C-l` the chat (read only), `C-c C-j` mugen's tmux window,
  `C-c ?` the keys; docs/emacs.md. It asks through files: a JSON object
  each in `run/emacs/in/` (renamed into place once whole), read five times
  a second, in their names' order, and deleted (bend/Emacs.bend);
  `run/state.json` says `"emacs": 1`.
- Emacs mode: `C-c C-e` in Emacs, or `M-e` here once an Emacs came, hands
  the input to Emacs: it shows what is written there as it is written,
  under a pencil (`✎ emacs` on the status line), the user's own text kept
  aside. `M-e` again, typing here (mugen-web's typing too, so none is
  lost), the Emacs's own off, its buffer closed or its process gone gives
  the input back as it was. `run/emacs/driven` names the Emacs meanwhile.
- `Shift-Tab` goes round the velocity, the chat's effort: `low` (the
  fastest answers) to `max` (the slowest, the most thought), then `low`;
  a line under the chat says what it means and what comes next. Plan and
  auto moved to `M-m` (Claude Code's Alt-M). `/effort next` is the one
  after.
- The chat's speed (`MUGEN_PICK`'s third part, `slow` or `fast`) shows
  after its effort: the status line `opus-5.5 · xhigh slow`, `/status`'s
  `effort xhigh · speed slow`, `run/state.json`'s `speed`, Emacs's header
  line. On Claude Code the speed is only said (it goes to the API alone).
- Flake checks `emacs` (bend/tests/EmacsCheck.bend) and `elisp` (the
  byte-compile, ERT); scenario `emacs` (an Emacs in batch writes to the
  real mugen).

## 0.23.0 (2026-11-19)

- Only the model picked answers, never an earlier one in its place. Claude
  Code switched a session to an earlier model when the model's safeguards
  refused (Opus 5.5 to Opus 5 on 10-31 and 11-16, Opus 5 to Opus 4.8 on
  10-31), and can on an overload or an outage; its calls now run with
  `CLAUDE_CODE_NO_MODEL_FALLBACK=1` and
  `CLAUDE_CODE_DISABLE_REFUSAL_FALLBACK=1`, so a refused turn ends ("No
  reply: stopped: refusal"; Claude Code's one retry on the same model
  still runs) and a busy model is waited, as before. The API wire sends
  no `fallbacks` field and no `server-side-fallback` beta. If a switch
  comes anyway (Claude Code's `model_refusal_fallback` notice, or an
  output of another model than the one asked; `<synthetic>`, Claude
  Code's own, isn't one), the call ends at once with no reply, "No reply:
  stopped: another model: M, not ID (mugen takes no other)": nothing
  after it is taken, no tool call of it run; a summary or a goal check
  fails the same way. Scenarios nofallback and switched (fakeclaude.ts
  plays Claude Code's switch, and its refusal when the switch is off).

## 0.22.0 (2026-11-16)

- A turn stopped at a usage limit goes on at once after a sign-in outside
  the chat too (`mugen login` or `claude auth login` in another window), as
  after `/login`: told "signed in outside the chat (mugen login): ACCOUNT".
  While the turn waits at the limit, on Claude Code, mugen watches Claude
  Code's credentials file (`$CLAUDE_CONFIG_DIR/.credentials.json`, else
  `~/.claude/.credentials.json`; every 2 s) and asks who is signed in when
  it changes, and every 5 minutes besides (credentials kept elsewhere, as
  in macOS's keychain); another account than the one at the limit goes on.
  The watch ends at the limit's wake, when the chat moves on, or when
  mugen ends; a `/login` of the chat's own is left to `/login`. Scenario
  login-outside; the scenarios give Claude Code a config dir of their own
  (`CLAUDE_CONFIG_DIR`), where the fake sign-in writes its credentials.

## 0.21.0 (2026-11-16)

- A turn stopped at a usage limit goes on at once when `/login` signs in
  to another account: mugen tells the model "(mugen, not the user) The
  user signed in to another account (ACCOUNT), whose usage limit isn't
  reached yet: go on with what you were doing.", if the chat has had
  nothing since the limit's note and nothing runs or waits (as when the
  limit resets). Whether that account's limit is reached is known only by
  a call: if it is, Claude Code answers with the limit before the model
  reads anything, and mugen waits again, now till that account's reset;
  the next `/login` goes on the same way. Before, a sign-in only said "the
  chat's next call goes with it", and the turn waited for the old
  account's reset or a message (the user, 11-16, at the weekly limit: "when
  a login happens, it should be relayed to claude that it should continue
  if the limit isn't reached for that account yet").
- A sign-in drops `run/limits.json`, the old account's limits: `/status`
  says "shown after the first reply" until the new account's first call,
  and a later failure is no longer taken for the old account's limit.
- A new scenario, `login-limit`: a turn at a limit, a sign-in to an
  account at its limit too (stops again), another sign-in (goes on).

## 0.20.2 (2026-11-16)

- `C-s` (`/now`) with the messages waiting on the summaries before them
  (no turn yet, nothing to stop) says what holds them: a usage limit
  (`run/limits.json` rejected), which one, when it resets, and that
  `/login` to another account goes on now; else, as before, that they go
  once the summaries are built. It says it once per wait and blocker, not
  on every press. Before, on 11-16 the 5-hour limit held the summaries
  from 08:38 and each press printed "they go as soon as the summaries
  before them are built" (8 times), never naming the limit. A new
  scenario, `now-limit`, presses `/now` three times while a limit holds
  the summaries (the fake Claude Code's `MUGEN_FAKE_COMPACT_LIMIT`).

## 0.20.1 (2026-11-16)

- `/goal clear` and `/goal off` drop the goal, as `/halt` does. Before,
  they set a goal named "clear" or "off" and sent that word to the model
  as your message, and a check soon found that "goal" met (the user, 11-16,
  sent `/goal clear` to clear a goal; it became the goal "clear"). A new
  scenario, `goal-clear`, sends both, during a turn and with no goal.
- No change in behavior: the goal check's prompt with "wait" and the
  waiting goal's note (0.20.0) moved out of `Prompts.bend`, which is
  then generated from another program's prompts, into `Hub.bend`. 0.20.0 had edited
  `Prompts.bend`, so the flake's `prompts` check failed.

## 0.20.0 (2026-11-16)

- A goal check can answer "wait": the goal isn't met, but its next step
  needs your answer or approval (a decision, a push, a deploy, a payment, a
  rent, a password), mugen has asked, and nothing else toward the goal is
  left meanwhile. Then a note says the goal waits for you, and no "keep
  working" is sent; the goal stays and is checked again after your next
  message. Before, the check could only say yes or no, so a goal blocked on
  you got "keep working" after every turn: on 11-16 that was 29 turns in 99
  minutes, each re-asking the same few questions (57 questions for 6
  decisions), which spent the 5-hour limit early.

## 0.19.1 (2026-11-16)

- A copy (a drag over the chat, `M-w`, `C-w`, the login's link) goes to
  the clipboard of the terminal you're at. Under tmux, mugen now takes the X
  display from tmux's client (its `DISPLAY` and `XAUTHORITY`), not from its
  own environment. If mugen was started over mosh it had no display, so
  xclip was skipped. Then GNOME Terminal (VTE), which drops OSC 52, got
  nothing, while the line still said "copied" (the user, 11-15: "I select,
  it says copied, can't paste").
- The line says where the text really went. Under a VTE terminal with no X
  display, it says "in tmux's buffer only (C-b ] pastes it), not the
  clipboard" and gives the reason. The login's "(it is copied too)" shows only
  when a clipboard took the link. ClipCheck is a new flake check (`clip`).

## 0.19.0 (2026-11-15)

- A message that starts with `/` reaches the model as your words, never as
  a command of Claude Code's own. Claude Code (2.1.319) ran one whose last
  text starts with `/` and the name of one of its commands (`/goal`,
  `/model`, `/status`, ...) as that command, `--disable-slash-commands` or
  not: a `/goal TEXT` sent while mugen worked (on the terminal or from
  mugen-web) set mugen's goal, then Claude Code answered `/goal isn't
  available in this environment` itself, which mugen logged as its reply,
  and the turn waited on it forever. On Claude Code's wire such a text is
  now sent with a space before its `/`.
- A turn no longer hangs on a message Claude Code didn't take, and the
  messages waiting when a turn ends start the next one on their own (they
  sat until `C-s`). A result that used a message it never said back (a
  command of its own) ends the call at once; after a turn's end with a
  message still untaken, mugen waits at most `MUGEN_UNTAKEN` seconds (10)
  for Claude Code's next turn, then closes its input (what it has queued it
  still runs). Either way the messages it never took go again as the next
  turn, with yours waiting. Claude Code's own answer to a command is shown,
  not logged as mugen's reply.
- `→ handed to mugen` under the chat lists only what the running call has
  not read yet: a message leaves it once the call takes it (said back, or
  in the next turn's prompt), not when the call ends, which could be hours
  and several turns later.

## 0.18.0 (2026-11-12)

- The input is more of an emacs buffer. `C-SPC` sets the mark and the region,
  from it to the cursor, shows reversed; `C-w` cuts the region and `M-w`
  copies it, to the clipboard too, as a drag's copy; `C-x C-x` swaps the
  mark and the cursor, `C-x h` marks the whole text, and `C-g` sets the mark
  off (with no mark it still stops mugen). Kills one right after another add
  to one kill, and `M-y` after `C-y` walks back through the last sixty.
  `C-/` (or `C-_`, `C-x u`) undoes a change, a word typed being one, and
  `C-?` (or `C-M-_`) redoes it. `C-t` swaps the characters at the cursor;
  `M-u`, `M-l`, `M-c` change the next word's case; `M-<` and `M->` go to the
  text's start and end, and to the chat's top and end on an empty input
  (they did that anywhere).
- A copy of the chat (a drag) is the text as it is, not as the screen
  wraps it: a line wrapped onto several rows comes as the one line, its
  spaces where they were and the wrapped rows' indent left out. It had a
  newline at every row's end.

## 0.17.1 (2026-11-10)

- A shell command cut for your messages says in its result who cut it and
  why, so mugen knows a message is coming and doesn't guess: `(cut in 636.0 s
  by the user, with C-s or /now, to send you the 1 message waiting; it comes
  next. Anything the command started on another machine over ssh, or detached
  with setsid, may still be running)`. A cut after your messages waited too
  long says `by mugen, because the user's 1 message had waited 5 minutes`.
  It was a bare `cut by the user`, or `cut by mugen for the user's waiting
  messages`.

## 0.17.0 (2026-11-09)

- A `!` command that asks for a password (`!ns`), the one kind mugen asks you
  to run because it can't, starts a turn when it ends, or reaches the running
  turn at its next tool call, as a message of yours does. So mugen reads what
  it printed and its exit (`exit 1, in a terminal of its own`, or `its window
  was closed`) and says whether it worked, without your telling it. Any other
  `!` command still starts no turn.

## 0.16.0 (2026-11-05)

- `/version` says which mugen this is, as `mugen --version` does.
- `/help` and `M-?` show the whole help, every topic in full, not an index of
  topics to ask for one by one. A page longer than the screen opens at its
  head. `/help TOPIC` still shows one alone; `/help all` still works and is
  now the same as `/help`, so `Tab` no longer offers it.

## 0.15.0 (2026-11-04)

- A shell command can no longer hold your messages forever: once one has
  waited 5 minutes with no tool returned since, the command mugen runs is cut,
  as `C-s` cuts it, and you're told. Its result says `cut by mugen for the
  user's waiting messages`. `MUGEN_LATE` sets the seconds. A command that
  starts after mugen read your messages can run as long as it likes, and a
  turn that's only thinking is never stopped.

## 0.14.0 (2026-11-03)

- Search the chat, as Emacs's isearch: `C-r` back, `C-s` forward. Type and it
  goes to the match, the others lit; `C-r` and `C-s` go to the match before
  and after, and round past the last; `Enter` stays there, `C-g` or `Esc` goes
  back. It goes past the chat's top into the log's older messages, as `M-p`
  does. With messages waiting `C-s` still sends them.
- `C-r` was the search of what you've sent: that is `M-r` now.

## 0.13.0 (2026-11-03)

- `/ana TASK`: ana, the model you train, works on the task in this directory.
  `ana-mugen` (ana's flake) must be on your PATH; it runs as a `!` command
  does, her session comes back as its output and into the chat, and `/stop !`
  cuts it.

## 0.12.1 (2026-11-02)

- A `!` command waiting for a password in its tmux window is hard to miss:
  mugen says which window ("window 0:2"; from another terminal, `tmux
  attach -t 0:2`) and that sudo gives up after 5 minutes, the window rings
  the bell as it opens, and until the command ends the status line starts
  with "!ns waits for your password in tmux window 0:2". mugen-web shows a
  bar above the box (and "password for !ns" in the top bar) and says, in
  its panel, where to type it.

## 0.12.0 (2026-11-02)

- A turn that stops at a usage limit ("You've hit your session limit ·
  resets 3am") goes on by itself: mugen notes when ("Usage limit: mugen
  goes on by itself at 08:01, a minute after it resets"; the time from the
  limits Claude Code reports, else every 30 minutes) and then tells itself
  to go on with what it was doing, if nothing came into the chat since and
  nothing runs. A message of yours before then goes on at once.

## 0.11.0 (2026-11-02)

- `/restart`: mugen leaves as `/quit` does and starts again at once, in
  the same terminal with the same chat: after a rebuild, the new mugen.
- A `!` command that asks for a password (`sudo` in it, or in the alias
  its first word names, as `!ns`) runs in a tmux window of its own beside
  mugen's: the password goes from your keys to sudo there, never through
  mugen, which reads only what the command prints (`run/term/ID.out`).
  Enter in that window, once it ends, comes back; its output goes into the
  chat as any `!` command's. Outside tmux mugen won't run such a command.
- For mugen-web, new files in `~/.mugen/run/`: `state.json` (the mode,
  model, effort, room left, goal, agents at work, messages waiting,
  account, limits; rewritten when it changes), `said.jsonl` (what mugen
  shows only on its screen: commands' replies, `/status`, `/help`),
  `thoughts.jsonl` (its thoughts, by their place in the log) and
  `term.json` (the `!` command in a window of its own).

## 0.10.1 (2026-10-30)

- `M-p` (`M-↑`, `M-{`) goes on back through every answer of the chat: it
  stopped at the oldest answer the screen still had, the newest 400
  blocks (60 messages when mugen opens), so a turn of many tool calls hid
  the answers before it. The chat now keeps its messages and answers past
  those 400 blocks (tool calls still go), and past the oldest it has,
  `M-p` reads the answer before it, and the message it answers, from the
  chat's log.

## 0.10.0 (2026-10-30)

- `M-p` and `M-n` (as in Emacs; or `M-↑` and `M-↓`, or `M-{` and `M-}`)
  go to mugen's answer before and after the one you read, past its
  thoughts, its tool calls and what they said: the answer comes to the
  chat's top, under the pinned message it answers. Past the last one,
  `M-n` goes to the end; on an agent's tab they go through that agent's
  answers. The pinned message is now the newest at or above the chat's top
  row (it was the newest above it), so an answer's own message is the one
  pinned over it.
- `/login` signs Claude Code in again from inside the chat, to switch
  accounts: it runs `claude auth login` in the background and shows its
  link (copied too, on the full screen); sign in there with the account you
  want, and if the page shows a code, paste it as `/login CODE`. mugen says
  who is signed in once it ends (and `/status` names that account); the
  chat's next call goes with it. A wrong code fails and changes nothing; a
  sign-in waits half an hour at most, and a new `/login` ends the one
  before it.

## 0.9.0 (2026-10-25)

- `mugen logout` signs Claude Code out (`claude auth logout`). `mugen
  login` first says who is signed in now, if anyone (the email, the plan),
  and that signing in again switches to the account you sign in with
  (issue #2).
- Copying a selection outside tmux also sends it to the terminal's own
  clipboard, as an OSC 52, so copying works where there is no xclip or no
  X: Windows Terminal (WSL; issue #2), kitty, WezTerm, foot, iTerm2, and
  over ssh. The line under the chat says `✓ sent 3 lines to the
  terminal's clipboard` when that is the only place it went (a terminal
  that refuses OSC 52 gives no sign). In tmux, tmux's buffer carries it to
  the terminal as before.

## 0.8.2 (2026-10-25)

- mugen no longer quits at a key or a click while a shell tool runs where
  `sh` is dash (Ubuntu, Debian; issue #1). Under dash, `set -m` in the
  shell tool's wrapper took mugen's terminal, mugen's next read of it
  failed, and that was taken for the end of input. The shell tool now runs
  without job control under `setsid`: a session of its own, so stopping
  it still kills all of it, and no terminal, so nothing it runs can take
  mugen's, read its keys or draw over the screen (a prompt for a password
  fails at once instead of waiting). Claude Code's launch and the watchdog
  keep `set -m`, run by bash. And a failed read of the terminal ends
  mugen only when the terminal is gone: while another process group holds
  it, mugen waits for it back (the keys typed meanwhile come then), and
  takes it back if that group died holding it. The Nix package puts bash
  and util-linux (`setsid`) after the PATH it is given, for systems
  without them.

## 0.8.1 (2026-10-24)

- A markdown table in a reply is drawn as a table: box lines, each column
  as wide as its widest cell, the header bold, the colons of its row of
  dashes aligning a column (`--:` right, `:-:` centered). Too wide for
  the screen, its widest columns are narrowed and their cells wrap, a
  line between rows; on a screen too narrow even for that, its lines show
  as they came, as before.

## 0.8.0 (2026-10-23)

- Your words for the spellcheck: `M-a` on a red word adds it to them (its
  underline goes at once), `M-a` on a word of yours takes it out again,
  and the suggestions' box has a `+ add` row that does the same. They are
  hunspell's own list, `~/.hunspell_en_US`, so every mugen chat (and
  anything else running hunspell) shares them; a word is kept in
  lowercase unless it has a capital after its first letter. `/words`
  lists them, `/words add WORD…` and `/words rm WORD…` change them (`Tab`
  completes the words of `/words rm`). mugen never writes a `*word` line
  (one marking a dictionary word wrong), nor takes one out.
- `/help` is remade: alone, the keys used most and nine topics (`writing`,
  `working`, `reading`, `spell`, `modes`, `agents`, `shell`, `commands`,
  `setup`); `/help TOPIC` one (`Tab` completes it), `/help all` every one.
  It shows as markdown wrapped to the screen (it was cut at the screen's
  width), in a block a click or `M-o` folds; `M-?` opens it. A test
  (`help`) fails when a command or a key has no word in it.

## 0.7.0 (2026-10-23)

- The input is spellchecked as you write: a word hunspell (en_US) doesn't
  know is underlined in red (curly where the terminal draws it). Not
  checked: the word being written, code in backticks, `!` commands, paths,
  URLs, addresses, words with digits, `_` or camelCase. The mouse on a red
  word (or the cursor in it) shows up to five suggestions in a box over it:
  `M-s` takes the first, `M-1`..`M-5` or a click the one numbered, `Esc`
  closes the box; `M-S` replaces every red word with its first suggestion.
  `/spell on|off`. The package brings hunspell and its dictionary; without
  them the spellcheck turns itself off and says so once. mugen now asks the
  terminal for the mouse's moves (mode 1003) too.
- `Shift-Tab` switches plan and auto mode (`/plan`, `/auto`), as in Claude
  Code.
- `Home` on an empty input goes to the chat's top (as `M-<`), the mirror of
  `End`; in a text it is still its line's start. `M-<` reached the top no
  more (the rows scrolled up wrapped a U32); it does again. An agent's tab
  shows the agent's whole log, read as the tab opens, so `Home` there
  reaches its first message however long it ran.
- Alt-Shift and a letter in kitty's keys (CSI u) is `M-` and the upper
  letter, as `ESC S` says it plain.

- Bend is upstream's (bendlang/bend 2.0.38) instead of the ft-kernels fork,
  behind a wrapper that turns telemetry off. The app is unchanged, so the
  version is too. (A move to ekapkgs, 93835a8, was reverted: too green yet.)

## 0.6.0 (2026-10-22)

(0.5.0 is the frozen `openai` branch's, never on master.)

- Scrolled up, the view holds: the chat's top row stays put while output
  comes below it (a result filling in under its call moved it before; a
  new block did not). At the end, the chat follows as before.
- A copy by dragging says where it went, in green under the chat (`✓
  copied 3 lines to the clipboard`, or to tmux's buffer only), or in red
  that it went nowhere (no X display for xclip, no tmux).
- Conduit noticed: when mugen starts, or a client of another width takes
  over, it asks tmux for the client's terminal type; Conduit has none, and
  mugen says `Conduit noticed: swipe to scroll` (or to turn `/mouse` on
  first) under the chat.

## 0.4.0 (2026-10-21)

- `!COMMAND` runs a shell command of the user's, at once, in the directory
  mugen started in. Its output shows as a block of the user's (`[you]
  shell`), and the chat logs it as the user's message (the command, then
  its output, clipped as the shell tool's), for mugen to read at its next
  turn; it starts none. One at a time; `/stop !` (or `/stop`) kills it.
- A swipe scrolls on phones whose terminal reports the wheel with modifier
  bits set (Conduit and other xterm.dart apps send 68/69, a Shift-wheel):
  the mouse's Shift, Meta and Ctrl bits are dropped.

## 0.3.0 (2026-10-21)

- A message sent while mugen works is held, not logged, until mugen reads
  it (at its next tool call, its turn's end, or `/now`); `↑` on an empty
  input takes the newest back to edit (`/back`), so only the version sent
  at last is logged and shown (the history file keeps both). A message shows
  in the chat once it is logged.
- Diffs: each line taken out is on red, each one added on green (tool
  diffs and ```diff code in replies).
- Agent tabs: while subagents work, `all · mugen · each agent` follow the
  status line; a click on one, or `M-←` / `M-→`, shows only its blocks.
- Docs: `Alt-Enter` is the new line that works everywhere (`Shift-Enter`
  and `C-j` only where the terminal sends them apart from `Enter`). The
  guide is served by GitHub Pages: https://mugen.hhefesto.dev/guide.html.

## 0.2.1 (2026-10-21)

- `M-o` folds or opens all blocks (`C-o` still does, unless tmux takes it as
  its prefix, as with `set -g prefix C-o`).

## 0.2.0 (2026-10-21)

- Images: `/image PATH` (or `/image` alone, the clipboard's) attaches one to
  the message being written; the turn's call sends the images its new
  messages name, `zoom(id, 1)` gives a message's images, and `read` gives an
  image file whole (png, jpeg, gif, webp, 5 MB at most).
- Blocks on the full screen come open (unfolded); a click or `C-o` folds.

## 0.1.0 (2026-10-21)

The first numbered version: everything up to it, plus:

- `mugen --version` (or `-V`) says the version.
- The status line above the prompt no longer shows the work dir (always
  `~/.mugen/work/main`); `/status` still does.
