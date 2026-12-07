
import Base
import ./Cache.bend as C

# The laws of the prompt cache's arithmetic (Cache.bend), which /cache
# shows (Usage.bend): each an open claim here, proved in PROOF.bend
# (`bend bend/PROOF.bend` checks the proofs; `--verdict` checks them again
# with BendTT's kernel: AGENTS.md, Laws). What they say, in words:
#
# - a request's input is its three counts, no more and nothing twice, and
#   what was read is never more than all of it;
# - a share is a percentage: never past 100, whatever the counts are;
# - counts add up in any grouping and any order, nothing added changes
#   nothing, and the input of a sum is the sum of the inputs: so the days
#   (and their files) can be summed side by side and their sums added, as
#   Usage.bend does, for the same answer as one by one;
# - the sums /cache shows (a kind's requests, the three kinds together)
#   add up the same way.

# Parts and the whole ------------------------------------------------------------

# all of a request's input: what it read, what it sent anew, what it wrote
law total_parts:
  for +u: C.ca.U
  {C.ca.total(u) == Nat.add(C.ca.read(u), Nat.add(C.ca.sent(u), C.ca.made(u))) : Nat}

# what was read from the cache is part of the input, never more than it
law read_le_total:
  for +u: C.ca.U
  {Nat.is_le(C.ca.read(u), C.ca.total(u)) == True{} : Bool}

# Shares -------------------------------------------------------------------------

# a share is never past 100 percent, whatever part and whole are
law pct_le_100:
  for part: Nat
  for whole: Nat
  {Nat.is_le(C.ca.pct(part, whole), 100n) == True{} : Bool}

# so the hit rate is between 0 and 100
law hit_le_100:
  for +u: C.ca.U
  {Nat.is_le(C.ca.hit(u), 100n) == True{} : Bool}

# Adding counts --------------------------------------------------------------------

# nothing added changes no count
law add_zero_l:
  for u: C.ca.U
  {C.ca.add(C.ca.zero(), u) == u : C.ca.U}

law add_zero_r:
  for u: C.ca.U
  {C.ca.add(u, C.ca.zero()) == u : C.ca.U}

# in any grouping
law add_assoc:
  for a: C.ca.U
  for b: C.ca.U
  for c: C.ca.U
  {C.ca.add(C.ca.add(a, b), c) == C.ca.add(a, C.ca.add(b, c)) : C.ca.U}

# in any order
law add_comm:
  for a: C.ca.U
  for b: C.ca.U
  {C.ca.add(a, b) == C.ca.add(b, a) : C.ca.U}

# the input of two requests together is the one's and the other's
law total_add:
  for a: C.ca.U
  for b: C.ca.U
  {C.ca.total(C.ca.add(a, b)) == Nat.add(C.ca.total(a), C.ca.total(b)) : Nat}

# Adding sums ------------------------------------------------------------------------

law plus_none_l:
  for s: C.ca.Sum
  {C.ca.plus(C.ca.none(), s) == s : C.ca.Sum}

law plus_none_r:
  for s: C.ca.Sum
  {C.ca.plus(s, C.ca.none()) == s : C.ca.Sum}

law plus_assoc:
  for a: C.ca.Sum
  for b: C.ca.Sum
  for c: C.ca.Sum
  {C.ca.plus(C.ca.plus(a, b), c) == C.ca.plus(a, C.ca.plus(b, c)) : C.ca.Sum}

law plus_comm:
  for a: C.ca.Sum
  for b: C.ca.Sum
  {C.ca.plus(a, b) == C.ca.plus(b, a) : C.ca.Sum}

# the three kinds' sums (a day's, some days')
law tot_plus_assoc:
  for a: C.ca.Tot
  for b: C.ca.Tot
  for c: C.ca.Tot
  {C.ca.tot.plus(C.ca.tot.plus(a, b), c) == C.ca.tot.plus(a, C.ca.tot.plus(b, c)) : C.ca.Tot}

law tot_plus_comm:
  for a: C.ca.Tot
  for b: C.ca.Tot
  {C.ca.tot.plus(a, b) == C.ca.tot.plus(b, a) : C.ca.Tot}
