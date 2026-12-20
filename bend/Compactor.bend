import Base

# Compactor: the summary model's routing and precedence (pure, on Base alone,
# with laws in LAWS.bend and proofs in PROOF.bend).
#
# Every model runs on its own wire (cm.wire):
#   0  Claude (Claude Code CLI or Anthropic Messages API --api)
#   1  Gemini on Google's Antigravity CLI (agy, with agy's own sign-in)
#   2  OpenAI on OpenAI's Codex CLI (codex, with codex's own sign-in)
#   3  Gemini Developer REST API (curl + GEMINI_API_KEY file, Paid Tier)
#
# Gemini Flash-Lite models (gemini-*-flash-lite) and explicit gemini-api:ID
# labels route to the Gemini Developer REST API (wire 3) with the user's own
# API key file; agy's OAuth sign-in is never touched outside agy.
#
# Auto follows the chat provider. A pin (including MUGEN_COMPACTOR before
# the first live choice) alone may cross providers. /compactor auto clears
# the pin and rechecks Gemini availability, without storing the fallback.
#
# Every def is prefixed `cm.`.

type cm.Pick is Data:
  cm.Pick{model: String, effort: String, speed: String}

def cm.pick.model(p: cm.Pick) -> String:
  match p:
    case cm.Pick{m, e, s}:
      m

def cm.pick.effort(p: cm.Pick) -> String:
  match p:
    case cm.Pick{m, e, s}:
      e

def cm.pick.speed(p: cm.Pick) -> String:
  match p:
    case cm.Pick{m, e, s}:
      s

def cm.pick.eq(a: cm.Pick, b: cm.Pick) -> Bool:
  match a b:
    case cm.Pick{ma, ea, sa} cm.Pick{mb, eb, sb}:
      Bool.and(String.eq(ma, mb), Bool.and(String.eq(ea, eb), String.eq(sa, sb)))

def cm.changed(a: cm.Pick, b: cm.Pick) -> Bool:
  Bool.not(cm.pick.eq(a, b))

# A user's saved compactor choice (view.json): unset (before any /compactor
# command: MUGEN_COMPACTOR applies), auto (/compactor auto: follows chat
# vendor, overriding any env), or set (/compactor MODEL: fixed cross-vendor).
type cm.Choice is Data:
  cm.Unset{}
  cm.Auto{}
  cm.Set{pick: cm.Pick}

def cm.is.gapi.prefix(+label: String) -> Bool:
  String.starts_with(label, "gemini-api:")

# Direct Gemini Developer REST API: explicit `gemini-api:ID` or any
# `gemini-*-flash-lite` model (not offered by agy sign-in).
def cm.is.gapi(+label: String) -> Bool:
  Bool.or(cm.is.gapi.prefix(label), Bool.and(String.starts_with(label, "gemini-"), String.contains(label, "-flash-lite")))

def cm.gapi.id.on(pref: Bool, +label: String) -> String:
  match pref:
    case True{}:
      String.drop(label, 11n)
    case False{}:
      label

def cm.gapi.id(+label: String) -> String:
  cm.gapi.id.on(cm.is.gapi.prefix(label), label)

def cm.is.agy(+label: String) -> Bool:
  Bool.and(String.starts_with(label, "gemini-"), Bool.not(cm.is.gapi(label)))

def cm.is.openai(+label: String) -> Bool:
  Bool.or(String.starts_with(label, "gpt-"), String.starts_with(label, "codex-"))

# Wire code: 3 Gemini Developer API, 1 Gemini agy, 2 OpenAI codex, 0 Claude
def cm.wire(+label: String) -> Nat:
  Bool.pick(Nat, cm.is.gapi(label), 3n,
    Bool.pick(Nat, String.starts_with(label, "gemini-"), 1n,
      Bool.pick(Nat, cm.is.openai(label), 2n, 0n)))

# A provider can advance only on an explicit exhaustion error from a
# failed request. Wire 0 (Claude) is terminal: never wrap or retry a
# different account. A manual selection exits the route.
def cm.target(w: Nat) -> Maybe<&2, String>:
  match w:
    case 2n:
      Some{"gemini-4-neon"}
    case 1n:
      Some{"opus-5.5"}
    case _:
      None{}

def cm.next(on: Bool, w: Nat, hit: Bool) -> Maybe<&2, String>:
  match on hit:
    case True{} True{}:
      cm.target(w)
    case _ _:
      None{}

# This is for terminal provider errors, NOT conversation text, stderr
# logs or a context-window/token-size error. 429 alone also means busy.
def cm.quota(+why: String) -> Bool:
  +s = String.to_lower(why)
  +usage = String.contains(s, "usage_limit_reached") || String.contains(s, "usage limit reached") || String.contains(s, "hit your usage limit") || String.contains(s, "exceeded your usage limit")
  +cap = String.contains(s, "quota_exhausted") || String.contains(s, "quota exhausted") || String.contains(s, "quota exceeded") || String.contains(s, "exceeded your current quota")
  +plan = String.contains(s, "model quota limit") || String.contains(s, "hit your session limit") || String.contains(s, "weekly limit reached") || String.contains(s, "hit your token limit")
  usage || cap || plan

# Preferred models, before accounting for the user's available Gemini routes.
def cm.auto(chat_wire: Nat) -> cm.Pick:
  match chat_wire:
    case 1n:
      cm.Pick{"gemini-3.1-flash-lite", "low", "slow"}
    case 2n:
      cm.Pick{"gpt-6-luna", "low", "slow"}
    case 3n:
      cm.Pick{"gemini-3.1-flash-lite", "low", "slow"}
    case _:
      cm.Pick{"haiku-5.5", "high", "slow"}

# Only auto Gemini may adapt. Without the dedicated key or a listed Flash
# use the signed-in chat model at low effort, never an unrelated account.
type cm.Access is Data:
  cm.Paid{}
  cm.AgyFlash{}
  cm.Chat{}

def cm.effective(pinned: Bool, wire: Nat, a: cm.Access, +chat: String, +preferred: cm.Pick) -> cm.Pick:
  match pinned wire a:
    case True{} _ _:
      preferred
    case False{} 1n cm.AgyFlash{}:
      cm.Pick{"gemini-3.8-flash", "low", "slow"}
    case False{} 1n cm.Chat{}:
      cm.Pick{chat, "low", "slow"}
    case _ _ _:
      preferred

# agy models: exact first column only (not a marketing name, high-only
# variant or Flash-Lite REST id).
def cm.listed(lines: List<&2, String>) -> Bool:
  match lines:
    case []:
      False{}
    case +h <> t:
      +id = Maybe.default(&2, String, List.get(&2, String, String.split(h, Chr{9}), 0n), "")
      Bool.or(Bool.or(String.eq(id, "gemini-3.8-flash"), String.eq(id, "gemini-3.8-flash-low")), cm.listed(t))

# The outer Maybe is the right to complete this slot. Even a cancelled
# job (inner None) must not release a replacement's slot.
def cm.accept(current: Bool, line: Maybe<&2, String>) -> Maybe<&2, Maybe<&2, String>>:
  match current:
    case True{}:
      Some{line}
    case False{}:
      None{}

# Default effort when `/compactor MODEL` omits `:effort`
def cm.default.effort(+label: String) -> String:
  Bool.pick(String, Bool.or(String.eq(label, "haiku-5.5"), String.starts_with(label, "claude-haiku")), "high",
    Bool.pick(String, Bool.and(cm.is.openai(label), Bool.not(String.eq(label, "gpt-6-luna"))), "medium", "low"))

def cm.is.auto(+s: String) -> Bool:
  Bool.or(String.eq(s, "auto"), Bool.or(String.eq(s, "default"), String.eq(s, "reset")))

def cm.env.or(env: Maybe<&2, cm.Pick>, chat_wire: Nat) -> cm.Pick:
  match env:
    case Some{e}:
      e
    case None{}:
      cm.auto(chat_wire)

# Precedence: live /compactor Set > live /compactor Auto > MUGEN_COMPACTOR env > auto
def cm.resolve(choice: cm.Choice, env: Maybe<&2, cm.Pick>, chat_wire: Nat) -> cm.Pick:
  match choice:
    case cm.Set{p}:
      p
    case cm.Auto{}:
      cm.auto(chat_wire)
    case cm.Unset{}:
      cm.env.or(env, chat_wire)
