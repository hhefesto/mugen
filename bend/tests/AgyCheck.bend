
import Base
import ../Text.bend as T
import ../Json.bend as J
import ../Agy.bend as Y

# agy's wire (Agy.bend), pure: its events read as Claude Code's (headless
# mode's own examples: a response in one step, a response in deltas, a
# session of two turns; a tool of ours, which is not logged here, and one of
# agy's, which is; an error with its HTTP status; a result with a response
# not done; a line that is no event of agy's), a message as agy takes it
# (text blocks only), the key-only arguments, the workspace's agent
# and MCP config, the status read from agy's words. Prints a FAIL line a
# case that fails, then PASS: n / m.

type C is Data:
  C{name: String, got: String, want: String}

# lines of agy's stdout, read as one run is (Agy.bend ay.read)
def r(ls: List<&2, String>) -> String:
  Y.ay.read(T.tx.join(ls, "\n"))

def su(+body: String) -> String:
  "{\"event\":\"step_update\",\"step_update\":{\"conversation_id\":\"c\"," ++ body ++ "}}"

def init() -> String:
  "{\"event\":\"init\",\"conversation_id\":\"c\",\"init\":{\"cwd\":\"/w\",\"tools\":[\"run_command\"],\"permission_mode\":\"request-review\"}}"

def took() -> String:
  "{\"type\":\"user\",\"uuid\":\"mugen-agy-taken\",\"message\":{\"role\":\"user\",\"content\":[]}}"

def ok(+resp: String) -> String:
  "{\"event\":\"result\",\"result\":{\"conversation_id\":\"c\",\"status\":\"SUCCESS\",\"response\":\"" ++ resp ++ "\",\"duration_seconds\":1.4,\"num_turns\":1,\"usage\":{\"input_tokens\":30384,\"output_tokens\":4,\"thinking_tokens\":0,\"cache_read_tokens\":30214,\"total_tokens\":30388}}}"

def res(+text: String) -> String:
  "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"result\":\"" ++ text ++ "\",\"api_error_status\":0,\"usage\":{\"input_tokens\":170,\"cache_read_input_tokens\":30214,\"cache_creation_input_tokens\":0,\"output_tokens\":4}}"

def out(+id: String, +text: String) -> String:
  "{\"type\":\"assistant\",\"message\":{\"id\":\"" ++ id ++ "\",\"role\":\"assistant\",\"content\":[{\"type\":\"text\",\"text\":\"" ++ text ++ "\"}]}}"

def answer(n: U32, ls: List<&2, String>) -> String:
  Maybe.default(&2, String, Y.ay.answer(n, T.tx.join(ls, "\n")), "(none)")

def cases() -> List<&2, C>:
  [C{"print: only the result", answer(0, [init(), su("\"step_type\":\"agent_response\",\"text_delta\":\"wrong\""), ok("final\\nanswer"), ""]), "final\nanswer"},
   C{"print: no result", answer(0, [init()]), "(none)"},
   C{"print: blank", answer(0, [ok(" \\n")]), "(none)"},
   C{"print: more than one", answer(0, [ok("first"), ok("last")]), "(none)"},
   C{"print: cannot hide an error", answer(0, ["{\"event\":\"result\",\"result\":{\"status\":\"ERROR\",\"response\":\"no\"}}", ok("last")]), "(none)"},
   C{"print: not a frame", answer(0, ["not JSON", ok("last")]), "(none)"},
   C{"print: bad exit", answer(1, [ok("no")]), "(none)"},
   C{"one step", r([init(), su("\"step_index\":0,\"state\":\"DONE\",\"step_type\":\"user_input\""),
      su("\"step_index\":3,\"state\":\"DONE\",\"step_type\":\"agent_response\",\"text_delta\":\"Git rebase rewrites history.\\n\",\"duration_seconds\":6.28"),
      su("\"step_index\":4,\"state\":\"DONE\",\"step_type\":\"checkpoint\""), ok("Git rebase rewrites history.\\n")]),
    T.tx.join([took(), out("c/3", "Git rebase rewrites history.\\n"), res("Git rebase rewrites history.\\n")], "\n")},
   C{"deltas joined", r([su("\"step_index\":0,\"state\":\"DONE\",\"step_type\":\"user_input\""),
      su("\"step_index\":2,\"state\":\"ACTIVE\",\"step_type\":\"agent_response\",\"text_delta\":\"app\""),
      su("\"step_index\":2,\"state\":\"ACTIVE\",\"step_type\":\"agent_response\",\"text_delta\":\"le\""),
      su("\"step_index\":2,\"state\":\"DONE\",\"step_type\":\"agent_response\",\"text_delta\":\" \\n\""), ok("apple \\n")]),
    T.tx.join([took(), out("c/2", "apple \\n"), res("apple \\n")], "\n")},
   C{"two turns", r([su("\"step_index\":0,\"state\":\"DONE\",\"step_type\":\"user_input\""),
      su("\"step_index\":2,\"state\":\"DONE\",\"step_type\":\"agent_response\",\"text_delta\":\"one\""), ok("one"),
      su("\"step_index\":3,\"state\":\"DONE\",\"step_type\":\"user_input\""),
      su("\"step_index\":4,\"state\":\"DONE\",\"step_type\":\"agent_response\",\"text_delta\":\"two\""), ok("two")]),
    T.tx.join([took(), out("c/2", "one"), res("one"), took(), out("c/4", "two"), res("two")], "\n")},
   C{"our tool: logged as served", r([su("\"step_index\":5,\"state\":\"ACTIVE\",\"step_type\":\"tool\",\"tool_name\":\"mcp_mugen_shell\""),
      su("\"step_index\":5,\"state\":\"DONE\",\"step_type\":\"tool\",\"tool_name\":\"mcp_mugen_shell\",\"tool_info\":{\"name\":\"mcp_mugen_shell\",\"parameters\":{\"command\":\"ls\"},\"output\":\"a\"}}"),
      su("\"step_index\":6,\"state\":\"DONE\",\"step_type\":\"tool\",\"tool_name\":\"call_mcp_tool\",\"tool_info\":{\"name\":\"call_mcp_tool\",\"parameters\":{\"ServerName\":\"mugen\",\"ToolName\":\"date\"},\"output\":\"x\"}}")]),
    ""},
   C{"agy's tool: a call and its result", r([su("\"step_index\":7,\"state\":\"DONE\",\"step_type\":\"tool\",\"tool_name\":\"search_web\",\"tool_info\":{\"name\":\"search_web\",\"parameters\":{\"query\":\"bend\"},\"output\":\"found\"}}")]),
    "{\"type\":\"assistant\",\"message\":{\"id\":\"c/7\",\"role\":\"assistant\",\"content\":[{\"type\":\"tool_use\",\"id\":\"c/7\",\"name\":\"search_web\",\"input\":{\"query\":\"bend\"}}]}}\n"
      ++ "{\"type\":\"user\",\"uuid\":\"\",\"message\":{\"role\":\"user\",\"content\":[{\"type\":\"tool_result\",\"tool_use_id\":\"c/7\",\"content\":\"found\",\"is_error\":false}]}}"},
   C{"agy's tool failed", r([su("\"step_index\":8,\"state\":\"DONE\",\"step_type\":\"tool\",\"tool_name\":\"search_web\",\"tool_info\":{\"name\":\"search_web\",\"parameters\":{},\"error\":{\"type\":\"denied\",\"message\":\"not allowed\"}}")]),
    "{\"type\":\"assistant\",\"message\":{\"id\":\"c/8\",\"role\":\"assistant\",\"content\":[{\"type\":\"tool_use\",\"id\":\"c/8\",\"name\":\"search_web\",\"input\":{}}]}}\n"
      ++ "{\"type\":\"user\",\"uuid\":\"\",\"message\":{\"role\":\"user\",\"content\":[{\"type\":\"tool_result\",\"tool_use_id\":\"c/8\",\"content\":\"not allowed\",\"is_error\":true}]}}"},
   C{"an error, its status", r(["{\"event\":\"result\",\"result\":{\"conversation_id\":\"c\",\"status\":\"ERROR\",\"response\":\"\",\"error\":\"agent executor error: Error 429, Message: quota\",\"num_turns\":1,\"usage\":{\"input_tokens\":0,\"output_tokens\":0,\"cache_read_tokens\":0},\"finished_reason\":\"error\"}}"]),
    "{\"type\":\"result\",\"subtype\":\"error\",\"is_error\":true,\"result\":\"agent executor error: Error 429, Message: quota\",\"api_error_status\":429,\"usage\":{\"input_tokens\":0,\"cache_read_input_tokens\":0,\"cache_creation_input_tokens\":0,\"output_tokens\":0}}"},
   C{"an error with no words", r(["{\"event\":\"result\",\"result\":{\"conversation_id\":\"c\",\"status\":\"CANCELED\",\"response\":\"\"}}"]),
    "{\"type\":\"result\",\"subtype\":\"error\",\"is_error\":true,\"result\":\"agy ended: CANCELED\",\"api_error_status\":0,\"usage\":{\"input_tokens\":0,\"cache_read_input_tokens\":0,\"cache_creation_input_tokens\":0,\"output_tokens\":0}}"},
   C{"a response not done at the result", r([su("\"step_index\":2,\"state\":\"ACTIVE\",\"step_type\":\"agent_response\",\"text_delta\":\"half\""), ok("half")]),
    T.tx.join([out("c/end", "half"), res("half")], "\n")},
   C{"a blank response: no output", r([su("\"step_index\":2,\"state\":\"DONE\",\"step_type\":\"agent_response\",\"text_delta\":\" \\n\"")]), ""},
   C{"not agy's: passed on", r(["{\"type\":\"mugen_exit\",\"code\":0}", "not json"]), "{\"type\":\"mugen_exit\",\"code\":0}\nnot json"},
   C{"agy's other events: nothing", r([init(), "{\"event\":\"future_thing\"}", su("\"step_index\":1,\"state\":\"DONE\",\"step_type\":\"error_message\"")]), ""},
   C{"a message: text blocks alone", Y.ay.user([J.JObj{[J.JKv{"type", J.JStr{"text"}}, J.JKv{"text", J.JStr{"view"}}, J.JKv{"cache_control", J.JObj{[J.JKv{"type", J.JStr{"ephemeral"}}]}}]},
      J.JObj{[J.JKv{"type", J.JStr{"image"}}, J.JKv{"source", J.JObj{[]}}]}, J.JObj{[J.JKv{"type", J.JStr{"text"}}, J.JKv{"text", J.JStr{"hi \"you\""}}]}]),
    "{\"event\":\"user\",\"message\":{\"content\":[{\"type\":\"text\",\"text\":\"view\"},{\"type\":\"text\",\"text\":\"hi \\\"you\\\"\"}]}}\n"},
   C{"a message of an image alone", Y.ay.user([J.JObj{[J.JKv{"type", J.JStr{"image"}}]}]),
    "{\"event\":\"user\",\"message\":{\"content\":[{\"type\":\"text\",\"text\":\"(an image, which agy can't take)\"}]}}\n"},
   C{"args: the key's file, its own home, the Gemini API", T.tx.join(List.drop(&2, String, Y.ay.args("agy", "/k/gemini-api-key", "/r/agy", "gemini-4-carbon", "high", "/r/main.agy"), 11n), " "),
    "/k/gemini-api-key agy --input-format stream-json --output-format stream-json --agent mugen --model gemini-4-carbon --effort high --disable-slash-commands --settings "
      ++ "{\"trustedWorkspaces\":[\"/r/main.agy\"],\"permissions\":{\"allow\":[\"mcp(mugen/*)\"],\"deny\":[\"command(*)\",\"write_file(*)\",\"read_file(*)\",\"read_url(*)\",\"execute_url(*)\"]},\"modelProvider\":\"gemini\"}"},
   C{"args: no key nor sign-in of the user's reached", T.tx.join(List.take(&2, String, Y.ay.args("agy", "/k", "/r/agy", "gemini-4-hydrogen", "", "/w"), 10n), " "),
    "-i -S PATH=${PATH} HOME=/r/agy XDG_CONFIG_HOME=/r/agy/.config XDG_DATA_HOME=/r/agy/.local/share XDG_CACHE_HOME=/r/agy/.cache XDG_STATE_HOME=/r/agy/.local/state sh -c"},
   C{"args: no effort, none asked", T.tx.join(List.drop(&2, String, Y.ay.args("agy", "/k", "/h", "gemini-4-hydrogen", "", "/w"), 21n), " "),
    "--disable-slash-commands --settings {\"trustedWorkspaces\":[\"/w\"],\"permissions\":{\"allow\":[\"mcp(mugen/*)\"],\"deny\":[\"command(*)\",\"write_file(*)\",\"read_file(*)\",\"read_url(*)\",\"execute_url(*)\"]},\"modelProvider\":\"gemini\"}"},
   C{"effort: one the model has", T.tx.join([Y.ay.effort("gemini-4-carbon", "xhigh"), Y.ay.effort("gemini-4-carbon", "max"), Y.ay.effort("gemini-4-neon", "max"), Y.ay.effort("gemini-4-hydrogen", "xhigh"),
      Y.ay.effort("gemini-3.1-pro", "medium"), Y.ay.effort("gemini-4-argon", "low"), Y.ay.effort("gemini-4-carbon", ""), Y.ay.effort("gemini-4-carbon", "odd")], ","),
    "high,high,xhigh,xhigh,low,low,,odd"},
   C{"agent", Y.ay.agent("Be terse.", False{}),
    "---\nname: mugen\ndescription: mugen's chat, one that never ends, with mugen's own tools through MCP\nmainAgent: true\nsubagent: false\ntools: [send_message]\ninheritCustomizations: false\ninheritMcp: true\n---\nBe terse.\n"},
   C{"agent: web search", String.take(String.drop(Y.ay.agent("x", True{}), 131n), 34n), "tools: [send_message, search_web]\n"},
   C{"mcp config", Y.ay.mcp([J.JStr{"-c"}, J.JStr{"relay"}], ["shell", "zoom"]),
    "{\"mcpServers\":{\"mugen\":{\"command\":\"sh\",\"args\":[\"-c\",\"relay\"],\"timeoutSeconds\":-1,\"tools\":{\"shell\":{\"eager\":true},\"zoom\":{\"eager\":true}}}}}"},
   C{"status: 400", Nat.show(Y.ay.code("x: Error 400, Message: API key not valid")), "400"},
   C{"status: at the start", Nat.show(Y.ay.code("Error 503")), "503"},
   C{"status: none", Nat.show(Y.ay.code("Authentication required")), "0"},
   C{"status: no number", Nat.show(Y.ay.code("Error reading")), "0"}]

def run(cs: List<&2, C>, +pass: Nat, +n: Nat) -> IO(Unit):
  match cs:
    case []:
      IO.print("PASS: " ++ Nat.show(pass) ++ " / " ++ Nat.show(n))
    case C{+name, +got, +want} <> rest:
      +good = String.eq(got, want)
      do IO<Unit>:
        Unit <- Bool.pick(IO(Unit), good, IO.pure(Unit, Unit{}), IO.print("FAIL " ++ name ++ "\n  got:  " ++ got ++ "\n  want: " ++ want))
        run(rest, Nat.add(pass, Bool.pick(Nat, good, 1n, 0n)), Nat.add(n, 1n))

def main() -> IO(Unit):
  run(cases(), 0n, 0n)
