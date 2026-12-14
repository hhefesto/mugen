import Base
import ./Text.bend as T
import ./Json.bend as J
import ./View.bend as V
import ./Compactor.bend as Cm

# GeminiApi: single-turn, no-tool calls to Google's Gemini Developer REST API
# (v1beta/models/<ID>:generateContent) via curl with a user-supplied
# GEMINI_API_KEY file (~/.config/mugen/gemini-paid-api-key or MUGEN_GEMINI_KEY).
#
# Credential boundaries:
# - Never reads, touches, or proxies Antigravity (agy) OAuth credentials.
# - Reads only the user's own Gemini API key file into curl's environment for
#   that request (never in argv, never logged, never passed to agy).
# - Intended for Paid Tier keys (Free Tier prompts may be used by Google to
#   improve products).
#
# Every def is prefixed `ga.`.

def ga.default.url() -> String:
  "https://generativelanguage.googleapis.com/v1beta/models"

def ga.endpoint(+base: String, +label: String) -> String:
  base ++ "/" ++ Cm.cm.gapi.id(label) ++ ":generateContent"

# Gemini 2.5 models take thinkingConfig.thinkingBudget (integer);
# Gemini 3+ models take thinkingConfig.thinkingLevel (low/medium/high).
def ga.is.v25(+id: String) -> Bool:
  String.starts_with(id, "gemini-2.5")

def ga.budget(+effort: String) -> U32:
  Bool.pick(U32, String.eq(effort, "medium"), 1024,
    Bool.pick(U32, Bool.or(String.eq(effort, "high"), Bool.or(String.eq(effort, "xhigh"), String.eq(effort, "max"))), 4096, 0))

def ga.level(+effort: String) -> String:
  Bool.pick(String, String.eq(effort, "medium"), "medium",
    Bool.pick(String, Bool.or(String.eq(effort, "high"), Bool.or(String.eq(effort, "xhigh"), String.eq(effort, "max"))), "high", "low"))

def ga.thinking.kv(v25: Bool, +effort: String) -> J.JKv:
  match v25:
    case True{}:
      J.JKv{"thinkingConfig", J.JObj{[J.JKv{"thinkingBudget", J.js.u32(ga.budget(effort))}]}}
    case False{}:
      J.JKv{"thinkingConfig", J.JObj{[J.JKv{"thinkingLevel", J.JStr{ga.level(effort)}}]}}

def ga.thinking(+id: String, +effort: String) -> List<&2, J.JKv>:
  Bool.pick(List<&2, J.JKv>, String.is_empty(effort), [], [ga.thinking.kv(ga.is.v25(id), effort)])

# Text blocks of a compaction's message as Gemini parts (empty blocks and
# image markers dropped; compactions are text).
def ga.parts(bs: List<&2, V.vw.B>) -> List<&2, J.Json>:
  match bs:
    case []:
      []
    case V.vw.B{SNil{}, m} <> t:
      ga.parts(t)
    case V.vw.B{SCon{Chr{1}, p}, m} <> t:
      ga.parts(t)
    case V.vw.B{text, m} <> t:
      J.JObj{[J.JKv{"text", J.JStr{text}}]} <> ga.parts(t)

def ga.nonempty(ps: List<&2, J.Json>) -> List<&2, J.Json>:
  match ps:
    case []:
      [J.JObj{[J.JKv{"text", J.JStr{"(empty)"}}]}]
    case p <> t:
      p <> t

# Request body for v1beta/models/<id>:generateContent.
# No per-call workspace or Conversation ID is injected, so Gemini's implicit
# prefix cache can reuse the shared <chat> view across compactions.
def ga.body(+label: String, +effort: String, +max: U32, +system: String, blocks: List<&2, V.vw.B>) -> String:
  +id = Cm.cm.gapi.id(label)
  +gen = {J.JObj{J.JKv{"maxOutputTokens", J.js.u32(max)} <> ga.thinking(id, effort)} : J.Json}
  +sys = {J.JObj{[J.JKv{"parts", J.JArr{[J.JObj{[J.JKv{"text", J.JStr{system}}]}]}}]} : J.Json}
  +msg = {J.JObj{[J.JKv{"role", J.JStr{"user"}}, J.JKv{"parts", J.JArr{ga.nonempty(ga.parts(blocks))}}]} : J.Json}
  J.js.write(J.JObj{[J.JKv{"system_instruction", sys}, J.JKv{"contents", J.JArr{[msg]}}, J.JKv{"generationConfig", gen}]})

# Wrapper script: reads the key file ($1) into GEMINI_API_KEY for curl ($0)
# alone (never in argv), records $$ in $2 if non-empty (so /stop or /compactor
# can cancel it), and calls curl against endpoint $3. Exit 78 on missing/empty
# key file.
def ga.sh() -> String:
  "[ -f \"$1\" ] && [ -r \"$1\" ] || { printf 'no Gemini API key at %s\\n' \"$1\" >&2; exit 78; }; k=$(tr -d '\\r\\n' < \"$1\"); [ -n \"$k\" ] || { printf 'empty Gemini API key at %s\\n' \"$1\" >&2; exit 78; }; [ -n \"$2\" ] && echo $$ > \"$2\"; GEMINI_API_KEY=\"$k\" exec \"$0\" --disable --globoff --proto '=https' -sS --variable %GEMINI_API_KEY --expand-header 'x-goog-api-key: {{GEMINI_API_KEY}}' -H 'content-type: application/json' --connect-timeout 30 --max-time 900 --data-binary @- -w '\\n%{http_code} %header{retry-after} %header{x-should-retry}' \"$3\""

def ga.args(+curl: String, +keyfile: String, +ctl: String, +label: String) -> List<String>:
  ["-c", ga.sh(), curl, keyfile, Bool.pick(String, String.is_empty(ctl), "", ctl ++ ".pid"), ga.endpoint(ga.default.url(), label)]

# Reading a generateContent response ------------------------------------------

def ga.is.thought(+p: J.Json) -> Bool:
  Maybe.default(&2, Bool, J.js.bool(p, "thought"), False{})

def ga.part.text(+p: J.Json) -> List<&2, String>:
  +t = Maybe.default(&2, String, J.js.str(p, "text"), "")
  Bool.pick(List<&2, String>, Bool.or(ga.is.thought(p), String.is_empty(t)), [], [t])

def ga.texts(ps: List<&2, J.Json>) -> List<&2, String>:
  match ps:
    case []:
      []
    case +p <> rest:
      List.append(&2, String, ga.part.text(p), ga.texts(rest))

# Parsed outcome of a 200 generateContent JSON body:
# ok=True with trimmed text, or ok=False with why.
type ga.Out is Data:
  ga.Out{ok: Bool, text: String, why: String}

def ga.out.ok(o: ga.Out) -> Bool:
  match o:
    case ga.Out{ok, t, w}:
      ok

def ga.out.text(o: ga.Out) -> String:
  match o:
    case ga.Out{ok, t, w}:
      t

def ga.out.why(o: ga.Out) -> String:
  match o:
    case ga.Out{ok, t, w}:
      w

def ga.block.reason(+j: J.Json) -> String:
  +fb = Maybe.default(&2, J.Json, J.js.field(j, "promptFeedback"), J.JObj{[]})
  +br = Maybe.default(&2, String, J.js.str(fb, "blockReason"), "")
  Bool.pick(String, String.is_empty(br), "stopped: empty candidates", "blocked: " ++ br)

def ga.cand.read(+c: J.Json) -> ga.Out:
  +content = Maybe.default(&2, J.Json, J.js.field(c, "content"), J.JObj{[]})
  +text = T.tx.trim(T.tx.join(ga.texts(J.js.arr(content, "parts")), ""))
  +fr = Maybe.default(&2, String, J.js.str(c, "finishReason"), "")
  +good = Bool.and(Bool.not(String.is_empty(text)), Bool.or(String.eq(fr, "STOP"), String.is_empty(fr)))
  Bool.pick(ga.Out, good, ga.Out{True{}, text, ""},
    ga.Out{False{}, "", "stopped: " ++ Bool.pick(String, String.is_empty(fr), "empty text", fr)})

def ga.cands(cs: List<&2, J.Json>, +j: J.Json) -> ga.Out:
  match cs:
    case []:
      ga.Out{False{}, "", ga.block.reason(j)}
    case c <> rest:
      ga.cand.read(c)

def ga.parse.json(m: Maybe<&2, J.Json>) -> ga.Out:
  match m:
    case None{}:
      ga.Out{False{}, "", "invalid JSON from Gemini API"}
    case Some{+j}:
      ga.cands(J.js.arr(j, "candidates"), j)

def ga.parse(+body: String) -> ga.Out:
  ga.parse.json(J.js.read(body))

# Token usage from usageMetadata: (uncached_in, cache_read)
type ga.Toks is Data:
  ga.Toks{sent: Nat, read: Nat}

def ga.toks.sent(t: ga.Toks) -> Nat:
  match t:
    case ga.Toks{s, r}:
      s

def ga.toks.read(t: ga.Toks) -> Nat:
  match t:
    case ga.Toks{s, r}:
      r

def ga.usage.json(m: Maybe<&2, J.Json>) -> ga.Toks:
  match m:
    case None{}:
      ga.Toks{0n, 0n}
    case Some{+j}:
      +u = Maybe.default(&2, J.Json, J.js.field(j, "usageMetadata"), J.JObj{[]})
      +pr = Maybe.default(&2, Nat, J.js.num(u, "promptTokenCount"), 0n)
      +ca = Maybe.default(&2, Nat, J.js.num(u, "cachedContentTokenCount"), 0n)
      ga.Toks{Nat.sub(pr, ca), ca}

def ga.usage(+body: String) -> ga.Toks:
  ga.usage.json(J.js.read(body))
