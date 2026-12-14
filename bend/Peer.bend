import Base

# Peers of one chat. 0 means no one, 1 the console; connection ids
# start at 2 and are not reused during an owner's lifetime.
type pe.Held is Data:
  pe.Held{owner: Nat, text: String}

def pe.mine(+id: Nat, msg: pe.Held) -> Maybe<&2, String>:
  pe.Held{owner, t} = msg
  Bool.pick(Maybe<&2, String>, Nat.is_eq(id, owner), Some{t}, None{})

# tmux destination of a password-taking command. The console uses its
# own environment; an attached terminal may use only its own pane and
# socket. No default server, web pane or fallback for missing metadata.
type pe.Term is Data:
  pe.Here{pane: String}
  pe.There{sock: String, pane: String}
  pe.Away{}

def pe.digits(t: String) -> Bool:
  match t:
    case SNil{}:
      False{}
    case SCon{Chr{+x}, +rest}:
      U32.is_ge(x, 48) && U32.is_le(x, 57) && (String.is_empty(rest) || pe.digits(rest))

def pe.pane(pane: String) -> Bool:
  match pane:
    case SCon{Chr{37}, t}:
      pe.digits(t)
    case _:
      False{}

def pe.remote(+sock: String, +pane: String) -> pe.Term:
  Bool.pick(pe.Term, String.starts_with(sock, "/") && pe.pane(pane), pe.There{sock, pane}, pe.Away{})

def pe.env.find(xs: List<&2, String>, +key: String) -> String:
  match xs:
    case Nil{}:
      ""
    case Con{+h, t}:
      Bool.pick(String, String.starts_with(h, key), String.drop(h, String.length(key)), pe.env.find(t, key))

def pe.env.sock(xs: List<&2, String>) -> String:
  match xs:
    case Con{h, t}:
      h
    case Nil{}:
      ""

def pe.attached(+vars: List<&2, String>) -> pe.Term:
  pe.remote(pe.env.sock(String.split(pe.env.find(vars, "TMUX="), ',')), pe.env.find(vars, "TMUX_PANE="))

# A pane id is local to its server. Only the web/owner console can be
# advertised to the app (which resolves ids on the console's socket).
def pe.publish(t: pe.Term) -> Bool:
  match t:
    case pe.Here{p}: True{}
    case _: False{}

# A single frame is either more text for the same request, or its end.
# Text is split on character boundaries, never in a UTF-8 sequence.
type pe.Frame is Data:
  pe.More{text: String}
  pe.Last{text: String}
  pe.Bad{}

def pe.read(s: String) -> pe.Frame:
  match s:
    case SCon{Chr{43}, t}:
      pe.More{t}
    case SCon{Chr{46}, t}:
      pe.Last{t}
    case _:
      pe.Bad{}

def pe.write(f: pe.Frame) -> String:
  match f:
    case pe.More{t}:
      SCon{'+', t}
    case pe.Last{t}:
      SCon{'.', t}
    case pe.Bad{}:
      ""

def pe.packet(+s: String) -> pe.Frame:
  +xs = String.take(s, 8192n)
  Bool.pick(pe.Frame, String.is_empty(String.drop(s, 8192n)), pe.Last{xs}, pe.More{xs})
