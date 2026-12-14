
import Base

# Cache: the prompt cache's arithmetic. A request's input is three counts
# of tokens: those sent anew (the API's input_tokens), those read from the
# cache (cache_read_input_tokens: a hit) and those written to it
# (cache_creation_input_tokens: a miss, kept for the next request). The
# share read is the hit rate, in percent. Counts add up field by field, so
# the requests of a turn, a day or a file sum in any grouping and order
# (Usage.bend sums the days side by side).
#
# Pure, on Base alone: its laws are LAWS.bend's, proved in PROOF.bend.
#
# Every def is prefixed `ca.` (a program's defs share one namespace).

# a request's input tokens: sent anew, read from the cache, written to it
type ca.U is Data:
  ca.U{sent: Nat, read: Nat, made: Nat}

def ca.zero() -> ca.U:
  ca.U{0n, 0n, 0n}

def ca.sent(u: ca.U) -> Nat:
  match u:
    case ca.U{s, r, m}:
      s

def ca.read(u: ca.U) -> Nat:
  match u:
    case ca.U{s, r, m}:
      r

def ca.made(u: ca.U) -> Nat:
  match u:
    case ca.U{s, r, m}:
      m

# all of its input: what was read, sent anew and written
def ca.total(u: ca.U) -> Nat:
  match u:
    case ca.U{s, r, m}:
      Nat.add(r, Nat.add(s, m))

def ca.add(a: ca.U, b: ca.U) -> ca.U:
  match a b:
    case ca.U{s1, r1, m1} ca.U{s2, r2, m2}:
      ca.U{Nat.add(s1, s2), Nat.add(r1, r2), Nat.add(m1, m2)}

# part of whole in percent, rounded down, never past 100 (of nothing: 0)
def ca.pct(part: Nat, whole: Nat) -> Nat:
  Nat.min(100n, Nat.div(Nat.mul(part, 100n), whole))

# the hit rate: the share of its input read from the cache, in percent
def ca.hit(+u: ca.U) -> Nat:
  ca.pct(ca.read(u), ca.total(u))

# a first request is warm when half its input or more came from the cache
# (seen: a cold one reads the system prompt at most, under 10%; a warm one
# all but the new messages, over 80%)
def ca.warm(+u: ca.U) -> Bool:
  Nat.is_ge(ca.hit(u), 50n)

# A live turn on the Messages API. Empty is a span with no responses;
# Gap is a response missing its counts (not the same as a cache miss).
# Spans combine in request order, keeping the first request for "start".
type ca.Meter is Data:
  ca.Empty{}
  ca.Gap{}
  ca.Measured{first: ca.U, all: ca.U, output: Nat}

def ca.sample(+u: ca.U, out: Nat) -> ca.Meter:
  ca.Measured{u, u, out}

def ca.follow(a: ca.Meter, b: ca.Meter) -> ca.Meter:
  match a b:
    case ca.Empty{} t:
      t
    case ca.Gap{} _:
      ca.Gap{}
    case ca.Measured{f, s, x} ca.Empty{}:
      ca.Measured{f, s, x}
    case ca.Measured{f, s, x} ca.Gap{}:
      ca.Gap{}
    case ca.Measured{f, s, x} ca.Measured{g, t, y}:
      ca.Measured{f, ca.add(s, t), Nat.add(x, y)}

# Sums ------------------------------------------------------------------------

# what some requests add up to: how many, their tokens; of them the first
# requests of their turns (the starts): how many, how many warm, their tokens
type ca.Sum is Data:
  ca.Sum{reqs: Nat, u: ca.U, starts: Nat, warm: Nat, su: ca.U}

def ca.none() -> ca.Sum:
  ca.Sum{0n, ca.zero(), 0n, 0n, ca.zero()}

def ca.sum.reqs(s: ca.Sum) -> Nat:
  match s:
    case ca.Sum{n, u, st, w, su}:
      n

def ca.sum.u(s: ca.Sum) -> ca.U:
  match s:
    case ca.Sum{n, u, st, w, su}:
      u

def ca.sum.starts(s: ca.Sum) -> Nat:
  match s:
    case ca.Sum{n, u, st, w, su}:
      st

def ca.sum.warm(s: ca.Sum) -> Nat:
  match s:
    case ca.Sum{n, u, st, w, su}:
      w

def ca.sum.su(s: ca.Sum) -> ca.U:
  match s:
    case ca.Sum{n, u, st, w, su}:
      su

def ca.plus(a: ca.Sum, b: ca.Sum) -> ca.Sum:
  match a b:
    case ca.Sum{n1, u1, s1, w1, f1} ca.Sum{n2, u2, s2, w2, f2}:
      ca.Sum{Nat.add(n1, n2), ca.add(u1, u2), Nat.add(s1, s2), Nat.add(w1, w2), ca.add(f1, f2)}

def ca.one.warm(w: Bool) -> Nat:
  match w:
    case True{}:
      1n
    case False{}:
      0n

# one request as a sum: a turn's first, or one after it
def ca.one(first: Bool, +u: ca.U) -> ca.Sum:
  match first:
    case True{}:
      ca.Sum{1n, u, 1n, ca.one.warm(ca.warm(u)), u}
    case False{}:
      ca.Sum{1n, u, 0n, 0n, ca.zero()}

# Whose requests: the chat's turns; mugen's own one-request calls (its
# summaries, and a goal's checks); the agents'
type ca.Tot is Data:
  ca.Tot{chat: ca.Sum, sums: ca.Sum, agents: ca.Sum}

def ca.tot.none() -> ca.Tot:
  ca.Tot{ca.none(), ca.none(), ca.none()}

def ca.tot.chat(t: ca.Tot) -> ca.Sum:
  match t:
    case ca.Tot{c, s, a}:
      c

def ca.tot.sums(t: ca.Tot) -> ca.Sum:
  match t:
    case ca.Tot{c, s, a}:
      s

def ca.tot.agents(t: ca.Tot) -> ca.Sum:
  match t:
    case ca.Tot{c, s, a}:
      a

def ca.tot.plus(a: ca.Tot, b: ca.Tot) -> ca.Tot:
  match a b:
    case ca.Tot{c1, s1, a1} ca.Tot{c2, s2, a2}:
      ca.Tot{ca.plus(c1, c2), ca.plus(s1, s2), ca.plus(a1, a2)}

# all of them together
def ca.tot.all(t: ca.Tot) -> ca.Sum:
  match t:
    case ca.Tot{c, s, a}:
      ca.plus(c, ca.plus(s, a))

# a request put where it belongs: k 0 the chat's, 1 mugen's own, else an
# agent's
def ca.tot.one(k: Nat, s: ca.Sum) -> ca.Tot:
  match k:
    case 0n:
      ca.Tot{s, ca.none(), ca.none()}
    case 1n:
      ca.Tot{ca.none(), s, ca.none()}
    case _:
      ca.Tot{ca.none(), ca.none(), s}

# A bar ------------------------------------------------------------------------

# of w cells, those a share of p percent fills (rounded down; at least one
# for any share above nothing, so a little is not shown as none)
def ca.cells(+p: Nat, +w: Nat) -> Nat:
  +n = Nat.min(w, Nat.div(Nat.mul(p, w), 100n))
  Bool.pick(Nat, Bool.and(Nat.is_eq(n, 0n), Bool.and(Nat.is_gt(p, 0n), Nat.is_gt(w, 0n))), 1n, n)
