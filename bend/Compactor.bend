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
# Auto defaults (cm.auto): haiku-5.5 beside Claude and Gemini (agy) so Gemini
# summaries don't burn Antigravity's shared quota on gemini-4-hydrogen at
# 0.4% cache hit; gpt-6-luna beside OpenAI; gemini-2.5-flash-lite beside a
# Gemini API model. A live /compactor choice overrides both MUGEN_COMPACTOR
# and the auto default (cross-vendor); /compactor auto restores the default.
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

# The light auto compactor beside each chat wire (never gemini-4-hydrogen):
# Haiku 5.5 on Claude and Gemini (agy) — 91% prompt cache hit, $0.10/$0.50
# tier, avoiding Antigravity's shared Gemini quota; GPT-6 Luna on OpenAI;
# gemini-2.5-flash-lite on Gemini Developer API.
def cm.auto(chat_wire: Nat) -> cm.Pick:
  match chat_wire:
    case 1n:
      cm.Pick{"haiku-5.5", "high", "slow"}
    case 2n:
      cm.Pick{"gpt-6-luna", "medium", "slow"}
    case 3n:
      cm.Pick{"gemini-2.5-flash-lite", "low", "slow"}
    case _:
      cm.Pick{"haiku-5.5", "high", "slow"}

# Default effort when `/compactor MODEL` omits `:effort`
def cm.default.effort(+label: String) -> String:
  Bool.pick(String, Bool.or(String.eq(label, "haiku-5.5"), String.starts_with(label, "claude-haiku")), "high",
    Bool.pick(String, cm.is.openai(label), "medium", "low"))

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
