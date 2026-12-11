
import Base

# Tail: an agent's tab read from its log's end first. A switch to an
# agent's tab used to read its whole log (docs/agent/NAME.jsonl, up to
# megabytes) and parse every line before the screen drew again; it reads
# only the log's last `ta.most()` bytes now, shows their whole lines at
# once, and reads the rest in the background: the log's lines but the
# tail's last m, which go before the tail's in the tab when they come
# (Screen.bend, The agent's tab). What must hold for that to be the whole
# log, nothing lost and nothing twice:
#
# - the tail starts inside the log and ends where the log did at the
#   switch, and is never more than `most` bytes, however long the log is;
#   a log no longer than that is read whole (no rest to read);
# - the lines of a text cut right after a newline are the lines before
#   the cut, then those after it (Base's String.lines, as the log is read);
# - the tail's lines, its first (cut by where the tail starts) left to the
#   rest, are the lines after its first newline;
# - the rest, the whole's lines but as many as the tail's, is what came
#   before them: the rest's lines, then the tail's, are the whole log's.
#
# Pure, on Base alone: its laws are LAWS.bend's, proved in PROOF.bend. The
# lines are parsed one by one (Store.bend st.agent.recs), so the rest's
# parsed, then the tail's, are the whole's parsed (tested by the check
# tail, not proved: the parse is Json.bend's).
#
# Every def is prefixed `ta.` (a program's defs share one namespace).

# what a switch reads of an agent's log: its last 128 KiB (a few hundred
# entries; the screen shows the last 400 blocks of the chat anyway)
def ta.most() -> Nat:
  131072n

# where the tail starts in a log of `size` bytes
def ta.from(size: Nat, most: Nat) -> Nat:
  Nat.sub(size, most)

# how many bytes the tail is
def ta.size(+size: Nat, +most: Nat) -> Nat:
  Nat.min(size, most)

# the tail's lines: all of its text's when it starts the log (whole), else
# all but its first, which the rest has whole
def ta.lines(whole: Bool, t: String) -> List<&2, String>:
  match whole:
    case True{}:
      String.lines(t)
    case False{}:
      List.tail(&2, String, String.lines(t))

# the rest: a log's lines but its last m (the tail's)
def ta.rest(+ls: List<&2, String>, +m: Nat) -> List<&2, String>:
  List.take(&2, String, ls, Nat.sub(List.length(&2, String, ls), m))
