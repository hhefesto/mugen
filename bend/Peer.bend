import Base

# Peers of one chat. 0 means no one, 1 the console; connection ids
# start at 2 and are not reused during an owner's lifetime.
type pe.Held is Data:
  pe.Held{owner: Nat, text: String}

def pe.mine(+id: Nat, msg: pe.Held) -> Maybe<&2, String>:
  pe.Held{owner, t} = msg
  Bool.pick(Maybe<&2, String>, Nat.is_eq(id, owner), Some{t}, None{})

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
