
import Base

# Help: /help's pages, as markdown (the screen wraps them to its width, a
# block a click or M-o folds; off the full screen they print as they are).
# /help alone is the whole help, nothing behind another command: the keys
# used most, the topics' names, then every topic in full (/help all is the
# same); /help TOPIC one topic alone (Tab completes it). M-? opens it.
# bend/tests/HelpCheck.bend fails when a command (Edit.bend
# ed.words) or a key the screen takes (Screen.bend sc.key.k) is named
# nowhere here.
#
# Every def is prefixed `hl.`.

# a topic: its name (/help NAME), what it covers in a few words, its text
type hl.Topic is Data:
  hl.Topic{name: String, about: String, text: String}

def hl.topic.name(t: hl.Topic) -> String:
  match t:
    case hl.Topic{n, a, x}:
      n

def hl.topic.about(t: hl.Topic) -> String:
  match t:
    case hl.Topic{n, a, x}:
      a

def hl.topic.text(t: hl.Topic) -> String:
  match t:
    case hl.Topic{n, a, x}:
      x

def hl.lines(+ls: List<&2, String>) -> String:
  String.join(ls, "\n")

# The topics ---------------------------------------------------------------------

def hl.writing() -> String:
  hl.lines([
    "## Writing",
    "- `Enter` sends. `Alt-Enter` makes a new line: that one works in every terminal. `Shift-Enter` and `C-j` do too where the terminal sends them apart from `Enter` (many don't), and so does a `\\` at the end of the text before `Enter`.",
    "- A paste comes whole, as one message, newlines and all.",
    "- Emacs keys: `C-a`, `C-e`, `C-f`, `C-b`, `C-k`, `C-u`, `C-w`, `C-y`, `M-b`, `M-f`, `M-d`; `M-<` and `M->` go to the text's start and end (on an empty input, the chat's top and end); `Home` and `End` in a text go to its line's start and end.",
    "- The region: `C-SPC` sets the mark, and the cursor's moves then make the region, shown reversed. `C-w` cuts it and `M-w` copies it, to the clipboard too (as a drag's copy does); `C-x C-x` swaps the mark and the cursor, `C-x h` makes all of the text the region, `C-g` sets the mark off (with no mark set, `C-g` stops mugen).",
    "- Kills: `C-k`, `C-u`, `C-w`, `M-d` and `M-Backspace` cut, and one right after another adds to the same kill. `C-y` yanks the last; `M-y` right after it puts the kill before in its place, and so back through the last sixty.",
    "- `C-/` (or `C-_`, or `C-x u`) undoes a change (a word typed is one), `C-?` (or `C-M-_`) redoes it; `C-t` swaps the characters at the cursor; `M-u`, `M-l` and `M-c` make the next word upper case, lower case or capitalized.",
    "- History: `↑`, `↓`, `C-p`, `C-n`; `M-r` searches it (`M-r` again finds an older match, `C-g` or `Esc` gives up, any other key keeps what it found). It is kept in `$MUGEN_DIR/history`.",
    "- `Tab` completes a command (`/he` → `/help`), and a topic of `/help` or a word of yours for `/words rm`.",
    "- `C-c` clears the text (`C-y` brings it back); on an empty input it leaves.",
    "- `/image PATH` (or `/image` alone, for the clipboard's image) puts an image in the message being written, as a line `[image docs/images/NAME]`.",
    "- The input is spellchecked as you write: `/help spell`."])

def hl.working() -> String:
  hl.lines([
    "## While mugen works",
    "- A message you send while mugen works waits, and the line `⧗ 1 waiting` under the chat says so. mugen reads it at its next tool call or when its turn ends.",
    "- `↑` on an empty input takes a waiting message back to edit, until mugen reads it. Only the version you send at last is logged.",
    "- `C-s` (`/now`) sends the waiting messages now: a shell command mugen runs is cut, and mugen gets its output with your messages; else its turn stops and a new one starts with them. With no turn yet (they wait for the summaries before them), it says once what holds them: a usage limit, when it resets, and that `/login` to another account goes on now.",
    "- A message that has waited 5 minutes with no tool returned cuts the shell command holding it by itself (`MUGEN_LATE`, in seconds), and mugen tells you. A command that starts after mugen read your messages can run as long as it likes.",
    "- `\u{2192} handed to mugen` under the chat is a message mugen's running call has, to read after its running tool; it goes from there once the call reads it. One the call never reads (Claude Code took it for a command of its own, or left it) goes again as the next turn, 10 seconds at most after the turn's end (`MUGEN_UNTAKEN`), with the messages waiting: they never need `C-s`.",
    "- `C-g` (`/stop`) stops mugen's turn and its agents; `/stop NAME` one agent, `/stop !` your own `!` command.",
    "- `/goal TEXT`: mugen works toward it, turn after turn, until a check finds it met. Each nudge names the next step mugen can take without your OK. When its next step needs your answer or approval, or mugen ended its turn saying it is blocked and asking its questions, the check says so in a note and mugen waits for your next message, without being told to keep working. Two nudged turns without progress (no file written or edited, no commit, no new test result, at most 2 tool calls) stall the goal the same way, till your next message. `/halt` (or `/goal clear`, `/goal off`) drops it.",
    "- Under the chat: what runs and for how long, the messages waiting, the status line (the model, its effort and speed, the model that writes the memory's summaries, the context left, the mode), then the input.",
    "- Whatever is running when you leave goes on at the next start."])

def hl.reading() -> String:
  hl.lines([
    "## Reading the chat",
    "- `PgUp`, `PgDn` and the wheel scroll. On an empty input `Home` (or `M-<`) goes to the top, `End` (or `M->`) back to the end.",
    "- While you are scrolled up, nothing new moves what you read, not even a message you send; `M->` follows the end again.",
    "- Your messages and mugen's answers show the time they were logged, dim, at the right of the blank row over them (`21:40`), and the day where it changes (`Fri Nov 27 \u{b7} 21:40`).",
    "- `M-↑` and `M-↓` (or Emacs's `M-p` and `M-n`, or `M-{` and `M-}`) go to mugen's answer before and after the one you read, past its thoughts, its tools and what they said: the answer comes to the top, under the message it answers. They go on past the chat's oldest answer, through every answer of the chat (older ones read from its log). Past the last one, `M-↓` goes to the end. On an agent's tab they go through the agent's answers.",
    "- `C-r` searches the chat back, `C-s` forward, as Emacs's isearch: type and it goes to the match, the others lit. `C-r` and `C-s` go to the match before and after, and past the last one they go round. `Enter` stays there, `C-g` or `Esc` goes back to where you were, any other key stays there and is then a key of its own. `C-r` or `C-s` on no text takes the last search's. All lowercase finds any case; a capital makes it exact.",
    "- The search looks at what is drawn, so not inside a folded block, and past the chat's top it goes into its log's older messages, 4000 a time, 50 answers back a press of `C-r` (a miss says so): typing never reads the log. With messages waiting `C-s` sends them (`/now`) instead: begin with `C-r`, then `C-s` goes forward.",
    "- A click on a block folds or opens it; `M-o` (or `C-o`, unless tmux takes it as its prefix) folds or opens all of them.",
    "- Drag over the chat to select text: letting go copies it to the clipboard (by xclip, on the X display of the terminal you are at: in tmux, its client's, so a mugen started over mosh copies to the desktop's clipboard when you drag there) and to tmux's buffer, or outside tmux to the terminal's clipboard (by OSC 52: Windows Terminal, kitty, WezTerm and others take it; VTE's terminals, as GNOME Terminal, drop it), and a line says how much and where; when only tmux's buffer has it, it says so, and `C-b ]` pastes it. `Shift`-drag is the terminal's own selection.",
    "- **Copy mode**, to move a point through the whole chat and select as in Emacs: `C-x o` (or `C-SPC`, that is `C-@`, on an empty input) goes into it, the point on the last row shown. `C-n` `C-p` `C-f` `C-b` (or the arrows), `M-f` `M-b`, `C-a` `C-e` (`Home` `End`), `C-v` `M-v` (`PgDn` `PgUp`), `M-<` `M->` move the point, the chat following it; `C-SPC` sets the mark (again where it is, unsets it); `M-w` (or `C-w`, `Enter`, `y`) copies the region, as a drag's copy does, and leaves; `C-g` unsets the mark, or leaves; `q` or `Esc` leaves, the chat scrolled where the point was. The mouse there: a press puts the point, a drag selects (its let go copies it and leaves), the wheel scrolls. The chat holds still in copy mode: what comes meanwhile shows when it ends.",
    "- **Answering a question** of mugen's (a paragraph of its answer ending in `?`), as mugen-app does: a click on it puts its quote in the input (`> ` and the question), the cursor on the line under it, where your answer goes; a click on an answer it offers (an item of the list under it) puts the quote and that answer, and the same click again takes them back out. With the keyboard, `M-q` goes into copy mode on the nearest question above; there `M-p` and `M-n` (or `M-↑` and `M-↓`) go to the question before and after, and `Enter` (with no region) or `>` quotes the one the point is on (or puts the answer it is on), `1` to `9` put the answer of that number (`Yes` and `No` for a question that asks leave), `0` the quote alone, and copy mode ends for you to write. Quote several and answer each under its own; `Enter` sends them all.",
    "- A drag held on the chat's top row, or under its last, goes on in copy mode: the chat scrolls three rows a tick that way, the selection growing with it, so it can be longer than the screen (the wheel scrolls it too, the button held).",
    "- `/mouse` hands the mouse to the terminal, and back.",
    "- `C-l` draws the screen anew.",
    "- `/tree` writes the memory tree as a page (`$MUGEN_DIR/tree.html`); `/export` the memory as `./mugen-memory.json`."])

def hl.spell() -> String:
  hl.lines([
    "## Spellcheck",
    "- As you write, a word hunspell (en_US) doesn't know is underlined in red. Not checked: the word being written, code in backticks, a `!` command, paths, URLs, addresses, and words with a digit, a `_` or camelCase.",
    "- Point at a red word with the mouse, or put the cursor in it, and a box over it shows up to five suggestions, the first lit. `M-s` takes that one, `M-1` to `M-5` (or a click) the one numbered, `Esc` closes the box. `M-S` fixes every red word with its first suggestion.",
    "- **Your words.** `M-a` on a red word adds it to your words, and its red underline goes away; `M-a` on a word of yours takes it out again. The box's `+ add` row does what `M-a` does. A word in the dictionary already stays as it is.",
    "- Your words are hunspell's own list, `~/.hunspell_en_US` (one word a line), so they count in every mugen chat. A word is kept in lowercase, which lets it come capitalized too, as `Telomare` at a sentence's start; one with a capital after its first letter, as `GitHub` or `OAuth`, is kept as written.",
    "- `/words` lists your words; `/words add WORD…` and `/words rm WORD…` add and take out words you can't put the cursor on; `Tab` completes the words of `/words rm`.",
    "- `/spell off` and `/spell on` turn the spellcheck off and on; `/spell` alone switches it. It needs `hunspell` and its `en_US` dictionary (mugen's package brings both), and says once if it can't run them.",
    "- In tmux the underline is curly where tmux knows the terminal draws it (`/help setup`), else straight."])

def hl.modes() -> String:
  hl.lines([
    "## Modes and models",
    "- `/plan`: plan mode, mugen reads and proposes, changing nothing. `/auto`: auto mode, it runs its tools as it needs them. `M-m` switches between them; the status line shows which.",
    "- `/model [LABEL]`: alone, opens a list of Claude, Gemini and OpenAI models to choose from (`↑`/`↓` or `1`–`9`, `Enter` picks, `Esc` cancels); or pass `opus-5.5`, `sonnet-5.5`, `haiku-5.5`, `fable-5.2` (Claude Fable 5.2, on usage credits), `gemini-4-carbon`, `gemini-4-neon`, `gemini-4-hydrogen`, `gemini-4-argon`, `gemini-3.8-flash`, `gemini-3.1-pro` (or any model id, or its number in the list). A Gemini model runs on Google's Antigravity CLI (`agy`, or `MUGEN_AGY`) with agy's own sign-in (run `agy` in a terminal to sign in, `/logout` inside agy to switch accounts: no API key or ADC is passed to it), with mugen's tools over MCP and agy's own commands, files and pages denied, and auto summaries use Gemini 3.1 Flash-Lite with a dedicated paid key, else 3.8 Flash if agy lists it, else the Gemini chat model at low effort (shared quota). An OpenAI model (`gpt-6.3-astra`, `gpt-6.2-sol`, `gpt-6-luna`, or any `gpt-` id) runs on OpenAI's Codex CLI (`codex exec`, or `MUGEN_CODEX`) with codex's own sign-in only (`codex login`: no API key is passed to it), with mugen's tools over MCP and codex's own off, and summaries default to `gpt-6-luna`; its turns and summaries resume threads kept for them, so the view is read from OpenAI's prompt cache (`/cache`). On codex a message sent while mugen works is taken when its turn ends, and an image is named, not sent.",
    "- `/relay on` starts provider Relay: your OpenAI chat (otherwise Astra) + Luna, then Neon + Flash, then Opus + Haiku on explicit usage exhaustion. If no Flash is available, Neon at low effort shares the Gemini quota. Each provider receives chat context. Saved across restarts; /relay shows the current stage; /relay off keeps the current pair on auto. Changing chat model or pinning summaries exits Relay.",
    "- `/compactor [LABEL[:EFFORT] | auto]` (alias `/summaries`): sets the memory summary model live at any time, across vendors, persisted in `view.json`, and restarts in-flight summaries on it. Auto and named choices default to low effort unless you specify an effort. Alone, opens a picker (`auto`, `haiku-5.5`, `gpt-6-luna`, `gemini-2.5-flash-lite`, `gemini-3.1-flash-lite`, `gemini-3.5-flash-lite`, `gemini-4-hydrogen`, `sonnet-5.5`). Flash-Lite models (`gemini-*-flash-lite`, or explicit `gemini-api:ID`) call Google's Gemini Developer REST API directly via `curl` using `~/.config/mugen/gemini-paid-api-key` (`MUGEN_GEMINI_KEY`, Paid Tier required; billing status cannot be inferred from a key) — never touching `agy`'s OAuth sign-in. `/compactor auto` returns to per-vendor defaults.",
    "- `/effort low|medium|high|xhigh|max`: how hard it thinks; `/effort next` the one after.",
    "- `/speed slow|fast`: how fast its answer comes (`fast` is the API's fast mode, each token costing more); `/speed next` the other one, `/speed` alone says which.",
    "- `/thoughts on|off`: whether mugen asks the model for its thoughts summarized and shows them dim between its tool calls. Off at first: no call asks for them, so none comes, and they are kept nowhere either way (not in the chat, its memory or a file). It holds from the next call on, across restarts; `/thoughts` alone says which.",
    "- `Shift-Tab` goes round the speed, the effort staying: at `xhigh`, `xhigh slow`, `xhigh fast`, then `xhigh slow` again. A line under the chat says what it is now and what comes next. The effort changes by `/effort` (till 0.25.0 `Shift-Tab` went round the effort).",
    "- The status line says the model, then its effort and its speed (`opus-5.5 · xhigh slow`): the speed is `MUGEN_PICK`'s third part, `slow` or `fast` (the API's fast mode; on Claude Code its `--fast-mode`) at first, then what `Shift-Tab` or `/speed` made it. After them, `summaries on haiku-5.5`: the model that writes the memory's summaries (`/compactor`'s choice, else `MUGEN_COMPACTOR`'s, else Haiku for Claude, Luna for OpenAI and Flash for Gemini when available), as `/status` and `/model` say it.",
    "- `/goal TEXT` and `/halt`: `/help working`.",
    "- `/status`: the account, the plan's limits, the chat and its view, the model and the mode, the summaries and the agents.",
    "- `/cache`: the prompt cache, as each request found it (`/help cache`)."])

def hl.agents() -> String:
  hl.lines([
    "## Agents",
    "- mugen starts subagents for work it can split (when you ask it to). While they work, tabs follow the status line: `all`, `mugen`, and one for each agent (`●` while it works).",
    "- A click on a tab, or `M-←` and `M-→`, shows only that one's blocks; `all` shows the whole chat again.",
    "- An agent's tab shows its whole log: its end at once as the tab opens, the rest read in the background and put before it when it comes (the view stays where it is), so `Home` there reaches its first message however long it ran.",
    "- Each agent's report comes back to the chat as a block of its own.",
    "- `/fresh TASK` starts a fresh agent on TASK, at once (`/fresh MODEL TASK` on a model of `/model`'s list, as `/fresh fable-5.2 TASK`): a new mugen with no chat behind it, which sees nothing of this chat (no view, no memories, not your instructions in `MUGEN_RULES`), only TASK and the devices; put in TASK all it needs (the text, the files and paths to use). The chat notes that you started it, its whole chat stays in its tab and log, and its report comes back as any agent's does, a message that starts mugen's turn. mugen starts such agents too (its tool `spawn` with `fresh`, and `model` for another model than the chat's) when a task must not lean on the chat.",
    "- A fresh agent is blind to the chat, and shows so: its name on its blocks, its report and its tab are magenta, where a subagent's are cyan.",
    "- `/stop NAME` stops one agent; `C-g` stops them all with the turn."])

def hl.meta() -> String:
  hl.lines([
    "## Metamorphism Design",
    "- `/meta [MODEL] PATH [AIMS]` builds the code at PATH again from its laws, in two steps, each a fresh agent on MODEL: `opus`, `fable`, or any label of `/model`'s list (`fable-5.2`); without one, the chat's model. PATH is absolute, `~/...`, or from the directory you started mugen in.",
    "- Step 1, the catamorphism: a fresh agent reads PATH and distills what it defines into Bend laws, in a new directory beside it, `PATH-laws`: `Spec.bend` (the words the laws use), `LAWS.bend` (the laws, over the names an implementation must give), `README.md` (with what the implementer delivers, and their rules) and `flake.nix` (the Bend they are checked with). PATH stays as it is. `/meta` won't start when `PATH-laws` is there already: it never writes over one.",
    "- Step 2, the anamorphism: when step 1's report ends with `LAWS READY` and `PATH-laws` has `LAWS.bend` and `README.md`, mugen starts a blind agent on the same model, which reads only `PATH-laws` and builds the implementation there (`impl/`, and `PROOF.bend`, whose `bend PROOF.bend --verdict` is the gate). Step 1's report, at its end, says that step 2 started, or why not; each step's report comes back to the chat as any agent's does.",
    "- `/meta laws [MODEL] PATH [AIMS]` runs step 1 alone; `/meta build [MODEL] LAWSDIR [AIMS]` runs step 2 alone, on a laws' dir that has its `LAWS.bend` (one step 1 made, or one you wrote).",
    "- AIMS, any words after PATH, go to the agents as yours: what to keep, what to leave out, what must be fast.",
    "- Blind is an instruction, not a sandbox: the agent is told to read nothing outside its laws' dir but Bend's own guide and library, and it sees nothing of the chat, but its shell runs as yours, so only its task keeps it there.",
    "- A word after `/meta` (or after `laws`, `build`) that names a model is the model: a directory named like one is `./fable`. Each step's run is kept in `$MUGEN_DIR/run/meta/NAME`, NAME its agent's."])

def hl.shell() -> String:
  hl.lines([
    "## Your own shell commands",
    "- `!COMMAND` runs a shell command of yours at once, whether mugen works or not, in the directory you started mugen in, by a fresh `$SHELL` (a `cd` doesn't last).",
    "- Its output shows as a block of yours, and goes into the chat as your message, so mugen reads it at its next turn. It starts no turn by itself (one that asks for a password does, below).",
    "- One runs at a time; `/stop !` (or `/stop`) kills it.",
    "- A command that asks for a password (`sudo` in it, or in the alias its first word names, as `!ns`) runs in a tmux window of its own, beside the screen that sent it (not the server's private console for attached screens): type the password there, where only sudo reads it, without echo; mugen never sees it, it reads only what the command prints. When the command ends, Enter in that window brings you back, and its output goes into the chat as any `!` command's, but this one starts a turn (or reaches the running one, as a message does): mugen reads its exit and says whether it worked. Outside tmux mugen won't run such a command: run it in another terminal."])

def hl.commands() -> String:
  hl.lines([
    "## Commands",
    "- `!COMMAND`: run a shell command of yours (`/help shell`)",
    "- `/stop [NAME]`: stop the turn, or one agent (`!`: your command); `C-g`",
    "- `/now`: send the waiting messages now; `C-s`",
    "- `/goal TEXT`, `/halt`: set a goal mugen works toward, or drop it (`/goal clear`, `/goal off` drop it too)",
    "- `/model [LABEL]`, `/effort LEVEL`: the chat's model (`/model` alone prompts a list) and its effort (`/effort next` the one after)",
    "- `/relay [on|off]`: follow OpenAI → Neon → Opus on quota exhaustion",
    "- `/compactor [LABEL[:EFFORT] | auto]` (`/summaries`): the memory summary model (live, cross-vendor, persisted in `view.json`; alone opens a picker)",
    "- `/speed slow|fast`: the chat's speed (`/speed next`, or `Shift-Tab`, the other one)",
    "- `/thoughts on|off`: show the model's thoughts, summarized and dim (off at first; kept nowhere)",
    "- `/plan`, `/auto`: plan mode, auto mode; `M-m`",
    "- `/status`: the account, limits, view, model, mode, summaries and agents",
    "- `/cache [DAYS]`: the prompt cache: what the last turn, the turns before it and each day read from it (`/help cache`)",
    "- `/yes [MORE]`: say yes: sends, as your message, \"Yes, and use your own judgment. You may commit, push, update Nix inputs, rebuild this workstation and deploy.\", then MORE if you add it",
    "- `/login`: sign Claude Code in again, to switch accounts (`/login claude` when on Gemini; `/login CODE` gives it the code its page shows). Gemini uses `agy`'s own sign-in (`agy` in a terminal) (`/help setup`)",
    "- `/tree`: the memory tree as a page; `/export`: the memory as `./mugen-memory.json`",
    "- `/mouse`: the mouse to the terminal (and back)",
    "- `/image [PATH]`: an image with the message being written",
    "- `/spell [on|off]`: the spellcheck",
    "- `/words`, `/words add WORD…`, `/words rm WORD…`: your words (`/help spell`)",
    "- `/help [TOPIC]`: this help, all of it, or one topic alone; `M-?`",
    "- `/version`: which mugen this is, as `mugen --version` says",
    "- `/remind WHEN TEXT`: a reminder: TEXT comes back at WHEN as mugen's own message, which starts a turn; `/remind` alone lists them, `/remind cancel N` drops one (`/help remind`)",
    "- `/fresh [MODEL] TASK`: a fresh agent on TASK (on MODEL, as `fable-5.2`, else the chat's), which sees nothing of the chat, only TASK; its report comes back to the chat (`/help agents`)",
    "- `/meta [laws|build] [MODEL] PATH [AIMS]`: Metamorphism Design: a fresh agent distills the code at PATH into Bend laws in `PATH-laws`, then a blind agent builds it again from those laws alone; `laws` or `build` runs one step (`/help meta`)",
    "- `/ana TASK`: your own model, ana, works on the task in this directory: `ana-mugen` runs like a `!` command, her session is its output, `/stop !` cuts it",
    "- `/restart`: leave, and start mugen again at once (after a rebuild, the new one), in the same place, with the same chat",
    "- `/quit`: leave; `Esc Esc`, `C-d`, or `C-c` on an empty input",
    "`/mouse`, `/image`, `/spell` and `/words` work on the full screen only, not with `MUGEN_PLAIN`."])

def hl.setup() -> String:
  hl.lines([
    "## Setup",
    "- `/login` switches Claude Code's account from inside the chat: it shows a link (copied too, on the full screen); sign in there with the account you want, and if the page shows a code, paste it as `/login CODE`. The chat goes on with that account from its next call; a turn stopped at a usage limit goes on at once (and stops again if that account is at its limit too). `mugen login` in another window does the same, while the turn waits. A `/login` ends any sign-in before it; one waits half an hour at most.",
    "- `mugen login` signs Claude Code in (the default backend, on a Claude plan), or to another account (it says who is signed in now); `mugen logout` signs it out; `mugen --api` uses the Messages API with `ANTHROPIC_API_KEY`. `mugen --version` says the version.",
    "- `MUGEN_DIR` (default `~/.mugen`) is one chat, and one mugen holds it. For another chat beside it: `MUGEN_DIR=~/.mugen-2 mugen`.",
    "- `MUGEN_PLAIN=1` (or `TERM=dumb`, as in Emacs' shell) goes without the full screen: lines as they come, and a message of many lines between two lines of `\"\"\"`. From a pipe, each line is a message.",
    "- `MUGEN_PICK`, `MUGEN_RULES` (your instructions, default `$MUGEN_DIR/rules.md`) and the other settings: the README's Settings table.",
    "- tmux: mugen names its window, rings its bell when a reply comes while you look elsewhere, and turns `extended-keys` on. For the spellcheck's curly underline tmux needs its `usstyle` feature, e.g. `set -as terminal-features ',xterm-256color:usstyle'`; a client that attached before the setting needs to attach again.",
    "- From a phone: ssh or mosh into tmux (the README's Tailscale section). A swipe scrolls the chat.",
    "- The guide covers all of it: https://mugen.hhefesto.dev/guide.html"])

def hl.emacs() -> String:
  hl.lines([
    "## Emacs",
    "- In Emacs, `M-x mugen` opens a buffer to write mugen's messages in, beside this input: it finds this mugen by `$MUGEN_DIR/lock`, and says what to do if none runs. Both work at once: what you send from there comes as if typed here, into the history too, and what you write here stays as it is.",
    "- There `C-c C-c` sends, `C-c C-k` stops mugen (as `C-g` here), `C-c C-s` sends the waiting messages now, `S-TAB` (or `C-c C-v`) goes round the speed, `C-c C-p` switches plan and auto, `C-c C-l` shows the chat, `C-c ?` lists every key.",
    "- **Emacs mode**: `C-c C-e` in Emacs, or `M-e` here once an Emacs came, hands this input to Emacs. The input then shows what you write there, as you write it, under a pencil (`✎ emacs` in the status line); your own text waits aside. `M-e` again, typing here (mugen-web's typing too), `C-c C-e` there or leaving Emacs gives it back as it was (what you type then goes in after it).",
    "- Every other key here works as ever in emacs mode: scrolling, `C-g`, `C-s`, `Shift-Tab`, `M-m`, searching, leaving."])

def hl.remind() -> String:
  hl.lines([
    "## Reminders",
    "- `/remind WHEN TEXT` sets one: at WHEN, TEXT comes back to the chat as a message of mugen's own (\"(mugen, not the user) Reminder #N ...\"), so a turn starts for it, or the running one reads it between its tool calls.",
    "- WHEN is `+90m`, `2h`, `1d` or `30s` from now; `HH:MM`, the next one (today, else tomorrow); or `YYYY-MM-DD HH:MM`, `MM-DD HH:MM`, in local time.",
    "- `/remind` alone lists them, soonest first, with how long till each; `/remind cancel N` drops number N.",
    "- mugen sets its own with its tool `remind` (to come back to a thing later: a limit that resets, a build, a name to retry), and sees yours there too.",
    "- They live in `$MUGEN_DIR/reminders.json`, so a restart keeps them; one whose time passed while mugen was down comes as soon as it starts."])

def hl.cache() -> String:
  hl.lines([
    "## The prompt cache",
    "- Each request sends the whole chat as mugen holds it (the view, then the turn's messages); what the API has cached of it is read there instead of sent anew. The cache keeps what a request wrote for an hour (mugen asks for hour-long marks).",
    "- When a turn ends, a dim line says how it went: `cache 98% read: 3.5M of 3.6M in \u{b7} start cold 6% \u{b7} 72.9k written, 40 new \u{b7} 11.0k out`. The share read is of all the turn's requests (one a tool call); `start` is its first request, the one that finds the cache warm (half or more of it read) or cold.",
    "- `/cache` shows the last 7 days (`/cache 30`: thirty): the chat's last turn, whole and its start, as bars; the eight turns before it; then a row a day: the share read of all requests, of the chat's turns, how many of them began warm, the summaries' and goal checks' share, the agents'. From a shell, `mugen cache [DAYS]` prints the same, whether a mugen runs or not.",
    "- mugen keeps each request's tokens as it is made, in `$MUGEN_DIR/run/usage/DAY.jsonl`. The requests made before mugen kept them (before 0.35.0) come from Claude Code's own transcripts, which it keeps 30 days: `nix run github:hhefesto/mugen#usage-import` reads them into `DAY.cc.jsonl`, and can be run again at any time."])

def hl.topics() -> List<&2, hl.Topic>:
  [hl.Topic{"writing", "the input: new lines, pastes, emacs keys, history, Tab", hl.writing()},
   hl.Topic{"working", "while mugen works: waiting messages, `↑`, `C-s`, `C-g`, goals", hl.working()},
   hl.Topic{"reading", "scrolling, `Home` and `End`, folding, selecting to copy, copy mode (`C-x o`)", hl.reading()},
   hl.Topic{"spell", "the spellcheck, and your words (`M-a`, `/words`)", hl.spell()},
   hl.Topic{"modes", "plan and auto (`M-m`), the speed (`Shift-Tab`), the model, the effort", hl.modes()},
   hl.Topic{"emacs", "writing from Emacs (`M-x mugen`), emacs mode (`M-e`)", hl.emacs()},
   hl.Topic{"agents", "the agents' tabs", hl.agents()},
   hl.Topic{"meta", "Metamorphism Design: `/meta`, a codebase's laws, then a blind build from them", hl.meta()},
   hl.Topic{"shell", "`!COMMAND`, your own shell commands", hl.shell()},
   hl.Topic{"remind", "reminders: `/remind WHEN TEXT`, mugen's own", hl.remind()},
   hl.Topic{"cache", "the prompt cache: `/cache`, the line after a turn", hl.cache()},
   hl.Topic{"commands", "every command, in a list", hl.commands()},
   hl.Topic{"setup", "`MUGEN_DIR`, `MUGEN_PLAIN`, tmux, the phone", hl.setup()}]

# The pages ------------------------------------------------------------------------

def hl.toc(ts: List<&2, hl.Topic>) -> List<&2, String>:
  match ts:
    case []:
      []
    case +t <> rest:
      ("- `" ++ hl.topic.name(t) ++ "`: " ++ hl.topic.about(t)) <> hl.toc(rest)

def hl.index() -> String:
  hl.lines(List.append(&2, String, [
    "## mugen: one chat that never ends",
    "Write a message and press `Enter`. The keys you'll use most:",
    "- `Enter` sends; `Alt-Enter` makes a new line",
    "- `C-g` stops mugen; `C-s` sends the messages waiting now",
    "- `C-r` and `C-s` search the chat, back and forward; again, the next match",
    "- `↑` on an empty input takes a waiting message back to edit",
    "- `PgUp`, `PgDn` and the wheel scroll; on an empty input `Home` goes to the top, `End` to the end",
    "- `M-p` and `M-n` (or `M-↑` and `M-↓`) go to mugen's answer before and after, past its thoughts and tools",
    "- a click folds or opens a block; `M-o` all of them",
    "- a click on a question of mugen's quotes it in the input, to answer under; `M-q` goes to the nearest one (`/help reading`)",
    "- `Shift-Tab` goes round the speed (`slow`, `fast`: the effort stays, `/effort` changes it); `M-m` switches plan and auto mode",
    "- `C-x o` goes into copy mode: a point to move through the chat, `C-SPC` the mark, `M-w` copies, as in Emacs (`/help reading`)",
    "- `M-e` hands the input to Emacs (`M-x mugen` there) and takes it back",
    "- `M-s` fixes a red word; `M-a` adds it to your words",
    "- `Esc Esc` leaves (what runs goes on at the next start)",
    "`/help TOPIC` shows one topic alone (`Tab` completes it), `M-?` all of this again. Every topic, in full below:"], hl.toc(hl.topics())))

def hl.texts(ts: List<&2, hl.Topic>) -> List<&2, String>:
  match ts:
    case []:
      []
    case +t <> rest:
      hl.topic.text(t) <> hl.texts(rest)

# the whole help: the index, then every topic, one after another
def hl.all() -> String:
  String.join(hl.index() <> hl.texts(hl.topics()), "\n\n")

def hl.find(ts: List<&2, hl.Topic>, +name: String) -> Maybe<&2, hl.Topic>:
  match ts:
    case []:
      None{}
    case +t <> rest:
      Bool.pick(Maybe<&2, hl.Topic>, String.eq(hl.topic.name(t), name), Some{t}, hl.find(rest, name))

def hl.names(ts: List<&2, hl.Topic>) -> List<&2, String>:
  match ts:
    case []:
      []
    case +t <> rest:
      hl.topic.name(t) <> hl.names(rest)

def hl.page.of(m: Maybe<&2, hl.Topic>, +arg: String) -> String:
  match m:
    case Some{t}:
      hl.topic.text(t)
    case None{}:
      "No help topic `" ++ arg ++ "`; the topics are " ++ String.join(hl.names(hl.topics()), ", ") ++ ".\n\n" ++ hl.all()

# /help ARG's page: "" or "all" everything, else the topic named
def hl.page(+arg: String) -> String:
  +a = String.trim(arg)
  Bool.pick(String, Bool.or(String.is_empty(a), String.eq(a, "all")), hl.all(), hl.page.of(hl.find(hl.topics(), a), a))

def hl.cmds.of(ns: List<&2, String>) -> List<&2, String>:
  match ns:
    case []:
      []
    case +n <> rest:
      ("/help " ++ n) <> hl.cmds.of(rest)

# what Tab completes after /help
def hl.cmds() -> List<&2, String>:
  hl.cmds.of(hl.names(hl.topics()))
