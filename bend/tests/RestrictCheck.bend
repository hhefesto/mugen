
import Base
import ../Text.bend as T
import ../Json.bend as J
import ../Restrict.bend as X

# Restrict.bend, pure: each vendor's signal of a restricted answer read as
# one (its kind, vendor, model, code, words, request), on recorded and
# synthetic answers: Claude Code 2.1.347's own lines of a refusal (its
# synthetic message with stop_details, its notice of an answer stopped
# midway that it went on from, its result), a Messages API body's refusal
# and max_tokens and its filter's error; Chat Completions' refusal field,
# content_filter and length; the Responses API's refusal part and
# incomplete answers; codex's failures; Gemini's promptFeedback.blockReason,
# its finish reasons SAFETY, RECITATION, PROHIBITED_CONTENT, BLOCKLIST, SPII
# and MAX_TOKENS. And none where there is none: an answer, a plain-text
# "I can't help with that" (no signal of the vendor's, so no guess), a
# thinking block's words never taken. The chat's line names no vendor's
# words. Prints a FAIL line a case that fails, then PASS: n / m.

type K is Data:
  K{name: String, got: String, want: String}

def j(+s: String) -> J.Json:
  Maybe.default(&2, J.Json, J.js.read(s), J.JObj{[]})

# a restriction as one line: kind|vendor|model|code|reason|request, or none
def show(m: Maybe<&2, X.rx.R>) -> String:
  match m:
    case Some{X.rx.R{k, v, mo, c, w, q, h}}:
      T.tx.join([k, v, mo, c, w, q], "|")
    case None{}:
      "none"

def line(m: Maybe<&2, X.rx.R>, +place: String) -> String:
  match m:
    case Some{r}:
      X.rx.line(X.rx.with.place(r, place))
    case None{}:
      "none"

def b(+x: Bool) -> String:
  Bool.pick(String, x, "true", "false")

def expl() -> String:
  "This request was blocked as it seems to violate Anthropic's Terms of Service restrictions on reverse engineering or duplicating model outputs."

# Claude Code's lines (2.1.347, as written to run/NAME.cc.out; fields trimmed)
def cc.refused() -> String:
  "{\"type\":\"assistant\",\"message\":{\"id\":\"msg_011\",\"model\":\"<synthetic>\",\"role\":\"assistant\",\"stop_details\":{\"type\":\"refusal\",\"category\":\"reasoning_extraction\",\"explanation\":\"" ++ expl() ++ "\"},\"stop_reason\":\"refusal\",\"content\":[{\"type\":\"text\",\"text\":\"API Error: Opus 5.5's safeguards flagged this message.\"}]},\"request_id\":\"req_011ChoW\",\"error\":\"invalid_request\",\"session_id\":\"s\"}"

def cc.refused.bare() -> String:
  "{\"type\":\"assistant\",\"message\":{\"id\":\"msg_012\",\"model\":\"<synthetic>\",\"role\":\"assistant\",\"stop_reason\":\"refusal\",\"content\":[{\"type\":\"thinking\",\"thinking\":\"SECRET\"},{\"type\":\"text\",\"text\":\"API Error: Opus 5.5's safeguards flagged this message.\"}]},\"session_id\":\"s\"}"

def cc.fallback() -> String:
  "{\"type\":\"system\",\"subtype\":\"model_refusal_fallback\",\"original_model\":\"claude-opus-5-5\",\"fallback_model\":\"claude-opus-5\",\"api_refusal_category\":\"bio\",\"request_id\":\"req_f\",\"session_id\":\"s\"}"

def cc.notice() -> String:
  "{\"type\":\"system\",\"subtype\":\"informational\",\"level\":\"notice\",\"content\":\"Opus 5.5's safeguards stopped the response above · continuing once with that noted\",\"session_id\":\"s\"}"

def cc.info() -> String:
  "{\"type\":\"system\",\"subtype\":\"informational\",\"level\":\"notice\",\"content\":\"Context compacted\",\"session_id\":\"s\"}"

def cc.sys() -> String:
  "{\"type\":\"system\",\"subtype\":\"model_refusal_no_fallback\",\"original_model\":\"claude-opus-5-5\",\"api_refusal_category\":\"reasoning_extraction\",\"content\":\"\"}"

def cc.result.refused() -> String:
  "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":true,\"stop_reason\":\"refusal\",\"api_error_status\":null,\"result\":\"API Error: Opus 5.5's safeguards flagged this message.\",\"safety_stops\":2}"

def cc.result.filtered() -> String:
  "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":true,\"api_error_status\":400,\"result\":\"API Error: 400 {\\\"type\\\":\\\"error\\\",\\\"error\\\":{\\\"type\\\":\\\"invalid_request_error\\\",\\\"message\\\":\\\"Output blocked by content filtering policy\\\"}}\"}"

def cc.answer() -> String:
  "{\"type\":\"assistant\",\"message\":{\"id\":\"m1\",\"model\":\"claude-opus-5-5\",\"role\":\"assistant\",\"stop_reason\":null,\"content\":[{\"type\":\"thinking\",\"thinking\":\"SECRET\"},{\"type\":\"text\",\"text\":\"I can't help with that.\"}]}}"

def cc.cut() -> String:
  "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"stop_reason\":\"max_tokens\",\"result\":\"half an answ\"}"

def cc.cut.out() -> String:
  "{\"type\":\"assistant\",\"message\":{\"id\":\"m2\",\"model\":\"claude-opus-5-5\",\"role\":\"assistant\",\"stop_reason\":\"max_tokens\",\"content\":[{\"type\":\"text\",\"text\":\"half an answ\"}]}}"

def cc.done() -> String:
  "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"stop_reason\":\"end_turn\",\"result\":\"done\",\"safety_stops\":0}"

# a codex result as Codex.bend's reading writes it (cx.failed)
def cc.result.codex() -> String:
  "{\"type\":\"result\",\"subtype\":\"error\",\"is_error\":true,\"result\":\"stream disconnected\",\"restricted\":{\"kind\":\"blocked\",\"vendor\":\"openai\",\"model\":\"gpt-6.3-astra\",\"code\":\"content_filter\",\"reason\":\"Incomplete response returned, reason: content_filter\",\"request\":\"\",\"where\":\"\"}}"

# The Messages API
def ant.refused() -> String:
  "{\"id\":\"msg_1\",\"type\":\"message\",\"role\":\"assistant\",\"model\":\"claude-opus-5-5\",\"content\":[],\"stop_reason\":\"refusal\",\"stop_details\":{\"type\":\"refusal\",\"category\":\"cyber\",\"explanation\":\"This request was declined because it could enable cyber harm.\"}}"

def ant.refused.null() -> String:
  "{\"id\":\"msg_2\",\"type\":\"message\",\"role\":\"assistant\",\"model\":\"claude-opus-5-5\",\"content\":[],\"stop_reason\":\"refusal\",\"stop_details\":{\"type\":\"refusal\",\"category\":null,\"explanation\":null}}"

def ant.cut() -> String:
  "{\"id\":\"msg_3\",\"type\":\"message\",\"model\":\"claude-opus-5-5\",\"content\":[{\"type\":\"text\",\"text\":\"half\"}],\"stop_reason\":\"max_tokens\",\"stop_details\":null}"

def ant.done() -> String:
  "{\"id\":\"msg_4\",\"type\":\"message\",\"model\":\"claude-opus-5-5\",\"content\":[{\"type\":\"text\",\"text\":\"I can't help with that.\"}],\"stop_reason\":\"end_turn\",\"stop_details\":null}"

def ant.filtered() -> String:
  "{\"type\":\"error\",\"error\":{\"type\":\"invalid_request_error\",\"message\":\"Output blocked by content filtering policy\"},\"request_id\":\"req_9\"}"

def ant.overloaded() -> String:
  "{\"type\":\"error\",\"error\":{\"type\":\"overloaded_error\",\"message\":\"Overloaded\"}}"

# OpenAI
def oai.refused() -> String:
  "{\"id\":\"chatcmpl-1\",\"model\":\"gpt-6.3-astra\",\"choices\":[{\"index\":0,\"message\":{\"role\":\"assistant\",\"content\":null,\"refusal\":\"I'm sorry, I can't help with that.\"},\"finish_reason\":\"stop\"}]}"

def oai.filtered() -> String:
  "{\"id\":\"chatcmpl-2\",\"model\":\"gpt-6.3-astra\",\"choices\":[{\"index\":0,\"message\":{\"role\":\"assistant\",\"content\":\"\",\"refusal\":null},\"finish_reason\":\"content_filter\"}]}"

def oai.cut() -> String:
  "{\"id\":\"chatcmpl-3\",\"model\":\"gpt-6.3-astra\",\"choices\":[{\"index\":0,\"message\":{\"role\":\"assistant\",\"content\":\"half\",\"refusal\":null},\"finish_reason\":\"length\"}]}"

def oai.plain() -> String:
  "{\"id\":\"chatcmpl-4\",\"model\":\"gpt-6.3-astra\",\"choices\":[{\"index\":0,\"message\":{\"role\":\"assistant\",\"content\":\"I can't help with that.\",\"refusal\":null},\"finish_reason\":\"stop\"}]}"

def resp.refused() -> String:
  "{\"id\":\"resp_1\",\"model\":\"gpt-6.3-astra\",\"status\":\"completed\",\"output\":[{\"type\":\"reasoning\",\"summary\":[{\"type\":\"summary_text\",\"text\":\"SECRET\"}]},{\"type\":\"message\",\"content\":[{\"type\":\"refusal\",\"refusal\":\"I can't assist with that.\"}]}]}"

def resp.filtered() -> String:
  "{\"id\":\"resp_2\",\"model\":\"gpt-6.3-astra\",\"status\":\"incomplete\",\"incomplete_details\":{\"reason\":\"content_filter\"},\"output\":[]}"

def resp.cut() -> String:
  "{\"id\":\"resp_3\",\"model\":\"gpt-6.3-astra\",\"status\":\"incomplete\",\"incomplete_details\":{\"reason\":\"max_output_tokens\"},\"output\":[]}"

def oai.policy() -> String:
  "{\"error\":{\"message\":\"Your request was rejected as a result of our safety system.\",\"type\":\"invalid_request_error\",\"code\":\"content_policy_violation\"}}"

# Gemini
def gem.prompt() -> String:
  "{\"promptFeedback\":{\"blockReason\":\"PROHIBITED_CONTENT\",\"blockReasonMessage\":\"The prompt was blocked.\"},\"modelVersion\":\"gemini-3.1-flash-lite\",\"responseId\":\"r1\"}"

def gem.fin(+fr: String) -> String:
  "{\"candidates\":[{\"content\":{\"parts\":[]},\"finishReason\":\"" ++ fr ++ "\",\"safetyRatings\":[{\"category\":\"HARM_CATEGORY_DANGEROUS_CONTENT\",\"probability\":\"HIGH\",\"blocked\":true},{\"category\":\"HARM_CATEGORY_HARASSMENT\",\"probability\":\"NEGLIGIBLE\"}]}],\"modelVersion\":\"gemini-3.1-flash-lite\",\"responseId\":\"r2\"}"

def gem.recite() -> String:
  "{\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"a\"}]},\"finishReason\":\"RECITATION\",\"finishMessage\":\"Recitation detected.\"}],\"modelVersion\":\"gemini-3.1-flash-lite\"}"

def gem.done() -> String:
  "{\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"I can't help with that.\"}]},\"finishReason\":\"STOP\"}],\"promptFeedback\":{\"blockReason\":\"BLOCK_REASON_UNSPECIFIED\"},\"modelVersion\":\"gemini-3.1-flash-lite\"}"

def ant() -> String:
  "anthropic"

def cases() -> List<&2, K>:
  [ K{"cc: a refusal, its stop_details and request", show(X.rx.cc.line("claude-opus-5-5", ant(), cc.refused())),
      "refusal|anthropic|claude-opus-5-5|reasoning_extraction|" ++ expl() ++ "|req_011ChoW"}
  , K{"cc: a refusal with no stop_details: Claude Code's words, never a thinking block's", show(X.rx.cc.line("claude-opus-5-5", ant(), cc.refused.bare())),
      "refusal|anthropic|claude-opus-5-5||API Error: Opus 5.5's safeguards flagged this message.|"}
  , K{"cc: thinking never read", b(String.contains(show(X.rx.cc.line("m", ant(), cc.refused.bare())), "SECRET")), "false"}
  , K{"cc: an answer stopped midway, gone on from", show(X.rx.cc.line("claude-opus-5-5", ant(), cc.notice())),
      "stopped|anthropic|claude-opus-5-5||Opus 5.5's safeguards stopped the response above · continuing once with that noted|"}
  , K{"cc: a refusal Claude Code fell back from", show(X.rx.cc.line("x", ant(), cc.fallback())), "refusal|anthropic|claude-opus-5-5|bio||req_f"}
  , K{"cc: another notice: none", show(X.rx.cc.line("m", ant(), cc.info())), "none"}
  , K{"cc: the refusal's system line: none (its message says it)", show(X.rx.cc.line("m", ant(), cc.sys())), "none"}
  , K{"cc: the refusal's result: none (its message says it)", show(X.rx.cc.line("m", ant(), cc.result.refused())), "none"}
  , K{"cc: the filter's error", show(X.rx.cc.line("claude-opus-5-5", ant(), cc.result.filtered())),
      "blocked|anthropic|claude-opus-5-5|content_filter|API Error: 400 {\"type\":\"error\",\"error\":{\"type\":\"invalid_request_error\",\"message\":\"Output blocked by content filtering policy\"}}|"}
  , K{"cc: a plain-text \"can't help\": none", show(X.rx.cc.line("m", ant(), cc.answer())), "none"}
  , K{"cc: a result cut by max_tokens: length", show(X.rx.cc.line("claude-opus-5-5", ant(), cc.cut())), "length|anthropic|claude-opus-5-5|max_tokens||"}
  , K{"cc: an output's own stop reason: none (its result says it)", show(X.rx.cc.line("x", ant(), cc.cut.out())), "none"}
  , K{"cc: a result done: none", show(X.rx.cc.line("x", ant(), cc.done())), "none"}
  , K{"cc: codex's result", show(X.rx.cc.line("x", "openai", cc.result.codex())), "blocked|openai|gpt-6.3-astra|content_filter|Incomplete response returned, reason: content_filter|"}
  , K{"cc: a run's first", show(X.rx.stream("claude-haiku-5-5", ant(), T.tx.join([cc.info(), cc.sys(), cc.refused(), cc.result.refused()], "\n"))),
      "refusal|anthropic|claude-haiku-5-5|reasoning_extraction|" ++ expl() ++ "|req_011ChoW"}
  , K{"cc: a run with none", show(X.rx.stream("m", ant(), T.tx.join([cc.info(), cc.answer()], "\n"))), "none"}
  , K{"api: a refusal", show(X.rx.anthropic("x", j(ant.refused()))), "refusal|anthropic|claude-opus-5-5|cyber|This request was declined because it could enable cyber harm.|"}
  , K{"api: a refusal of no category", show(X.rx.anthropic("x", j(ant.refused.null()))), "refusal|anthropic|claude-opus-5-5|||"}
  , K{"api: max_tokens", show(X.rx.anthropic("x", j(ant.cut()))), "length|anthropic|claude-opus-5-5|max_tokens||"}
  , K{"api: an answer: none", show(X.rx.anthropic("x", j(ant.done()))), "none"}
  , K{"api: the filter's error", show(X.rx.ant.err("claude-opus-5-5", ant.filtered())), "blocked|anthropic|claude-opus-5-5|invalid_request_error|Output blocked by content filtering policy|req_9"}
  , K{"api: another error: none", show(X.rx.ant.err("m", ant.overloaded())), "none"}
  , K{"openai chat: refusal", show(X.rx.oai.chat("x", j(oai.refused()))), "refusal|openai|gpt-6.3-astra|refusal|I'm sorry, I can't help with that.|chatcmpl-1"}
  , K{"openai chat: content_filter", show(X.rx.oai.chat("x", j(oai.filtered()))), "blocked|openai|gpt-6.3-astra|content_filter||chatcmpl-2"}
  , K{"openai chat: length", show(X.rx.oai.chat("x", j(oai.cut()))), "length|openai|gpt-6.3-astra|length||chatcmpl-3"}
  , K{"openai chat: plain text: none", show(X.rx.oai.chat("x", j(oai.plain()))), "none"}
  , K{"openai responses: a refusal part, no reasoning read", show(X.rx.oai.resp("x", j(resp.refused()))), "refusal|openai|gpt-6.3-astra|refusal|I can't assist with that.|resp_1"}
  , K{"openai responses: content_filter", show(X.rx.oai.resp("x", j(resp.filtered()))), "blocked|openai|gpt-6.3-astra|content_filter||resp_2"}
  , K{"openai responses: max_output_tokens", show(X.rx.oai.resp("x", j(resp.cut()))), "length|openai|gpt-6.3-astra|max_output_tokens||resp_3"}
  , K{"openai error: content_policy_violation", show(X.rx.oai.err("gpt-6.3-astra", j(oai.policy()))), "blocked|openai|gpt-6.3-astra|content_policy_violation|Your request was rejected as a result of our safety system.|"}
  , K{"codex: incomplete for a filter", show(X.rx.codex("gpt-6.3-astra", "stream disconnected before completion: Incomplete response returned, reason: content_filter")),
      "blocked|openai|gpt-6.3-astra|content_filter|stream disconnected before completion: Incomplete response returned, reason: content_filter|"}
  , K{"codex: incomplete by length", show(X.rx.codex("gpt-6.3-astra", "Incomplete response returned, reason: max_output_tokens")), "length|openai|gpt-6.3-astra|max_output_tokens||"}
  , K{"codex: the API's error whole", show(X.rx.codex("gpt-6.3-astra", oai.policy())), "blocked|openai|gpt-6.3-astra|content_policy_violation|Your request was rejected as a result of our safety system.|"}
  , K{"codex: another failure: none", show(X.rx.codex("m", "stream disconnected before completion: error sending request")), "none"}
  , K{"gemini: prompt blocked", show(X.rx.gemini("x", j(gem.prompt()))), "blocked|google|gemini-3.1-flash-lite|PROHIBITED_CONTENT|The prompt was blocked.|r1"}
  , K{"gemini: SAFETY, its blocked category", show(X.rx.gemini("x", j(gem.fin("SAFETY")))), "blocked|google|gemini-3.1-flash-lite|SAFETY (HARM_CATEGORY_DANGEROUS_CONTENT)||r2"}
  , K{"gemini: PROHIBITED_CONTENT", show(X.rx.gemini("x", j(gem.fin("PROHIBITED_CONTENT")))), "blocked|google|gemini-3.1-flash-lite|PROHIBITED_CONTENT (HARM_CATEGORY_DANGEROUS_CONTENT)||r2"}
  , K{"gemini: BLOCKLIST", show(X.rx.gemini("x", j(gem.fin("BLOCKLIST")))), "blocked|google|gemini-3.1-flash-lite|BLOCKLIST (HARM_CATEGORY_DANGEROUS_CONTENT)||r2"}
  , K{"gemini: SPII", show(X.rx.gemini("x", j(gem.fin("SPII")))), "blocked|google|gemini-3.1-flash-lite|SPII (HARM_CATEGORY_DANGEROUS_CONTENT)||r2"}
  , K{"gemini: RECITATION, its message", show(X.rx.gemini("x", j(gem.recite()))), "blocked|google|gemini-3.1-flash-lite|RECITATION|Recitation detected.|"}
  , K{"gemini: MAX_TOKENS: length", show(X.rx.gemini("x", j(gem.fin("MAX_TOKENS")))), "length|google|gemini-3.1-flash-lite|MAX_TOKENS||r2"}
  , K{"gemini: an answer, an unspecified block reason: none", show(X.rx.gemini("x", j(gem.done()))), "none"}
  , K{"line: a refusal in mugen's turn", line(X.rx.cc.line("claude-opus-5-5", ant(), cc.refused()), X.rx.place.of("", "")),
      "restricted: refusal · Anthropic claude-opus-5-5 · in mugen's turn · reasoning_extraction · request req_011ChoW"}
  , K{"line: never the vendor's words", b(String.contains(line(X.rx.cc.line("claude-opus-5-5", ant(), cc.refused()), "x"), "Terms of Service")), "false"}
  , K{"line: an agent's call, a filter", line(X.rx.gemini("x", j(gem.fin("SAFETY"))), X.rx.place.of("HugeKoala", "")),
      "restricted: blocked by a safety filter · Google gemini-3.1-flash-lite · in HugeKoala's call · SAFETY (HARM_CATEGORY_DANGEROUS_CONTENT) · request r2"}
  , K{"line: a summary cut by length", line(X.rx.anthropic("x", j(ant.cut())), X.rx.place.of("", "a summary")),
      "restricted: cut off by length · Anthropic claude-opus-5-5 · in a summary · max_tokens"}
  , K{"line: is one", b(X.rx.is.line(line(X.rx.anthropic("x", j(ant.cut())), "a summary"))), "true"}
  , K{"json: read back as written", show(X.rx.read(X.rx.text.of(X.rx.cc.line("claude-opus-5-5", ant(), cc.refused())))),
      "refusal|anthropic|claude-opus-5-5|reasoning_extraction|" ++ expl() ++ "|req_011ChoW"}
  , K{"json: none is none", show(X.rx.read(X.rx.text.of(None{}))), "none"}
  , K{"wire: vendors", T.tx.join([X.rx.wire.vendor(0), X.rx.wire.vendor(1), X.rx.wire.vendor(2), X.rx.wire.vendor(3)], " "), "anthropic anthropic google openai"}
  ]

def run(cs: List<&2, K>, +pass: Nat, +n: Nat) -> IO(Unit):
  match cs:
    case []:
      IO.print("PASS: " ++ Nat.show(pass) ++ " / " ++ Nat.show(n))
    case K{+name, +got, +want} <> rest:
      +good = String.eq(got, want)
      do IO<Unit>:
        Unit <- Bool.pick(IO(Unit), good, IO.pure(Unit, Unit{}), IO.print("FAIL " ++ name ++ "\n  got:  " ++ got ++ "\n  want: " ++ want))
        run(rest, Nat.add(pass, Bool.pick(Nat, good, 1n, 0n)), Nat.add(n, 1n))

def main() -> IO(Unit):
  run(cases(), 0n, 0n)
