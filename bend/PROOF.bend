
import Base
import ./Cache.bend as C
import ./LAWS.bend as Laws

# The proofs of LAWS.bend. Nothing here is trusted: `bend bend/PROOF.bend`
# checks every def, and `--verdict` rechecks them with BendTT's kernel.

# Numbers --------------------------------------------------------------------------

law nat_add_zero:
  for x: Nat
  {Nat.add(x, 0n) == x : Nat}

def nat_add_zero(x):
  match x:
    case 0n:
      {==}
    case 1n+p:
      %nat_add_zero(p) : {1n+Nat.add(p, 0n) == 1n+_ : Nat}
      {==}

law nat_add_succ:
  for x: Nat
  for -y: Nat
  {Nat.add(x, 1n+y) == 1n+Nat.add(x, y) : Nat}

def nat_add_succ(x, y):
  match x:
    case 0n:
      {==}
    case 1n+p:
      %nat_add_succ(p, y) : {1n+Nat.add(p, 1n+y) == 1n+_ : Nat}
      {==}

law nat_add_comm:
  for x: Nat
  for +y: Nat
  {Nat.add(x, y) == Nat.add(y, x) : Nat}

def nat_add_comm(x, y):
  match x:
    case 0n:
      %nat_add_zero(y) : {_ == Nat.add(y, 0n) : Nat}
      {==}
    case 1n+p:
      %Equal.sym(Nat, Nat.add(y, 1n+p), 1n+Nat.add(y, p), nat_add_succ(y, p)) : {1n+Nat.add(p, y) == _ : Nat}
      %nat_add_comm(p, y) : {1n+Nat.add(p, y) == 1n+_ : Nat}
      {==}

law nat_add_assoc:
  for x: Nat
  for -y: Nat
  for -z: Nat
  {Nat.add(Nat.add(x, y), z) == Nat.add(x, Nat.add(y, z)) : Nat}

def nat_add_assoc(x, y, z):
  match x:
    case 0n:
      {==}
    case 1n+p:
      %nat_add_assoc(p, y, z) : {1n+Nat.add(Nat.add(p, y), z) == 1n+_ : Nat}
      {==}

# (a + b) + (c + d) is (a + c) + (b + d)
law nat_add_swap:
  for a: Nat
  for +b: Nat
  for +c: Nat
  for -d: Nat
  {Nat.add(Nat.add(a, b), Nat.add(c, d)) == Nat.add(Nat.add(a, c), Nat.add(b, d)) : Nat}

def nat_add_swap(a, b, c, d):
  match a:
    case 0n:
      %nat_add_assoc(c, b, d) : {Nat.add(b, Nat.add(c, d)) == _ : Nat}
      %nat_add_comm(b, c) : {Nat.add(b, Nat.add(c, d)) == Nat.add(_, d) : Nat}
      %nat_add_assoc(b, c, d) : {_ == Nat.add(Nat.add(b, c), d) : Nat}
      {==}
    case 1n+p:
      %nat_add_swap(p, b, c, d) : {1n+Nat.add(Nat.add(p, b), Nat.add(c, d)) == 1n+_ : Nat}
      {==}

# a is never more than a + b
law nat_le_add:
  for a: Nat
  for b: Nat
  {Nat.is_le(a, Nat.add(a, b)) == True{} : Bool}

def nat_le_add(a, b):
  match a b:
    case 0n 0n:
      {==}
    case 0n 1n+bp:
      {==}
    case 1n+ap y:
      nat_le_add(ap, y)

# the smaller of two is never more than the first
law nat_min_le:
  for a: Nat
  for b: Nat
  {Nat.is_le(Nat.min(a, b), a) == True{} : Bool}

def nat_min_le(a, b):
  match a b:
    case 0n y:
      {==}
    case 1n+ap 0n:
      {==}
    case 1n+ap 1n+bp:
      nat_min_le(ap, bp)

# Parts and the whole ------------------------------------------------------------

def Laws.total_parts(u):
  match u:
    case C.ca.U{s, r, m}:
      {==}

def Laws.read_le_total(u):
  match u:
    case C.ca.U{s, r, m}:
      nat_le_add(r, Nat.add(s, m))

# Shares -------------------------------------------------------------------------

def Laws.pct_le_100(part, whole):
  nat_min_le(100n, Nat.div(Nat.mul(part, 100n), whole))

def Laws.hit_le_100(u):
  Laws.pct_le_100(C.ca.read(u), C.ca.total(u))

# Adding counts --------------------------------------------------------------------

def Laws.add_zero_l(u):
  match u:
    case C.ca.U{s, r, m}:
      {==}

def Laws.add_zero_r(u):
  match u:
    case C.ca.U{s, r, m}:
      %nat_add_zero(s) : {C.ca.U{Nat.add(s, 0n), Nat.add(r, 0n), Nat.add(m, 0n)} == C.ca.U{_, r, m} : C.ca.U}
      %nat_add_zero(r) : {C.ca.U{Nat.add(s, 0n), Nat.add(r, 0n), Nat.add(m, 0n)} == C.ca.U{Nat.add(s, 0n), _, m} : C.ca.U}
      %nat_add_zero(m) : {C.ca.U{Nat.add(s, 0n), Nat.add(r, 0n), Nat.add(m, 0n)} == C.ca.U{Nat.add(s, 0n), Nat.add(r, 0n), _} : C.ca.U}
      {==}

def Laws.add_assoc(a, b, c):
  match a b c:
    case C.ca.U{s1, r1, m1} C.ca.U{s2, r2, m2} C.ca.U{s3, r3, m3}:
      %nat_add_assoc(s1, s2, s3) : {C.ca.U{Nat.add(Nat.add(s1, s2), s3), Nat.add(Nat.add(r1, r2), r3), Nat.add(Nat.add(m1, m2), m3)} == C.ca.U{_, Nat.add(r1, Nat.add(r2, r3)), Nat.add(m1, Nat.add(m2, m3))} : C.ca.U}
      %nat_add_assoc(r1, r2, r3) : {C.ca.U{Nat.add(Nat.add(s1, s2), s3), Nat.add(Nat.add(r1, r2), r3), Nat.add(Nat.add(m1, m2), m3)} == C.ca.U{Nat.add(Nat.add(s1, s2), s3), _, Nat.add(m1, Nat.add(m2, m3))} : C.ca.U}
      %nat_add_assoc(m1, m2, m3) : {C.ca.U{Nat.add(Nat.add(s1, s2), s3), Nat.add(Nat.add(r1, r2), r3), Nat.add(Nat.add(m1, m2), m3)} == C.ca.U{Nat.add(Nat.add(s1, s2), s3), Nat.add(Nat.add(r1, r2), r3), _} : C.ca.U}
      {==}

def Laws.add_comm(a, b):
  match a b:
    case C.ca.U{s1, r1, m1} C.ca.U{s2, r2, m2}:
      %nat_add_comm(s1, s2) : {C.ca.U{Nat.add(s1, s2), Nat.add(r1, r2), Nat.add(m1, m2)} == C.ca.U{_, Nat.add(r2, r1), Nat.add(m2, m1)} : C.ca.U}
      %nat_add_comm(r1, r2) : {C.ca.U{Nat.add(s1, s2), Nat.add(r1, r2), Nat.add(m1, m2)} == C.ca.U{Nat.add(s1, s2), _, Nat.add(m2, m1)} : C.ca.U}
      %nat_add_comm(m1, m2) : {C.ca.U{Nat.add(s1, s2), Nat.add(r1, r2), Nat.add(m1, m2)} == C.ca.U{Nat.add(s1, s2), Nat.add(r1, r2), _} : C.ca.U}
      {==}

def Laws.total_add(a, b):
  match a b:
    case C.ca.U{+s1, r1, +m1} C.ca.U{s2, r2, m2}:
      %nat_add_swap(r1, r2, Nat.add(s1, m1), Nat.add(s2, m2)) : {Nat.add(Nat.add(r1, r2), Nat.add(Nat.add(s1, s2), Nat.add(m1, m2))) == _ : Nat}
      %nat_add_swap(s1, s2, m1, m2) : {Nat.add(Nat.add(r1, r2), Nat.add(Nat.add(s1, s2), Nat.add(m1, m2))) == Nat.add(Nat.add(r1, r2), _) : Nat}
      {==}

# Adding sums ------------------------------------------------------------------------

# sums whose parts are equal are equal
law sum_cong:
  for -n1: Nat
  for -n2: Nat
  for -u1: C.ca.U
  for -u2: C.ca.U
  for -s1: Nat
  for -s2: Nat
  for -w1: Nat
  for -w2: Nat
  for -f1: C.ca.U
  for -f2: C.ca.U
  for en: {n1 == n2 : Nat}
  for eu: {u1 == u2 : C.ca.U}
  for es: {s1 == s2 : Nat}
  for ew: {w1 == w2 : Nat}
  for ef: {f1 == f2 : C.ca.U}
  {C.ca.Sum{n1, u1, s1, w1, f1} == C.ca.Sum{n2, u2, s2, w2, f2} : C.ca.Sum}

def sum_cong(n1, n2, u1, u2, s1, s2, w1, w2, f1, f2, en, eu, es, ew, ef):
  %en : {C.ca.Sum{n1, u1, s1, w1, f1} == C.ca.Sum{_, u2, s2, w2, f2} : C.ca.Sum}
  %eu : {C.ca.Sum{n1, u1, s1, w1, f1} == C.ca.Sum{n1, _, s2, w2, f2} : C.ca.Sum}
  %es : {C.ca.Sum{n1, u1, s1, w1, f1} == C.ca.Sum{n1, u1, _, w2, f2} : C.ca.Sum}
  %ew : {C.ca.Sum{n1, u1, s1, w1, f1} == C.ca.Sum{n1, u1, s1, _, f2} : C.ca.Sum}
  %ef : {C.ca.Sum{n1, u1, s1, w1, f1} == C.ca.Sum{n1, u1, s1, w1, _} : C.ca.Sum}
  {==}

def Laws.plus_none_l(s):
  match s:
    case C.ca.Sum{n, u, st, w, su}:
      sum_cong(n, n, C.ca.add(C.ca.zero(), u), u, st, st, w, w, C.ca.add(C.ca.zero(), su), su,
        {==}, Laws.add_zero_l(u), {==}, {==}, Laws.add_zero_l(su))

def Laws.plus_none_r(s):
  match s:
    case C.ca.Sum{n, u, st, w, su}:
      sum_cong(Nat.add(n, 0n), n, C.ca.add(u, C.ca.zero()), u, Nat.add(st, 0n), st, Nat.add(w, 0n), w, C.ca.add(su, C.ca.zero()), su,
        nat_add_zero(n), Laws.add_zero_r(u), nat_add_zero(st), nat_add_zero(w), Laws.add_zero_r(su))

def Laws.plus_assoc(a, b, c):
  match a b c:
    case C.ca.Sum{n1, u1, s1, w1, f1} C.ca.Sum{n2, u2, s2, w2, f2} C.ca.Sum{n3, u3, s3, w3, f3}:
      sum_cong(Nat.add(Nat.add(n1, n2), n3), Nat.add(n1, Nat.add(n2, n3)), C.ca.add(C.ca.add(u1, u2), u3), C.ca.add(u1, C.ca.add(u2, u3)),
        Nat.add(Nat.add(s1, s2), s3), Nat.add(s1, Nat.add(s2, s3)), Nat.add(Nat.add(w1, w2), w3), Nat.add(w1, Nat.add(w2, w3)),
        C.ca.add(C.ca.add(f1, f2), f3), C.ca.add(f1, C.ca.add(f2, f3)),
        nat_add_assoc(n1, n2, n3), Laws.add_assoc(u1, u2, u3), nat_add_assoc(s1, s2, s3), nat_add_assoc(w1, w2, w3), Laws.add_assoc(f1, f2, f3))

def Laws.plus_comm(a, b):
  match a b:
    case C.ca.Sum{n1, u1, s1, w1, f1} C.ca.Sum{n2, u2, s2, w2, f2}:
      sum_cong(Nat.add(n1, n2), Nat.add(n2, n1), C.ca.add(u1, u2), C.ca.add(u2, u1), Nat.add(s1, s2), Nat.add(s2, s1), Nat.add(w1, w2), Nat.add(w2, w1),
        C.ca.add(f1, f2), C.ca.add(f2, f1),
        nat_add_comm(n1, n2), Laws.add_comm(u1, u2), nat_add_comm(s1, s2), nat_add_comm(w1, w2), Laws.add_comm(f1, f2))

# the three kinds' sums whose parts are equal are equal
law tot_cong:
  for -c1: C.ca.Sum
  for -c2: C.ca.Sum
  for -s1: C.ca.Sum
  for -s2: C.ca.Sum
  for -a1: C.ca.Sum
  for -a2: C.ca.Sum
  for ec: {c1 == c2 : C.ca.Sum}
  for es: {s1 == s2 : C.ca.Sum}
  for ea: {a1 == a2 : C.ca.Sum}
  {C.ca.Tot{c1, s1, a1} == C.ca.Tot{c2, s2, a2} : C.ca.Tot}

def tot_cong(c1, c2, s1, s2, a1, a2, ec, es, ea):
  %ec : {C.ca.Tot{c1, s1, a1} == C.ca.Tot{_, s2, a2} : C.ca.Tot}
  %es : {C.ca.Tot{c1, s1, a1} == C.ca.Tot{c1, _, a2} : C.ca.Tot}
  %ea : {C.ca.Tot{c1, s1, a1} == C.ca.Tot{c1, s1, _} : C.ca.Tot}
  {==}

def Laws.tot_plus_assoc(a, b, c):
  match a b c:
    case C.ca.Tot{c1, s1, a1} C.ca.Tot{c2, s2, a2} C.ca.Tot{c3, s3, a3}:
      tot_cong(C.ca.plus(C.ca.plus(c1, c2), c3), C.ca.plus(c1, C.ca.plus(c2, c3)), C.ca.plus(C.ca.plus(s1, s2), s3), C.ca.plus(s1, C.ca.plus(s2, s3)),
        C.ca.plus(C.ca.plus(a1, a2), a3), C.ca.plus(a1, C.ca.plus(a2, a3)),
        Laws.plus_assoc(c1, c2, c3), Laws.plus_assoc(s1, s2, s3), Laws.plus_assoc(a1, a2, a3))

def Laws.tot_plus_comm(a, b):
  match a b:
    case C.ca.Tot{c1, s1, a1} C.ca.Tot{c2, s2, a2}:
      tot_cong(C.ca.plus(c1, c2), C.ca.plus(c2, c1), C.ca.plus(s1, s2), C.ca.plus(s2, s1), C.ca.plus(a1, a2), C.ca.plus(a2, a1),
        Laws.plus_comm(c1, c2), Laws.plus_comm(s1, s2), Laws.plus_comm(a1, a2))
