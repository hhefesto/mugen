import Base
import ./Json.bend as J

# Ev: what the hub hears. One computation, the hub (Hub.bend), owns the
# memory and the chat; every other one (the stdin reader, each compaction,
# the turn's call, each agent's) tells it what happened through its inbox, a
# Chan(ev.Ev), and asks it for what only it knows (a zoom, a spawn) with a
# channel of its own to answer on.
#
# Every def is prefixed `ev.` (a program's defs share one namespace).

# a tool's result: its text, whether it failed
type ev.Out is Data:
  ev.Out{text: String, fail: Bool}

# what a running call is sent: a message to take between its tool calls, or
# its stop
type ev.Say is Data:
  ev.Text{text: String}
  ev.Stop{}

# who: "" for mugen's turn, else an agent's name.
#   Line, Eof       the user typed a line; stdin ended
#   Built           a compaction's line (none: it was cut, to build anew)
#   Entry           a message of a call, to log: a reply, a tool call, its result
#   Show            one only shown, never logged: a thought, a busy note
#   Req             a tool only the hub runs (zoom, date, spawn, tell)
#   End             a call ended: answered, its text; else why, and whose
#                   doing (Compact.bend cp.End); `left` messages sent to it
#                   it never took
#   Goal            a goal check's answer
#   Ran             the user's own shell command (`!command`) ended: what
#                   it printed, as the shell tool says it; `turn`: it ran
#                   in a terminal of its own (a password's, `!ns`), so its
#                   end is taken as a message is (Hub.bend hb.ran)
#   Login           /login's sign-in of Claude Code: (step 0) out, its
#                   link, then what it printed; (1) it ended: out, its
#                   exit status (or late, gone) then its last lines, and
#                   status, `claude auth status --json` then
#   Older           M-Up past the full screen's oldest answer: the log's
#                   answer before message `before`, and what it answers;
#                   n of them back (1 for M-Up, 50 for a search's C-r)
#                   (Hub.bend hb.older, Screen.bend sc.Old)
#   Resume          the usage limit mugen's turn stopped at has reset: go
#                   on, if the chat still has `at` messages (nothing came
#                   since) and nothing runs (Hub.bend hb.limit.over)
#   Signed          while the turn waits at that limit, Claude Code was
#                   signed in, outside the chat (`mugen login` in another
#                   window), to another account: status, `claude auth
#                   status --json` then; as /login's sign-in, if the chat
#                   still has `at` messages (Hub.bend hb.login.seen)
#   Late            a message's clock ran out: cut a command that keeps the
#                   call from reading it (Hub.bend hb.late.over)
#   Took            the call took n more of the messages handed to it as it
#                   ran: they are read (the screen's "handed to mugen" no
#                   longer counts them)
#   Remind          a reminder's time came: every one due comes to the chat
#                   (Hub.bend hb.rd.fire)
type ev.Ev is Data:
  ev.Line{text: String}
  ev.Join{id: Nat, out: Chan(String)}
  ev.Gone{id: Nat}
  ev.Remote{id: Nat, pid: U32, text: String}
  ev.Eof{}
  ev.Built{epoch: Nat, l: U32, i: U32, quota: Bool, line: Maybe<&2, String>}
  ev.Entry{who: String, kind: String, text: String}
  ev.Show{who: String, kind: String, text: String}
  ev.Req{who: String, name: String, input: J.Json, reply: Chan(ev.Out)}
  ev.End{who: String, ok: Bool, text: String, stop: U32, left: U32}
  ev.Goal{goal: String, ok: Bool, text: String, wire: Nat, quota: Bool}
  ev.Ran{command: String, out: String, turn: Bool}
  ev.Login{step: U32, out: String, status: String}
  ev.Older{before: U32, n: U32}
  ev.Resume{at: U32}
  ev.Signed{at: U32, status: String}
  ev.Late{}
  ev.Took{who: String, n: U32}
  ev.Remind{}

# sent, whatever came of it (a hub gone ends the program anyway)
def ev.send(+c: Chan(ev.Ev), e: ev.Ev) -> IO(Unit):
  IO.bind(Result<&1, &1, ev.Ev, Unit>, Unit, Chan.send(ev.Ev, c, e), r => IO.pure(Unit, Unit{}))
