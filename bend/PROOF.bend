
import Base
import ./Cache.bend as C
import ./Tail.bend as Ta
import ./Print.bend as P
import ./Move.bend as Mv
import ./Peer.bend as Pe
import ./Compactor.bend as Cm
import ./LAWS.bend as Laws

def Laws.attached_not_web(sock, pane): {==}
def Laws.no_term_not_web(): {==}
def Laws.console_is_web(pane): {==}
def Laws.tmux_destination(): {==}
def Laws.pane_alone_not_enough(): {==}

def Laws.peer_round_trip(f):
  match f:
    case Pe.pe.More{t}: {==}
    case Pe.pe.Last{t}: {==}
    case Pe.pe.Bad{}: {==}

def Laws.peer_own(id, t):
  match id:
    case 0n: {==}
    case 1n+p: Laws.peer_own(p, t)

def Laws.peer_other(id, other, t, diff):
  %Equal.sym(Bool, Nat.is_eq(id, other), False{}, diff) : {Bool.pick(Maybe<&2, String>, _, Some{t}, None{}) == None{} : Maybe<&2, String>}
  {==}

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

def Laws.meter_left(t):
  {==}

def Laws.meter_right(t):
  match t:
    case C.ca.Empty{}: {==}
    case C.ca.Gap{}: {==}
    case C.ca.Measured{f, s, o}: {==}

def Laws.meter_gap(a, b):
  match a:
    case C.ca.Empty{}: {==}
    case C.ca.Gap{}: {==}
    case C.ca.Measured{f, s, o}: {==}

def Laws.meter_assoc(a, b, c):
  match a b c:
    case C.ca.Empty{} y z: {==}
    case C.ca.Gap{} y z: {==}
    case C.ca.Measured{f, i, x} C.ca.Empty{} z: {==}
    case C.ca.Measured{f, i, x} C.ca.Gap{} z: {==}
    case C.ca.Measured{f, i, x} C.ca.Measured{g, j, y} C.ca.Empty{}: {==}
    case C.ca.Measured{f, i, x} C.ca.Measured{g, j, y} C.ca.Gap{}: {==}
    case C.ca.Measured{f, i, x} C.ca.Measured{g, j, y} C.ca.Measured{h, k, z}:
      %Laws.add_assoc(i, j, k) : {C.ca.Measured{f, C.ca.add(C.ca.add(i, j), k), Nat.add(Nat.add(x, y), z)} == C.ca.Measured{f, _, Nat.add(x, Nat.add(y, z))} : C.ca.Meter}
      %nat_add_assoc(x, y, z) : {C.ca.Measured{f, C.ca.add(C.ca.add(i, j), k), Nat.add(Nat.add(x, y), z)} == C.ca.Measured{f, C.ca.add(C.ca.add(i, j), k), _} : C.ca.Meter}
      {==}

def Laws.meter_pair(a, b, x, y):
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

# An agent's log read from its end (Tail.bend) ---------------------------------

# Numbers

law nat_sub_zero:
  for x: Nat
  {Nat.sub(x, 0n) == x : Nat}

def nat_sub_zero(x):
  match x:
    case 0n:
      {==}
    case 1n+p:
      {==}

law nat_sub_self:
  for x: Nat
  {Nat.sub(x, x) == 0n : Nat}

def nat_sub_self(x):
  match x:
    case 0n:
      {==}
    case 1n+p:
      nat_sub_self(p)

# (a + b) - b is a
law nat_add_sub:
  for +a: Nat
  for b: Nat
  {Nat.sub(Nat.add(a, b), b) == a : Nat}

def nat_add_sub(a, b):
  match b:
    case 0n:
      %nat_add_zero(a) : {Nat.sub(Nat.add(a, 0n), 0n) == _ : Nat}
      nat_sub_zero(Nat.add(a, 0n))
    case 1n+bp:
      %Equal.sym(Nat, Nat.add(a, 1n+bp), 1n+Nat.add(a, bp), nat_add_succ(a, bp)) : {Nat.sub(_, 1n+bp) == a : Nat}
      nat_add_sub(a, bp)

# Lists of lines

law ls_app_nil:
  for xs: List<&2, String>
  {List.append(&2, String, xs, []) == xs : List<&2, String>}

def ls_app_nil(xs):
  match xs:
    case Nil{}:
      {==}
    case h <> t:
      %ls_app_nil(t) : {h <> List.append(&2, String, t, []) == h <> _ : List<&2, String>}
      {==}

law ls_len_app:
  for xs: List<&2, String>
  for +ys: List<&2, String>
  {List.length(&2, String, List.append(&2, String, xs, ys)) == Nat.add(List.length(&2, String, xs), List.length(&2, String, ys)) : Nat}

def ls_len_app(xs, ys):
  match xs:
    case Nil{}:
      {==}
    case h <> t:
      %ls_len_app(t, ys) : {1n+List.length(&2, String, List.append(&2, String, t, ys)) == 1n+_ : Nat}
      {==}

law ls_take_zero:
  for xs: List<&2, String>
  {List.take(&2, String, xs, 0n) == [] : List<&2, String>}

def ls_take_zero(xs):
  match xs:
    case Nil{}:
      {==}
    case h <> t:
      {==}

law ls_take_len:
  for xs: List<&2, String>
  {List.take(&2, String, xs, List.length(&2, String, xs)) == xs : List<&2, String>}

def ls_take_len(xs):
  match xs:
    case Nil{}:
      {==}
    case h <> t:
      %ls_take_len(t) : {h <> List.take(&2, String, t, List.length(&2, String, t)) == h <> _ : List<&2, String>}
      {==}

law ls_take_app:
  for xs: List<&2, String>
  for +ys: List<&2, String>
  {List.take(&2, String, List.append(&2, String, xs, ys), List.length(&2, String, xs)) == xs : List<&2, String>}

def ls_take_app(xs, ys):
  match xs:
    case Nil{}:
      ls_take_zero(ys)
    case h <> t:
      %ls_take_app(t, ys) : {h <> List.take(&2, String, List.append(&2, String, t, ys), List.length(&2, String, t)) == h <> _ : List<&2, String>}
      {==}

# Strings and their lines (Base's String.split, as String.lines cuts)

law str_assoc:
  for a: String
  for +b: String
  for +c: String
  {String.append(String.append(a, b), c) == String.append(a, String.append(b, c)) : String}

def str_assoc(a, b, c):
  match a:
    case SNil{}:
      {==}
    case SCon{h, t}:
      %str_assoc(t, b, c) : {SCon{h, String.append(String.append(t, b), c)} == SCon{h, _} : String}
      {==}

# a character more on lines that are some: on their first, or a line before
# them (a newline), whatever lines come after
law fin_cons:
  for -h: Char
  for -x: String
  for -xs: List<&2, String>
  for -ys: List<&2, String>
  for cut: Bool
  {String.split.fin(h, List.append(&2, String, x <> xs, ys), cut) == List.append(&2, String, String.split.fin(h, x <> xs, cut), ys) : List<&2, String>}

def fin_cons(h, x, xs, ys, cut):
  match cut:
    case True{}:
      {==}
    case False{}:
      {==}

# String.split.fin always answers some lines
law fin_fin:
  for -h: Char
  for h2: Char
  for cut2: Bool
  for r2: List<&2, String>
  for +ys: List<&2, String>
  for +cut: Bool
  {String.split.fin(h, List.append(&2, String, String.split.fin(h2, r2, cut2), ys), cut) == List.append(&2, String, String.split.fin(h, String.split.fin(h2, r2, cut2), cut), ys) : List<&2, String>}

def fin_fin(h, h2, cut2, r2, ys, cut):
  match cut2 r2:
    case True{} r:
      fin_cons(h, SNil{}, r, ys, cut)
    case False{} Nil{}:
      fin_cons(h, SCon{h2, SNil{}}, [], ys, cut)
    case False{} x <> xs:
      fin_cons(h, SCon{h2, x}, xs, ys, cut)

# and so do a text's lines
law fin_lines:
  for -h: Char
  for t: String
  for +ys: List<&2, String>
  for +cut: Bool
  {String.split.fin(h, List.append(&2, String, String.lines(t), ys), cut) == List.append(&2, String, String.split.fin(h, String.lines(t), cut), ys) : List<&2, String>}

def fin_lines(h, t, ys, cut):
  match t:
    case SNil{}:
      fin_cons(h, SNil{}, [], ys, cut)
    case SCon{+h2, t2}:
      fin_fin(h, h2, Char.is_eq(h2, '\n'), String.split(t2, '\n'), ys, cut)

# The laws

def Laws.tail_from_size(size, most):
  match size most:
    case 0n m:
      {==}
    case 1n+sp 0n:
      %nat_add_zero(sp) : {1n+Nat.add(sp, 0n) == 1n+_ : Nat}
      {==}
    case 1n+(+sp) 1n+(+mp):
      %Equal.sym(Nat, Nat.add(Nat.sub(sp, mp), 1n+Nat.min(sp, mp)), 1n+Nat.add(Nat.sub(sp, mp), Nat.min(sp, mp)), nat_add_succ(Nat.sub(sp, mp), Nat.min(sp, mp))) : {_ == 1n+sp : Nat}
      %Laws.tail_from_size(sp, mp) : {1n+Nat.add(Nat.sub(sp, mp), Nat.min(sp, mp)) == 1n+_ : Nat}
      {==}

def Laws.tail_from_le(size, most):
  %Laws.tail_from_size(size, most) : {Nat.is_le(Ta.ta.from(size, most), _) == True{} : Bool}
  nat_le_add(Ta.ta.from(size, most), Ta.ta.size(size, most))

def Laws.tail_size_le(size, most):
  match size most:
    case 0n 0n:
      {==}
    case 0n 1n+mp:
      {==}
    case 1n+sp 0n:
      {==}
    case 1n+sp 1n+mp:
      Laws.tail_size_le(sp, mp)

def Laws.tail_short_whole(n, k):
  match n:
    case 0n:
      {==}
    case 1n+p:
      Laws.tail_short_whole(p, k)

def Laws.lines_cut(a, b):
  match a:
    case SNil{}:
      {==}
    case SCon{+h, +t}:
      %fin_lines(h, t, String.lines(b), Char.is_eq(h, '\n')) : {String.split.fin(h, String.lines(String.append(t, String.append("\n", b))), Char.is_eq(h, '\n')) == _ : List<&2, String>}
      %Laws.lines_cut(t, b) : {String.split.fin(h, String.lines(String.append(t, String.append("\n", b))), Char.is_eq(h, '\n')) == String.split.fin(h, _, Char.is_eq(h, '\n')) : List<&2, String>}
      {==}

# p, then q, then a newline: the lines of p and q together, then those after
law lines_cut3:
  for +p: String
  for +q: String
  for +b: String
  {String.lines(String.append(p, String.append(q, String.append("\n", b)))) == List.append(&2, String, String.lines(String.append(p, q)), String.lines(b)) : List<&2, String>}

def lines_cut3(p, q, b):
  %str_assoc(p, q, String.append("\n", b)) : {String.lines(_) == List.append(&2, String, String.lines(String.append(p, q)), String.lines(b)) : List<&2, String>}
  Laws.lines_cut(String.append(p, q), b)

def Laws.tail_lines(q, b, e):
  %Equal.sym(List<&2, String>, String.lines(String.append(q, String.append("\n", b))), List.append(&2, String, String.lines(q), String.lines(b)), Laws.lines_cut(q, b)) : {List.tail(&2, String, _) == String.lines(b) : List<&2, String>}
  %Equal.sym(List<&2, String>, String.lines(q), [q], e) : {List.tail(&2, String, List.append(&2, String, _, String.lines(b))) == String.lines(b) : List<&2, String>}
  {==}

def Laws.rest_app(xs, ys):
  %Equal.sym(Nat, List.length(&2, String, List.append(&2, String, xs, ys)), Nat.add(List.length(&2, String, xs), List.length(&2, String, ys)), ls_len_app(xs, ys)) : {List.take(&2, String, List.append(&2, String, xs, ys), Nat.sub(_, List.length(&2, String, ys))) == xs : List<&2, String>}
  %Equal.sym(Nat, Nat.sub(Nat.add(List.length(&2, String, xs), List.length(&2, String, ys)), List.length(&2, String, ys)), List.length(&2, String, xs), nat_add_sub(List.length(&2, String, xs), List.length(&2, String, ys))) : {List.take(&2, String, List.append(&2, String, xs, ys), _) == xs : List<&2, String>}
  ls_take_app(xs, ys)

def Laws.rest_tail(p, q, q2, b, e):
  %Equal.sym(List<&2, String>, Ta.ta.lines(False{}, String.append(q2, String.append("\n", b))), String.lines(b), Laws.tail_lines(q2, b, e)) : {List.append(&2, String, Ta.ta.rest(String.lines(String.append(p, String.append(q, String.append("\n", b)))), List.length(&2, String, _)), _) == String.lines(String.append(p, String.append(q, String.append("\n", b)))) : List<&2, String>}
  %Equal.sym(List<&2, String>, String.lines(String.append(p, String.append(q, String.append("\n", b)))), List.append(&2, String, String.lines(String.append(p, q)), String.lines(b)), lines_cut3(p, q, b)) : {List.append(&2, String, Ta.ta.rest(_, List.length(&2, String, String.lines(b))), String.lines(b)) == _ : List<&2, String>}
  %Equal.sym(List<&2, String>, Ta.ta.rest(List.append(&2, String, String.lines(String.append(p, q)), String.lines(b)), List.length(&2, String, String.lines(b))), String.lines(String.append(p, q)), Laws.rest_app(String.lines(String.append(p, q)), String.lines(b))) : {List.append(&2, String, _, String.lines(b)) == List.append(&2, String, String.lines(String.append(p, q)), String.lines(b)) : List<&2, String>}
  {==}

def Laws.rest_whole(t):
  %Equal.sym(Nat, Nat.sub(List.length(&2, String, String.lines(t)), List.length(&2, String, String.lines(t))), 0n, nat_sub_self(List.length(&2, String, String.lines(t)))) : {List.append(&2, String, List.take(&2, String, String.lines(t), _), String.lines(t)) == String.lines(t) : List<&2, String>}
  %Equal.sym(List<&2, String>, List.take(&2, String, String.lines(t), 0n), [], ls_take_zero(String.lines(t))) : {List.append(&2, String, _, String.lines(t)) == String.lines(t) : List<&2, String>}
  {==}

def Laws.rest_one(p, q2, e):
  %Equal.sym(List<&2, String>, String.lines(q2), [q2], e) : {List.append(&2, String, Ta.ta.rest(String.lines(p), List.length(&2, String, List.tail(&2, String, _))), List.tail(&2, String, _)) == String.lines(p) : List<&2, String>}
  %Equal.sym(Nat, Nat.sub(List.length(&2, String, String.lines(p)), 0n), List.length(&2, String, String.lines(p)), nat_sub_zero(List.length(&2, String, String.lines(p)))) : {List.append(&2, String, List.take(&2, String, String.lines(p), _), []) == String.lines(p) : List<&2, String>}
  %Equal.sym(List<&2, String>, List.take(&2, String, String.lines(p), List.length(&2, String, String.lines(p))), String.lines(p), ls_take_len(String.lines(p))) : {List.append(&2, String, _, []) == String.lines(p) : List<&2, String>}
  ls_app_nil(String.lines(p))

def Laws.move_other(line, n, src, dst):
  {==}

def Laws.move_summary(line, src, dst):
  {==}

def Laws.move_other_tag(digits, tail, line, src, dst):
  {==}

def Laws.move_unsized(line):
  {==}

def Laws.move_sized(line, next):
  {==}

def Laws.print_exit(rs):
  {==}

def Laws.print_single(r):
  {==}

def Laws.print_many(exit, x, y, rs):
  match exit:
    case True{}:
      {==}
    case False{}:
      {==}

def Laws.print_empty(exit):
  match exit:
    case True{}:
      {==}
    case False{}:
      {==}

def Laws.compactor_set_wins(p, env, w):
  {==}

def Laws.compactor_auto_wins(env, w):
  {==}

def Laws.compactor_unset_env(e, w):
  {==}

def Laws.compactor_unset_default(w):
  {==}

def Laws.compactor_gapi_prefix(s):
  {==}

def Laws.compactor_gapi_strip(s):
  match s:
    case SNil{}:
      {==}
    case SCon{c, t}:
      {==}

def Laws.compactor_gapi_wire(s):
  {==}

def Laws.compactor_gapi_not_agy(s):
  match s:
    case SNil{}:
      {==}
    case SCon{c, t}:
      {==}

def Laws.compactor_auto_not_hydrogen(w):
  match w:
    case 0n:
      {==}
    case 1n:
      {==}
    case 2n:
      {==}
    case 3n:
      {==}
    case 4n+k:
      {==}

def Laws.relay_disabled(w, hit): {==}
def Laws.relay_no_limit(w): {==}
def Laws.relay_openai(): {==}
def Laws.relay_gemini(): {==}
def Laws.relay_terminal(): {==}
def Laws.relay_busy(): {==}
def Laws.relay_codex_limit(): {==}
def Laws.relay_agy_limit(): {==}

def Laws.compactor_named_low(label): {==}

def Laws.compactor_auto_low(w):
  match w:
    case 0n:
      {==}
    case 1n:
      {==}
    case 2n:
      {==}
    case 3n:
      {==}
    case 4n+k:
      {==}

def Laws.compactor_auto_claude():
  {==}

def Laws.compactor_auto_openai():
  {==}

def Laws.compactor_auto_gemini_flash():
  {==}

def Laws.compactor_paid_gemini(chat):
  {==}

def Laws.compactor_agy_flash(chat):
  {==}

def Laws.compactor_unavailable(chat):
  {==}

def Laws.compactor_pin_never_falls_back(w, a, chat, p):
  {==}

def Laws.compactor_ignore_retired(line):
  {==}

def Laws.compactor_changed_model_diff(ma, ea, sa, mb, eb, sb, diff):
  %Equal.sym(Bool, String.eq(ma, mb), False{}, diff) : {Bool.not(Bool.and(_, Bool.and(String.eq(ea, eb), String.eq(sa, sb)))) == True{} : Bool}
  {==}

law bool_and_false_r:
  for b: Bool
  {Bool.and(b, False{}) == False{} : Bool}

def bool_and_false_r(b):
  match b:
    case True{}:
      {==}
    case False{}:
      {==}

def Laws.compactor_changed_effort_diff(ma, ea, sa, mb, eb, sb, diff):
  %Equal.sym(Bool, String.eq(ea, eb), False{}, diff) : {Bool.not(Bool.and(String.eq(ma, mb), Bool.and(_, String.eq(sa, sb)))) == True{} : Bool}
  %Equal.sym(Bool, Bool.and(String.eq(ma, mb), False{}), False{}, bool_and_false_r(String.eq(ma, mb))) : {Bool.not(_) == True{} : Bool}
  {==}

def Laws.compactor_changed_same(ma, ea, sa, mb, eb, sb, em, ee, es):
  %Equal.sym(Bool, String.eq(ma, mb), True{}, em) : {Bool.not(Bool.and(_, Bool.and(String.eq(ea, eb), String.eq(sa, sb)))) == False{} : Bool}
  %Equal.sym(Bool, String.eq(ea, eb), True{}, ee) : {Bool.not(Bool.and(True{}, Bool.and(_, String.eq(sa, sb)))) == False{} : Bool}
  %Equal.sym(Bool, String.eq(sa, sb), True{}, es) : {Bool.not(Bool.and(True{}, Bool.and(True{}, _))) == False{} : Bool}
  {==}
