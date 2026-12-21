
import Base
import ./Cache.bend as C
import ./Tail.bend as Ta
import ./Print.bend as P
import ./Move.bend as Mv
import ./Peer.bend as Pe
import ./Compactor.bend as Cm

law attached_not_web:
  for sock: String
  for pane: String
  {Pe.pe.publish(Pe.pe.There{sock, pane}) == False{} : Bool}

law no_term_not_web:
  {Pe.pe.publish(Pe.pe.Away{}) == False{} : Bool}

law console_is_web:
  for pane: String
  {Pe.pe.publish(Pe.pe.Here{pane}) == True{} : Bool}

law tmux_destination:
  {Pe.pe.attached(["TMUX_PANE=%10", "TMUX=/run/tmux-a,42,6"]) == Pe.pe.There{"/run/tmux-a", "%10"} : Pe.pe.Term}

law pane_alone_not_enough:
  {Pe.pe.attached(["TMUX_PANE=%0"]) == Pe.pe.Away{} : Pe.pe.Term}

law peer_round_trip:
  for +f: Pe.pe.Frame
  {Pe.pe.read(Pe.pe.write(f)) == f : Pe.pe.Frame}

law peer_own:
  for +id: Nat
  for +t: String
  {Pe.pe.mine(id, Pe.pe.Held{id, t}) == Some{t} : Maybe<&2, String>}

law peer_other:
  for +id: Nat
  for +other: Nat
  for t: String
  for diff: {Nat.is_eq(id, other) == False{} : Bool}
  {Pe.pe.mine(id, Pe.pe.Held{other, t}) == None{} : Maybe<&2, String>}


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

# A live API turn is an ordered sequence. Preserve its first request,
# sum tokens (not percentages), and never report a partial hit rate.
law meter_left:
  for t: C.ca.Meter
  {C.ca.follow(C.ca.Empty{}, t) == t : C.ca.Meter}

law meter_right:
  for t: C.ca.Meter
  {C.ca.follow(t, C.ca.Empty{}) == t : C.ca.Meter}

law meter_gap:
  for a: C.ca.Meter
  for b: C.ca.Meter
  {C.ca.follow(C.ca.follow(a, C.ca.Gap{}), b) == C.ca.Gap{} : C.ca.Meter}

law meter_assoc:
  for a: C.ca.Meter
  for b: C.ca.Meter
  for c: C.ca.Meter
  {C.ca.follow(C.ca.follow(a, b), c) == C.ca.follow(a, C.ca.follow(b, c)) : C.ca.Meter}

law meter_pair:
  for +a: C.ca.U
  for +b: C.ca.U
  for x: Nat
  for y: Nat
  {C.ca.follow(C.ca.sample(a, x), C.ca.sample(b, y)) == C.ca.Measured{a, C.ca.add(a, b), Nat.add(x, y)} : C.ca.Meter}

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

# An agent's log read from its end (Tail.bend) ---------------------------------
#
# A switch to an agent's tab reads the log's last bytes (the tail) and shows
# their whole lines; the rest is read in the background, the log's lines
# but as many as the tail's, and goes before them. What they say, in words:
#
# - the tail starts inside the log and ends where the log did, never more
#   than `most` bytes however long the log is; a log no longer is read whole;
# - a text's lines, cut right after a newline, are the lines before the cut
#   and then those after it;
# - the tail's lines are those after its first newline, however its first
#   line was cut (mid-character too: the bytes read as U+FFFD are no
#   newline);
# - so the rest's lines, then the tail's, are the whole log's: nothing lost,
#   nothing twice (and with a tail that is the whole log, or that holds no
#   whole line, too).

# the tail starts inside the log
law tail_from_le:
  for +size: Nat
  for +most: Nat
  {Nat.is_le(Ta.ta.from(size, most), size) == True{} : Bool}

# and ends where the log did: what is before it, and it, are the log
law tail_from_size:
  for size: Nat
  for most: Nat
  {Nat.add(Ta.ta.from(size, most), Ta.ta.size(size, most)) == size : Nat}

# a switch reads never more than most bytes, however long the log
law tail_size_le:
  for size: Nat
  for most: Nat
  {Nat.is_le(Ta.ta.size(size, most), most) == True{} : Bool}

# a log no longer than that is read whole: the tail starts it
law tail_short_whole:
  for n: Nat
  for -k: Nat
  {Ta.ta.from(n, Nat.add(n, k)) == 0n : Nat}

# a text's lines, cut right after a newline: those before, then those after
law lines_cut:
  for a: String
  for +b: String
  {String.lines(String.append(a, String.append("\n", b))) == List.append(&2, String, String.lines(a), String.lines(b)) : List<&2, String>}

# the tail's lines are those after its first newline (q: the line it cut)
law tail_lines:
  for +q: String
  for +b: String
  for e: {String.lines(q) == [q] : List<&2, String>}
  {Ta.ta.lines(False{}, String.append(q, String.append("\n", b))) == String.lines(b) : List<&2, String>}

# the rest of xs then ys, as many lines left out as ys has, is xs
law rest_app:
  for +xs: List<&2, String>
  for +ys: List<&2, String>
  {Ta.ta.rest(List.append(&2, String, xs, ys), List.length(&2, String, ys)) == xs : List<&2, String>}

# the rest's lines, then the tail's, are the whole log's: the whole is p,
# then the line the tail cut (q, as the log has it), then the tail's lines
# (b); the tail read it as q2, one line however it was cut
law rest_tail:
  for +p: String
  for +q: String
  for +q2: String
  for +b: String
  for e: {String.lines(q2) == [q2] : List<&2, String>}
  {List.append(&2, String,
    Ta.ta.rest(String.lines(String.append(p, String.append(q, String.append("\n", b)))), List.length(&2, String, Ta.ta.lines(False{}, String.append(q2, String.append("\n", b))))),
    Ta.ta.lines(False{}, String.append(q2, String.append("\n", b))))
    == String.lines(String.append(p, String.append(q, String.append("\n", b)))) : List<&2, String>}

# a tail that is the whole log (it starts it) leaves no rest
law rest_whole:
  for +t: String
  {List.append(&2, String, Ta.ta.rest(String.lines(t), List.length(&2, String, Ta.ta.lines(True{}, t))), Ta.ta.lines(True{}, t)) == String.lines(t) : List<&2, String>}

# a tail of one line, cut (no whole line in it), leaves all to the rest
law rest_one:
  for +p: String
  for +q2: String
  for e: {String.lines(q2) == [q2] : List<&2, String>}
  {List.append(&2, String, Ta.ta.rest(String.lines(p), List.length(&2, String, Ta.ta.lines(False{}, q2))), Ta.ta.lines(False{}, q2)) == String.lines(p) : List<&2, String>}

# One prompt on agy (Print.bend). A result is Some on success and None on
# failure. Only one success on a clean exit may reach stdout.

law print_exit:
  for rs: List<&2, Maybe<&2, String>>
  {P.op.answer(False{}, rs) == None{} : Maybe<&2, String>}

law print_single:
  for +r: Maybe<&2, String>
  {P.op.answer(True{}, [r]) == r : Maybe<&2, String>}

law print_many:
  for exit: Bool
  for x: Maybe<&2, String>
  for y: Maybe<&2, String>
  for rs: List<&2, Maybe<&2, String>>
  {P.op.answer(exit, x <> y <> rs) == None{} : Maybe<&2, String>}

law print_empty:
  for exit: Bool
  {P.op.answer(exit, []) == None{} : Maybe<&2, String>}

# A move changes only a selected reply. Unselected records, including
# summaries, survive literally. A selected record without a new size
# must block the swap, never masquerade as a successful rewrite.
law move_other:
  for +line: String
  for n: Nat
  for src: String
  for dst: String
  {Mv.mv.root.on(False{}, line, n, src, dst) == Mv.mv.Line{line, 0} : Mv.mv.Line}

law move_summary:
  for +line: String
  for src: String
  for dst: String
  {Mv.mv.node.on(False{}, line, src, dst) == Mv.mv.Line{line, 0} : Mv.mv.Line}

law move_other_tag:
  for digits: String
  for tail: String
  for +line: String
  for src: String
  for dst: String
  {Mv.mv.node.fin(False{}, digits, tail, line, src, dst) == Mv.mv.Line{line, 0} : Mv.mv.Line}

law move_unsized:
  for +line: String
  {Mv.mv.line.of(line, None{}) == Mv.mv.Line{line, 2} : Mv.mv.Line}

law move_sized:
  for line: String
  for +next: String
  {Mv.mv.line.of(line, Some{next}) == Mv.mv.Line{next, 1} : Mv.mv.Line}

# Compactor routing and precedence (Compactor.bend).
# A live /compactor choice overrides both MUGEN_COMPACTOR and chat-vendor auto;
# /compactor auto restores vendor defaults (never gemini-4-hydrogen);
# gemini-api: models always route to wire 3 (direct Gemini REST API), never agy.

law compactor_set_wins:
  for +p: Cm.cm.Pick
  for env: Maybe<&2, Cm.cm.Pick>
  for w: Nat
  {Cm.cm.resolve(Cm.cm.Set{p}, env, w) == p : Cm.cm.Pick}

law compactor_auto_wins:
  for env: Maybe<&2, Cm.cm.Pick>
  for +w: Nat
  {Cm.cm.resolve(Cm.cm.Auto{}, env, w) == Cm.cm.auto(w) : Cm.cm.Pick}

law compactor_unset_env:
  for +e: Cm.cm.Pick
  for w: Nat
  {Cm.cm.resolve(Cm.cm.Unset{}, Some{e}, w) == e : Cm.cm.Pick}

law compactor_unset_default:
  for +w: Nat
  {Cm.cm.resolve(Cm.cm.Unset{}, None{}, w) == Cm.cm.auto(w) : Cm.cm.Pick}

law compactor_gapi_prefix:
  for +s: String
  {Cm.cm.is.gapi(String.append("gemini-api:", s)) == True{} : Bool}

law compactor_gapi_strip:
  for +s: String
  {Cm.cm.gapi.id(String.append("gemini-api:", s)) == s : String}

law compactor_gapi_wire:
  for +s: String
  {Cm.cm.wire(String.append("gemini-api:", s)) == 3n : Nat}

law compactor_gapi_not_agy:
  for +s: String
  {Cm.cm.is.agy(String.append("gemini-api:", s)) == False{} : Bool}

law compactor_auto_not_hydrogen:
  for +w: Nat
  {String.eq(Cm.cm.pick.model(Cm.cm.auto(w)), "gemini-4-hydrogen") == False{} : Bool}

# Relay is an opt-in, finite route. Neither a normal reply, an ambiguous
# HTTP 429 nor an old request may move the owner across providers.
law relay_disabled:
  for w: Nat
  for hit: Bool
  {Cm.cm.next(False{}, w, hit) == None{} : Maybe<&2, String>}

law relay_no_limit:
  for w: Nat
  {Cm.cm.next(True{}, w, False{}) == None{} : Maybe<&2, String>}

law relay_openai:
  {Cm.cm.next(True{}, 2n, True{}) == Some{"gemini-4-neon"} : Maybe<&2, String>}

law relay_gemini:
  {Cm.cm.next(True{}, 1n, True{}) == Some{"opus-5.5"} : Maybe<&2, String>}

law relay_terminal:
  {Cm.cm.next(True{}, 0n, True{}) == None{} : Maybe<&2, String>}

law relay_busy:
  {Cm.cm.quota("HTTP 429: server busy") == False{} : Bool}

law relay_codex_limit:
  {Cm.cm.quota("You've hit your usage limit.") == True{} : Bool}

law relay_agy_limit:
  {Cm.cm.quota("QUOTA_EXHAUSTED") == True{} : Bool}

law compactor_named_low:
  for label: String
  {Cm.cm.default.effort(label) == "low" : String}

law compactor_auto_low:
  for w: Nat
  {Cm.cm.pick.effort(Cm.cm.auto(w)) == "low" : String}

law compactor_auto_claude:
  {Cm.cm.auto(0n) == Cm.cm.Pick{"haiku-5.5", "low", "slow"} : Cm.cm.Pick}

law compactor_auto_openai:
  {Cm.cm.auto(2n) == Cm.cm.Pick{"gpt-6-luna", "low", "slow"} : Cm.cm.Pick}

law compactor_auto_gemini_flash:
  {Cm.cm.auto(1n) == Cm.cm.Pick{"gemini-3.1-flash-lite", "low", "slow"} : Cm.cm.Pick}

law compactor_paid_gemini:
  for chat: String
  {Cm.cm.effective(False{}, 1n, Cm.cm.Paid{}, chat, Cm.cm.auto(1n)) == Cm.cm.auto(1n) : Cm.cm.Pick}

law compactor_agy_flash:
  for chat: String
  {Cm.cm.effective(False{}, 1n, Cm.cm.AgyFlash{}, chat, Cm.cm.auto(1n)) == Cm.cm.Pick{"gemini-3.8-flash", "low", "slow"} : Cm.cm.Pick}

law compactor_unavailable:
  for +chat: String
  {Cm.cm.effective(False{}, 1n, Cm.cm.Chat{}, chat, Cm.cm.auto(1n)) == Cm.cm.Pick{chat, "low", "slow"} : Cm.cm.Pick}

law compactor_pin_never_falls_back:
  for w: Nat
  for a: Cm.cm.Access
  for chat: String
  for +p: Cm.cm.Pick
  {Cm.cm.effective(True{}, w, a, chat, p) == p : Cm.cm.Pick}

law compactor_ignore_retired:
  for +line: Maybe<&2, String>
  {Cm.cm.accept(False{}, line) == None{} : Maybe<&2, Maybe<&2, String>>}

law compactor_changed_model_diff:
  for ma: String
  for ea: String
  for sa: String
  for mb: String
  for eb: String
  for sb: String
  for diff: {String.eq(ma, mb) == False{} : Bool}
  {Cm.cm.changed(Cm.cm.Pick{ma, ea, sa}, Cm.cm.Pick{mb, eb, sb}) == True{} : Bool}

law compactor_changed_effort_diff:
  for ma: String
  for ea: String
  for sa: String
  for mb: String
  for eb: String
  for sb: String
  for diff: {String.eq(ea, eb) == False{} : Bool}
  {Cm.cm.changed(Cm.cm.Pick{ma, ea, sa}, Cm.cm.Pick{mb, eb, sb}) == True{} : Bool}

law compactor_changed_same:
  for ma: String
  for ea: String
  for sa: String
  for mb: String
  for eb: String
  for sb: String
  for em: {String.eq(ma, mb) == True{} : Bool}
  for ee: {String.eq(ea, eb) == True{} : Bool}
  for es: {String.eq(sa, sb) == True{} : Bool}
  {Cm.cm.changed(Cm.cm.Pick{ma, ea, sa}, Cm.cm.Pick{mb, eb, sb}) == False{} : Bool}
