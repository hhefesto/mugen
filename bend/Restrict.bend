
import Base
import ./Text.bend as T
import ./Json.bend as J

# Restrict: where a model's answer was restricted by its vendor or by the
# model, read from what each vendor's API (or CLI) says of it, pure (the
# user, 12-22: "I want mugen and mugen-app to explicitly show where
# anthropic or any model is restricting a response"). A restriction is
# its kind, the vendor and model, the vendor's own code for it (a refusal's
# category, a finish or block reason), the vendor's own words for it (an
# explanation, a block message, Claude Code's notice), its request's id,
# and where in the chat it came (the hub says: mugen's turn, an agent's
# call, a summary, a goal check). The kinds:
#
#   refusal  the model declined (Anthropic stop_reason "refusal" with its
#            stop_details; OpenAI's refusal field or refusal part)
#   blocked  a safety filter of the vendor's blocked the prompt or the
#            answer (Gemini's SAFETY, RECITATION, PROHIBITED_CONTENT,
#            BLOCKLIST, SPII, IMAGE_*, promptFeedback.blockReason; OpenAI's
#            content_filter and content_policy_violation; Anthropic's
#            "Output blocked by content filtering policy")
#   stopped  safeguards stopped an answer midway, and the CLI went on
#            (Claude Code's notice "... safeguards stopped the response
#            above · continuing once with that noted")
#   length   cut off by length (max_tokens, MAX_TOKENS, finish_reason
#            length, max_output_tokens): no refusal, shown apart
#
# Only signals the vendor sets are read: a refusal written as plain text
# (an answer that says "I can't help with that") has none, so it is not
# guessed at. Nothing of a model's thinking is read: of a message's blocks
# only a synthetic message's text (Claude Code's own) is, never a thinking,
# redacted_thinking or reasoning block or item.
#
# The chat (its view, which every later call reads) gets the line (rx.line):
# the kind, the vendor and model, where, the code, the request; never the
# vendor's words, which name what triggered it and would be read again in
# every later request (12-16: Claude Code's refusal text, kept in the chat,
# went on in every request's view). Those go to docs/restricted.jsonl
# (the hub, Hub.bend hb.rx), which mugen-app reads to show them in place.
#
# Every def is prefixed `rx.` (a program's defs share one namespace).

type rx.R is Data:
  rx.R{kind: String, vendor: String, model: String, code: String, reason: String, request: String, place: String}

def rx.kind(r: rx.R) -> String:
  match r:
    case rx.R{k, v, m, c, w, q, h}:
      k

def rx.vendor(r: rx.R) -> String:
  match r:
    case rx.R{k, v, m, c, w, q, h}:
      v

def rx.model(r: rx.R) -> String:
  match r:
    case rx.R{k, v, m, c, w, q, h}:
      m

def rx.code(r: rx.R) -> String:
  match r:
    case rx.R{k, v, m, c, w, q, h}:
      c

def rx.reason(r: rx.R) -> String:
  match r:
    case rx.R{k, v, m, c, w, q, h}:
      w

def rx.request(r: rx.R) -> String:
  match r:
    case rx.R{k, v, m, c, w, q, h}:
      q

def rx.place(r: rx.R) -> String:
  match r:
    case rx.R{k, v, m, c, w, q, h}:
      h

def rx.with.place(r: rx.R, +h: String) -> rx.R:
  match r:
    case rx.R{k, v, m, c, w, q, x}:
      rx.R{k, v, m, c, w, q, h}

# the model, if the restriction names none
def rx.with.model(r: rx.R, +id: String) -> rx.R:
  match r:
    case rx.R{k, v, +m, c, w, q, h}:
      rx.R{k, v, Bool.pick(String, String.is_empty(m), id, m), c, w, q, h}

# Reading JSON ---------------------------------------------------------------

def rx.s(+j: J.Json, +k: String) -> String:
  Maybe.default(&2, String, J.js.str(j, k), "")

def rx.o(+j: J.Json, +k: String) -> J.Json:
  Maybe.default(&2, J.Json, J.js.field(j, k), J.JObj{[]})

def rx.or(+a: String, +b: String) -> String:
  Bool.pick(String, String.is_empty(a), b, a)

def rx.first(xs: List<&2, J.Json>) -> J.Json:
  match xs:
    case []:
      J.JObj{[]}
    case x <> t:
      x

def rx.mk(+kind: String, +vendor: String, +model: String, +code: String, +reason: String, +request: String) -> Maybe<&2, rx.R>:
  Some{rx.R{kind, vendor, model, code, T.tx.trim(reason), request, ""}}

def rx.json(r: rx.R) -> J.Json:
  match r:
    case rx.R{k, v, m, c, w, q, h}:
      J.JObj{[J.JKv{"kind", J.JStr{k}}, J.JKv{"vendor", J.JStr{v}}, J.JKv{"model", J.JStr{m}}, J.JKv{"code", J.JStr{c}},
        J.JKv{"reason", J.JStr{w}}, J.JKv{"request", J.JStr{q}}, J.JKv{"where", J.JStr{h}}]}

def rx.of.json(+j: J.Json) -> Maybe<&2, rx.R>:
  Bool.pick(Maybe<&2, rx.R>, String.is_empty(rx.s(j, "kind")), None{},
    Some{rx.R{rx.s(j, "kind"), rx.s(j, "vendor"), rx.s(j, "model"), rx.s(j, "code"), rx.s(j, "reason"), rx.s(j, "request"), rx.s(j, "where")}})

def rx.text(r: rx.R) -> String:
  J.js.write(rx.json(r))

# one as the hub is told it ("" none)
def rx.text.of(m: Maybe<&2, rx.R>) -> String:
  match m:
    case Some{r}:
      rx.text(r)
    case None{}:
      ""

def rx.read(+s: String) -> Maybe<&2, rx.R>:
  rx.of.json(Maybe.default(&2, J.Json, J.js.read(s), J.JObj{[]}))

# the first of two
def rx.either(a: Maybe<&2, rx.R>, b: Maybe<&2, rx.R>) -> Maybe<&2, rx.R>:
  match a:
    case Some{r}:
      Some{r}
    case None{}:
      b

# Anthropic --------------------------------------------------------------------

# the model a message names, else the one asked (Claude Code's own
# messages name "<synthetic>")
def rx.named(+asked: String, +m: J.Json) -> String:
  +n = rx.s(m, "model")
  Bool.pick(String, Bool.or(String.is_empty(n), String.eq(n, "<synthetic>")), asked, n)

# a stop reason: a refusal (its stop_details' category and explanation,
# else said: Claude Code's own words), or one by length
def rx.stop(+stop: String, +vendor: String, +model: String, +d: J.Json, +request: String, +said: String) -> Maybe<&2, rx.R>:
  Bool.pick(Maybe<&2, rx.R>, String.eq(stop, "refusal"), rx.mk("refusal", vendor, model, rx.s(d, "category"), rx.or(rx.s(d, "explanation"), said), request),
    Bool.pick(Maybe<&2, rx.R>, Bool.or(String.eq(stop, "max_tokens"), String.eq(stop, "model_context_window_exceeded")), rx.mk("length", vendor, model, stop, "", request), None{}))

# a Messages API message (the body of a 200)
def rx.anthropic(+asked: String, +m: J.Json) -> Maybe<&2, rx.R>:
  rx.stop(rx.s(m, "stop_reason"), "anthropic", rx.named(asked, m), rx.o(m, "stop_details"), rx.s(m, "request_id"), "")

# Anthropic's words for an answer its filter blocked (an error, HTTP 400)
def rx.ant.filtered(+text: String) -> Bool:
  String.contains(String.to_lower(text), "blocked by content filtering policy")

# a Messages API error body
def rx.ant.err(+asked: String, +body: String) -> Maybe<&2, rx.R>:
  +j = Maybe.default(&2, J.Json, J.js.read(body), J.JObj{[]})
  +e = rx.o(j, "error")
  Bool.pick(Maybe<&2, rx.R>, rx.ant.filtered(rx.s(e, "message")), rx.mk("blocked", "anthropic", asked, rx.or(rx.s(e, "type"), "content_filter"), rx.s(e, "message"), rx.s(j, "request_id")), None{})

# Claude Code's events (and agy's and codex's, read as Claude Code's) ---------

# a message's text blocks, joined (never its thinking blocks)
def rx.texts(bs: List<&2, J.Json>) -> List<&2, String>:
  match bs:
    case []:
      []
    case +b <> t:
      List.append(&2, String, Bool.pick(List<&2, String>, String.eq(rx.s(b, "type"), "text"), [rx.s(b, "text")], []), rx.texts(t))

# an output: a refusal (Claude Code's own message, model <synthetic>, the
# API's stop_details in it; its text is Claude Code's words, none other is
# read). Claude Code's outputs say no other stop reason (its result does).
def rx.cc.out(+asked: String, +vendor: String, +j: J.Json) -> Maybe<&2, rx.R>:
  +m = rx.o(j, "message")
  +own = String.eq(rx.s(m, "model"), "<synthetic>")
  +stop = rx.s(m, "stop_reason")
  Bool.pick(Maybe<&2, rx.R>, String.eq(stop, "refusal"), rx.stop(stop, vendor, rx.named(asked, m), rx.o(m, "stop_details"), rx.s(j, "request_id"),
    Bool.pick(String, own, T.tx.join(rx.texts(J.js.arr(m, "content")), "\n"), "")), None{})

# Claude Code's notice of an answer its model's safeguards stopped midway,
# which it went on from ("Opus 5.5's safeguards stopped the response above
# · continuing once with that noted")
def rx.cc.notice(+asked: String, +vendor: String, +j: J.Json) -> Maybe<&2, rx.R>:
  +c = rx.s(j, "content")
  Bool.pick(Maybe<&2, rx.R>, String.contains(c, "safeguards stopped"), rx.mk("stopped", vendor, asked, "", c, rx.s(j, "request_id")), None{})

# (the model asked, where one names none)
def rx.fill(m: Maybe<&2, rx.R>, +id: String) -> Maybe<&2, rx.R>:
  match m:
    case Some{r}:
      Some{rx.with.model(r, id)}
    case None{}:
      None{}

# a result: the restriction its CLI's reading put in it (codex's, Codex.bend
# cx.failed), an error of Anthropic's filter, or a turn cut by length (its
# stop reason: a refusal's is its message's, rx.cc.out)
def rx.cc.result(+asked: String, +vendor: String, +j: J.Json) -> Maybe<&2, rx.R>:
  +said = rx.s(j, "result")
  +err = Maybe.default(&2, Bool, J.js.bool(j, "is_error"), False{})
  +stop = rx.s(j, "stop_reason")
  rx.either(rx.fill(rx.of.json(rx.o(j, "restricted")), asked),
    Bool.pick(Maybe<&2, rx.R>, Bool.and(err, rx.ant.filtered(said)), rx.mk("blocked", vendor, asked, "content_filter", said, ""),
      Bool.pick(Maybe<&2, rx.R>, String.eq(stop, "refusal"), None{}, rx.stop(stop, vendor, asked, J.JObj{[]}, "", ""))))

# Claude Code's word that its model refused and it went to another
# (model_refusal_fallback: no message of the refused model follows; its
# refusal without a fallback, model_refusal_no_fallback, is its message's)
def rx.cc.fallback(+asked: String, +vendor: String, +j: J.Json) -> Maybe<&2, rx.R>:
  rx.mk("refusal", vendor, rx.or(rx.s(j, "original_model"), asked), rx.s(j, "api_refusal_category"), rx.s(j, "explanation"), rx.s(j, "request_id"))

def rx.cc.at(k: Nat, +asked: String, +vendor: String, +j: J.Json) -> Maybe<&2, rx.R>:
  match k:
    case 1n:
      rx.cc.out(asked, vendor, j)
    case 2n:
      rx.cc.notice(asked, vendor, j)
    case 3n:
      rx.cc.result(asked, vendor, j)
    case 4n:
      rx.cc.fallback(asked, vendor, j)
    case _:
      None{}

def rx.cc.kind(+j: J.Json) -> Nat:
  +ty = rx.s(j, "type")
  Bool.pick(Nat, String.eq(ty, "assistant"), 1n,
    Bool.pick(Nat, Bool.and(String.eq(ty, "system"), String.eq(rx.s(j, "subtype"), "informational")), 2n,
      Bool.pick(Nat, String.eq(ty, "result"), 3n,
        Bool.pick(Nat, Bool.and(String.eq(ty, "system"), String.eq(rx.s(j, "subtype"), "model_refusal_fallback")), 4n, 0n))))

# an event (asked: the model asked; vendor: the CLI's)
def rx.cc(+asked: String, +vendor: String, +j: J.Json) -> Maybe<&2, rx.R>:
  rx.cc.at(rx.cc.kind(j), asked, vendor, j)

def rx.cc.line(+asked: String, +vendor: String, +line: String) -> Maybe<&2, rx.R>:
  rx.cc(asked, vendor, Maybe.default(&2, J.Json, J.js.read(line), J.JObj{[]}))

def rx.lines(ls: List<&2, String>, +asked: String, +vendor: String) -> Maybe<&2, rx.R>:
  match ls:
    case []:
      None{}
    case l <> t:
      rx.either(rx.cc.line(asked, vendor, l), rx.lines(t, asked, vendor))

# a one-turn run's stdout (as Claude Code's): its first restriction
def rx.stream(+asked: String, +vendor: String, +out: String) -> Maybe<&2, rx.R>:
  rx.lines(String.lines(out), asked, vendor)

# the vendor a CLI's wire runs on (Code.bend cc.cfg.wire: 2 agy, 3 codex)
def rx.wire.vendor(+wire: U32) -> String:
  Bool.pick(String, U32.is_eq(wire, 2), "google", Bool.pick(String, U32.is_eq(wire, 3), "openai", "anthropic"))

# OpenAI ---------------------------------------------------------------------------

def rx.oai.flagged(+code: String) -> Bool:
  Bool.or(String.eq(code, "content_filter"), String.eq(code, "content_policy_violation"))

# a Chat Completions answer: a refusal (the message's refusal), a filter
# (finish_reason content_filter), or one cut by length
def rx.oai.chat(+asked: String, +j: J.Json) -> Maybe<&2, rx.R>:
  +c = rx.first(J.js.arr(j, "choices"))
  +fr = rx.s(c, "finish_reason")
  +no = rx.s(rx.o(c, "message"), "refusal")
  +model = rx.or(rx.s(j, "model"), asked)
  Bool.pick(Maybe<&2, rx.R>, Bool.not(String.is_empty(no)), rx.mk("refusal", "openai", model, "refusal", no, rx.s(j, "id")),
    Bool.pick(Maybe<&2, rx.R>, String.eq(fr, "content_filter"), rx.mk("blocked", "openai", model, fr, "", rx.s(j, "id")),
      Bool.pick(Maybe<&2, rx.R>, String.eq(fr, "length"), rx.mk("length", "openai", model, fr, "", rx.s(j, "id")), None{})))

# a refusal part's words, in a Responses answer's output items
def rx.oai.parts(ps: List<&2, J.Json>) -> String:
  match ps:
    case []:
      ""
    case +p <> t:
      Bool.pick(String, String.eq(rx.s(p, "type"), "refusal"), rx.or(rx.s(p, "refusal"), "(refused)"), rx.oai.parts(t))

def rx.oai.items(xs: List<&2, J.Json>) -> String:
  match xs:
    case []:
      ""
    case +x <> t:
      rx.or(rx.oai.parts(J.js.arr(x, "content")), rx.oai.items(t))

# a Responses answer: a refusal part, or incomplete for a filter or length
def rx.oai.resp(+asked: String, +j: J.Json) -> Maybe<&2, rx.R>:
  +no = rx.oai.items(J.js.arr(j, "output"))
  +why = rx.s(rx.o(j, "incomplete_details"), "reason")
  +model = rx.or(rx.s(j, "model"), asked)
  Bool.pick(Maybe<&2, rx.R>, Bool.not(String.is_empty(no)), rx.mk("refusal", "openai", model, "refusal", no, rx.s(j, "id")),
    Bool.pick(Maybe<&2, rx.R>, String.eq(why, "content_filter"), rx.mk("blocked", "openai", model, why, "", rx.s(j, "id")),
      Bool.pick(Maybe<&2, rx.R>, String.eq(why, "max_output_tokens"), rx.mk("length", "openai", model, why, "", rx.s(j, "id")), None{})))

# an error body's error: a policy's block (its code or type)
def rx.oai.err(+asked: String, +j: J.Json) -> Maybe<&2, rx.R>:
  +e = rx.o(j, "error")
  +code = rx.or(rx.s(e, "code"), rx.s(e, "type"))
  Bool.pick(Maybe<&2, rx.R>, Bool.or(rx.oai.flagged(rx.s(e, "code")), rx.oai.flagged(rx.s(e, "type"))), rx.mk("blocked", "openai", asked, code, rx.s(e, "message"), ""), None{})

# what codex says of a turn that failed (its error's message: the API's
# error whole, as JSON, or codex's own words): a policy's block; the
# Responses API's incomplete answer, which codex says as "Incomplete response
# returned, reason: R" (content_filter: a filter; max_output_tokens: length)
def rx.codex(+asked: String, +m: String) -> Maybe<&2, rx.R>:
  +j = Maybe.default(&2, J.Json, J.js.read(m), J.JObj{[]})
  +l = String.to_lower(m)
  rx.either(rx.oai.err(asked, j),
    Bool.pick(Maybe<&2, rx.R>, Bool.or(String.contains(l, "content_filter"), String.contains(l, "content filter")), rx.mk("blocked", "openai", asked, "content_filter", m, ""),
      Bool.pick(Maybe<&2, rx.R>, String.contains(l, "reason: max_output_tokens"), rx.mk("length", "openai", asked, "max_output_tokens", "", ""), None{})))

# Google (Gemini) -----------------------------------------------------------------

def rx.gem.safety(+fr: String) -> Bool:
  String.eq(fr, "SAFETY") || String.eq(fr, "RECITATION") || String.eq(fr, "PROHIBITED_CONTENT") || String.eq(fr, "BLOCKLIST")
    || String.eq(fr, "SPII") || String.eq(fr, "IMAGE_SAFETY") || String.eq(fr, "IMAGE_PROHIBITED_CONTENT") || String.eq(fr, "IMAGE_RECITATION")

# the categories a candidate's safety ratings say blocked it
def rx.gem.rated(rs: List<&2, J.Json>) -> List<&2, String>:
  match rs:
    case []:
      []
    case +r <> t:
      List.append(&2, String, Bool.pick(List<&2, String>, Maybe.default(&2, Bool, J.js.bool(r, "blocked"), False{}), [rx.s(r, "category")], []), rx.gem.rated(t))

def rx.gem.code(+fr: String, +c: J.Json) -> String:
  +cs = rx.gem.rated(J.js.arr(c, "safetyRatings"))
  fr ++ Bool.pick(String, List.is_empty(&2, String, cs), "", " (" ++ T.tx.join(cs, ", ") ++ ")")

# a generateContent answer: its prompt blocked (promptFeedback.blockReason),
# its candidate stopped by a filter (finishReason), or cut by length
def rx.gemini(+asked: String, +j: J.Json) -> Maybe<&2, rx.R>:
  +fb = rx.o(j, "promptFeedback")
  +br = rx.s(fb, "blockReason")
  +c = rx.first(J.js.arr(j, "candidates"))
  +fr = rx.s(c, "finishReason")
  +model = rx.or(rx.s(j, "modelVersion"), asked)
  Bool.pick(Maybe<&2, rx.R>, Bool.and(Bool.not(String.is_empty(br)), Bool.not(String.eq(br, "BLOCK_REASON_UNSPECIFIED"))),
    rx.mk("blocked", "google", model, rx.gem.code(br, fb), rx.s(fb, "blockReasonMessage"), rx.s(j, "responseId")),
    Bool.pick(Maybe<&2, rx.R>, rx.gem.safety(fr), rx.mk("blocked", "google", model, rx.gem.code(fr, c), rx.s(c, "finishMessage"), rx.s(j, "responseId")),
      Bool.pick(Maybe<&2, rx.R>, String.eq(fr, "MAX_TOKENS"), rx.mk("length", "google", model, fr, rx.s(c, "finishMessage"), rx.s(j, "responseId")), None{})))

def rx.gemini.body(+asked: String, +body: String) -> Maybe<&2, rx.R>:
  rx.gemini(asked, Maybe.default(&2, J.Json, J.js.read(body), J.JObj{[]}))

# How it is said --------------------------------------------------------------------

def rx.kind.label(+k: String) -> String:
  Bool.pick(String, String.eq(k, "refusal"), "refusal",
    Bool.pick(String, String.eq(k, "blocked"), "blocked by a safety filter",
      Bool.pick(String, String.eq(k, "stopped"), "stopped midway by safeguards",
        Bool.pick(String, String.eq(k, "length"), "cut off by length", k))))

def rx.vendor.label(+v: String) -> String:
  Bool.pick(String, String.eq(v, "anthropic"), "Anthropic",
    Bool.pick(String, String.eq(v, "openai"), "OpenAI", Bool.pick(String, String.eq(v, "google"), "Google", v)))

# where it came, by whose call (""): mugen's turn, else an agent's
def rx.place.of(+who: String, +place: String) -> String:
  Bool.pick(String, String.is_empty(place), Bool.pick(String, String.is_empty(who), "mugen's turn", who ++ "'s call"), place)

def rx.part(+head: String, +x: String) -> String:
  Bool.pick(String, String.is_empty(x), "", " · " ++ head ++ x)

# the chat's line: what, by whose model, where, its code and request; never
# the vendor's words (rx.reason)
def rx.line(r: rx.R) -> String:
  match r:
    case rx.R{+k, +v, +m, +c, w, +q, +h}:
      "restricted: " ++ rx.kind.label(k) ++ " · " ++ rx.vendor.label(v) ++ Bool.pick(String, String.is_empty(m), "", " " ++ m)
        ++ rx.part("in ", h) ++ rx.part("", c) ++ rx.part("request ", q)

# whether a chat's line is one
def rx.is.line(+t: String) -> Bool:
  String.starts_with(t, "restricted: ")
