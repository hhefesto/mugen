# mugen in Emacs

`M-x mugen` opens `*mugen*`, a buffer to write mugen's messages in. It
works beside mugen's own input: both at once, neither in the other's way.
What you send from Emacs comes as if typed in mugen and sent (into its
history too; a `/command` runs as one); what you were writing in mugen
stays as it was. Needs mugen 0.24.0 or later.

## Starting

| | |
|---|---|
| `M-x mugen` (`C-c m` in hhefesto's Spacemacs) | open `*mugen*`, connected to the running mugen |
| no mugen running | `*mugen: not running*` says why and what to do; `s` starts one in tmux, `g` looks again |

It finds the mugen of `mugen-dir` (`$MUGEN_DIR`, else `~/.mugen`): the
`lock` file names its pid and tmux pane, and `run/state.json` says it reads
Emacs (`"emacs": 1`). For another chat, set `mugen-dir`.

## Keys in `*mugen*`

| Key | Does | mugen's own |
|---|---|---|
| `C-c C-c`, `C-RET` | send the message | `Enter` |
| `RET`, `M-RET` | a new line (`RET` sends if `mugen-return-sends`) | `Alt-Enter` |
| `M-p` `M-n` | the message sent before, after (mugen's history file) | `↑` `↓` |
| `M-r` | pick a message sent before | `M-r` |
| `C-c C-k` | stop mugen's turn | `C-g` |
| `C-c C-s` | send the waiting messages now | `C-s` |
| `S-TAB`, `C-c C-v` | the speed, round (`C-u C-c C-v`: pick it) | `Shift-Tab` |
| `C-c C-p` | plan or auto mode | `M-m` |
| `C-c C-m` | choose the model from mugen's list (`/model`) | `/model` |
| `C-c C-e` | emacs mode on or off (below) | `M-e` |
| `C-c /` | any command: `/status`, `/goal …`, `/model …` | |
| `C-c C-l` | mugen's chat, read only, beside the buffer (`n` `p` `g` `q`) | |
| `C-c C-j` | go to mugen's own screen (its tmux window) | |
| `C-c C-r` | look for mugen again (after `/restart`) | |
| `C-c C-w` | fix the word at point: hunspell's guesses (`i` there adds it to your words) | `M-s` |
| `C-c C-a` | add the word at point to your words | `M-a` |
| `C-c C-t` | the spellcheck on or off | `/spell` |
| `C-c C-q` | close the buffer (mugen goes on) | |
| `C-c ?` | this list, in Emacs | `M-?` |

The header line says how mugen is: version, model, effort and speed
(`opus-5.5 · xhigh slow`), plan or auto, whether it works, the messages
waiting, and `✎` while Emacs writes mugen's input.

## Velocity

`Shift-Tab` in mugen (`S-TAB` here) goes round the chat's speed, the
effort staying: `xhigh slow` → `xhigh fast` → `xhigh slow`. `fast` is the
API's fast mode (Claude Code's `--fast-mode on`): the answer comes faster,
each token costs more. It is `/speed next`; `/speed slow|fast` names one.
The effort (`low` … `max`, how long Claude thinks) changes by `/effort
LEVEL` or `/effort next`; till 0.25.0 `Shift-Tab` went round it. Plan and
auto moved from `Shift-Tab` to `M-m` in 0.24.0.

## Emacs mode

`C-c C-e` here, or `M-e` in mugen once an Emacs came, hands mugen's input
to Emacs: mugen's input shows what you write here as you write it, under a
pencil (`✎ emacs` on its status line). Your own text in mugen waits aside.
`C-c C-e` again, `M-e` in mugen, closing `*mugen*`, leaving Emacs, or
typing in mugen (mugen-web's typing too: it types into mugen's pane) gives
mugen its input back, as it was, and what is typed goes in after it.
Scrolling, `C-g`, `C-s`, `Shift-Tab`, `M-m`, searching and leaving work in
mugen as ever meanwhile.

## How it talks to mugen

Each ask is a JSON object in a file of its own in
`$MUGEN_DIR/run/emacs/in/` (`{"do":"send","text":"…"}`, `stop`, `now`,
`velocity`, `drive`, `draft`, `hello`, `bye`), written as `.NAME.json` and
renamed once whole; mugen reads them five times a second, in their names'
order, and deletes each. While Emacs writes the input, mugen keeps
`run/emacs/driven` (`pid N`). Nothing listens on a port.

## Settings

`mugen-dir`, `mugen-return-sends`, `mugen-chat-messages`, `mugen-refresh`,
`mugen-draft-delay`, `mugen-program`, `mugen-tmux-program`:
`M-x customize-group RET mugen`.

## Spelling

`*mugen*` checks your spelling as you write, as mugen's own input does:
`flyspell-mode`, run on hunspell's `en_US` and your words,
`~/.hunspell_en_US` (the file mugen's `/words` and `M-a` keep, so a word
known in one is known in the other). A word hunspell doesn't know is
underlined. `C-c C-w` on it shows hunspell's guesses (pick one, or `i` to
add it to your words, `a` to accept it this session); `C-c C-a` adds it to
your words at once; flyspell's own keys work too (`C-.` fixes the word at
point with the first guess and goes round them, `C-,` goes to the next
underlined word, `C-c $` is a menu of guesses). `C-c C-t` turns it off and
on. The flake's `emacs-mugen` runs mugen's own hunspell (with `en_US`);
elsewhere `mugen-spell-program` names one, `mugen-spell-dictionary` and
`mugen-spell-words` the dictionary and the words, and `mugen-spell` nil
keeps it off.

### Using it, step by step (Spacemacs, `emacs` editing style)

1. Open `*mugen*` (`C-c m`). The spellcheck is already on: nothing to
   start. A word hunspell doesn't know is underlined once you have typed
   past it (the word under the cursor waits until you leave it). Words in
   `~/.hunspell_en_US` (yours, shared with mugen's own `/words`) are never
   underlined.
2. Fix a word: put the cursor on it (or just after it) and press
   `C-c C-w`. A `*Choices*` window lists hunspell's guesses, each with a
   digit or letter before it; press that key to put the guess in. Other
   keys there: `i` keeps the word as it is and adds it to your words for
   good; `a` accepts it until Emacs closes; `r` lets you type the fix
   yourself; `SPC` leaves it; `C-g` gets out.
3. Keep a word without the menu: `C-c C-a` on it adds it to your words
   (mugen's `M-a` does the same, into the same file).
4. Go through the mistakes: `C-,` goes to the next underlined word, `C-.`
   puts in the first guess for the word at point (press it again for the
   next guess). Spacemacs' `spell-checking` layer works here too, under
   the leader `M-m S`: `M-m S n` next mistake, `M-m S s` fix the word at
   point from a list you can narrow, `M-m S a g` add the word to your
   words, `M-m S b` check the whole buffer again (after pasting a long
   text, say).
5. `C-c C-t` turns the spellcheck off (and on again). Your setting stays
   for that buffer only; `mugen-spell` nil keeps it off from the start.

Nothing underlined, even on a word like `speling`? Look at the echo area
as `*mugen*` opens: `mugen: no spellcheck: hunspell isn't here` means
Emacs can't find hunspell (set `mugen-spell-program` to its path, or run
the flake's `emacs-mugen`); otherwise `C-c C-t` twice starts it again.
