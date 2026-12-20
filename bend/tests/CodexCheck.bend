
import Base
import ../Text.bend as T
import ../Json.bend as J
import ../Codex.bend as X
import ../Compactor.bend as Cm

# codex's wire (Codex.bend), pure: its events read as Claude Code's (`codex
# exec --json`'s own lines, as codex 0.177.1 wrote them: an answer in one
# turn, with what the cache gave; our tool, which is not logged here; its
# thoughts; its own web search; a model it has not, said by codex; an error
# of the API's, with its status; a line that is no event of codex's), the
# prompt, the arguments (a thread of its own, the chat's thread, one of the
# summaries', fast, a search, our MCP server), the wrapper's lines, which
# models are OpenAI's, the summaries' model.
# Prints a FAIL line a case that fails, then PASS: n / m.

type C is Data:
  C{name: String, got: String, want: String}

# lines of codex's stdout, read as one run is (Codex.bend cx.read)
def r(ls: List<&2, String>) -> String:
  X.cx.read(T.tx.join(ls, "\n"))

def started() -> String:
  "{\"type\":\"thread.started\",\"thread_id\":\"01a2\"}"

def turn() -> String:
  "{\"type\":\"turn.started\"}"

def said(+id: String, +text: String) -> String:
  "{\"type\":\"item.completed\",\"item\":{\"id\":\"" ++ id ++ "\",\"type\":\"agent_message\",\"text\":\"" ++ text ++ "\",\"phase\":\"final_answer\"}}"

def done() -> String:
  "{\"type\":\"turn.completed\",\"usage\":{\"input_tokens\":13789,\"cached_input_tokens\":11392,\"cache_write_input_tokens\":0,\"output_tokens\":12,\"reasoning_output_tokens\":0}}"

def took() -> String:
  "{\"type\":\"user\",\"uuid\":\"mugen-agy-taken\",\"message\":{\"role\":\"user\",\"content\":[]}}"

def out(+id: String, +text: String) -> String:
  "{\"type\":\"assistant\",\"message\":{\"id\":\"" ++ id ++ "\",\"role\":\"assistant\",\"content\":[{\"type\":\"text\",\"text\":\"" ++ text ++ "\"}]}}"

def res(+text: String) -> String:
  "{\"type\":\"result\",\"subtype\":\"success\",\"is_error\":false,\"result\":\"" ++ text ++ "\",\"api_error_status\":0,\"session_id\":\"01a2\",\"usage\":{\"input_tokens\":2397,\"cache_read_input_tokens\":11392,\"cache_creation_input_tokens\":0,\"output_tokens\":12}}"

def bad(+why: String, +status: String) -> String:
  "{\"type\":\"result\",\"subtype\":\"error\",\"is_error\":true,\"result\":\"" ++ why ++ "\",\"api_error_status\":" ++ status ++ ",\"session_id\":\"01a2\",\"usage\":{\"input_tokens\":0,\"cache_read_input_tokens\":0,\"cache_creation_input_tokens\":0,\"output_tokens\":0}}"

# the API's error as codex says it: a JSON, in a string
def api() -> String:
  "{\\n  \\\"type\\\": \\\"error\\\",\\n  \\\"error\\\": {\\n    \\\"type\\\": \\\"invalid_request_error\\\",\\n    \\\"message\\\": \\\"Invalid value: 'bogus'.\\\"\\n  },\\n  \\\"status\\\": 400\\n}"

def args(+prompt: String, +seed: String, +fast: Bool, +search: Bool, relay: List<&2, J.Json>) -> List<&2, String>:
  X.cx.args("codex", prompt, seed, 0n, "/r/main.cc.system", "/r/main.cc.mcp.out", "gpt-6.3-astra", "high", fast, search, True{}, relay)

def yn(b: Bool) -> String:
  Bool.pick(String, b, "y", "n")

def off() -> String:
  "--disable shell_tool --disable unified_exec --disable apps --disable plugins --disable goals --disable image_generation --disable browser_use --disable browser_use_external --disable computer_use --disable view_image --disable sleep_tool --disable tool_suggest --disable hooks --disable memories --disable multi_agent --disable defer_async_user_messaging --disable pets --disable in_app_browser --disable in_app_chat --disable in_app_local_automation"

def head(+search: String) -> String:
  "codex exec --json --skip-git-repo-check --ignore-user-config --ignore-rules -m gpt-6.3-astra -c sandbox_mode=\"read-only\" -c approval_policy=\"never\" -c project_doc_max_bytes=0 -c model_instructions_file=\"/r/main.cc.system\" -c include_environment_context=false -c include_permissions_instructions=false -c include_apps_instructions=false -c include_collaboration_mode_instructions=false -c web_search=\"" ++ search ++ "\" -c model_reasoning_summary=\"auto\" -c model_reasoning_effort=\"high\""

def cases() -> List<&2, C>:
  [C{"one turn: the message taken, the answer, the result with the cache's share", r([started(), turn(), said("item_0", "hello from luna"), done()]),
    T.tx.join([took(), out("01a2/item_0", "hello from luna"), res("hello from luna")], "\n")},
   C{"two answers: the result has the last", r([started(), turn(), said("item_0", "I look."), said("item_3", "42"), done()]),
    T.tx.join([took(), out("01a2/item_0", "I look."), out("01a2/item_3", "42"), res("42")], "\n")},
   C{"our tool: logged as served", r([started(), turn(),
      "{\"type\":\"item.started\",\"item\":{\"id\":\"item_1\",\"type\":\"mcp_tool_call\",\"server\":\"mugen\",\"tool\":\"shell\",\"arguments\":{\"command\":\"ls\"},\"status\":\"in_progress\"}}",
      "{\"type\":\"item.completed\",\"item\":{\"id\":\"item_1\",\"type\":\"mcp_tool_call\",\"server\":\"mugen\",\"tool\":\"shell\",\"arguments\":{\"command\":\"ls\"},\"result\":{\"content\":[{\"type\":\"text\",\"text\":\"a\"}]},\"status\":\"completed\"}}"]),
    took()},
   C{"thoughts: a thinking block", r([started(), "{\"type\":\"item.completed\",\"item\":{\"id\":\"item_2\",\"type\":\"reasoning\",\"text\":\"**Counting** the lines\"}}"]),
    "{\"type\":\"assistant\",\"message\":{\"id\":\"01a2/item_2\",\"role\":\"assistant\",\"content\":[{\"type\":\"thinking\",\"thinking\":\"**Counting** the lines\"}]}}"},
   C{"thoughts: none said", r([started(), "{\"type\":\"item.completed\",\"item\":{\"id\":\"item_2\",\"type\":\"reasoning\",\"text\":\" \"}}"]), ""},
   C{"codex's web search: a call and its result", r([started(), "{\"type\":\"item.completed\",\"item\":{\"id\":\"ws_1\",\"type\":\"web_search\",\"query\":\"bend lang\"}}"]),
    "{\"type\":\"assistant\",\"message\":{\"id\":\"01a2/ws_1\",\"role\":\"assistant\",\"content\":[{\"type\":\"tool_use\",\"id\":\"01a2/ws_1\",\"name\":\"web_search\",\"input\":{\"query\":\"bend lang\"}}]}}\n"
      ++ "{\"type\":\"user\",\"uuid\":\"\",\"message\":{\"role\":\"user\",\"content\":[{\"type\":\"tool_result\",\"tool_use_id\":\"01a2/ws_1\",\"content\":\"(codex searched the web)\",\"is_error\":false}]}}"},
   C{"codex's web search: what it found, a page opened", r([started(), "{\"type\":\"item.started\",\"item\":{\"id\":\"item_0\",\"type\":\"web_search\",\"call_id\":\"exec-9b\",\"query\":\"\",\"action\":{\"type\":\"other\"}}}",
      "{\"type\":\"item.completed\",\"item\":{\"id\":\"item_0\",\"type\":\"web_search\",\"call_id\":\"exec-9b\",\"query\":\"ghc latest\",\"action\":{\"type\":\"search\",\"query\":\"ghc latest\"},\"results\":[{\"type\":\"text_result\",\"domain\":\"www.haskell.org\",\"ref_id\":\"turn0search0\",\"snippet\":\"GHC\",\"title\":\"GHC 9.14.2 is now available\",\"url\":\"https://www.haskell.org/ghc/blog/x.html\"},{\"type\":\"text_result\",\"ref_id\":\"turn1view0\",\"title\":\"Internal Error\"}]}}"]),
    "{\"type\":\"assistant\",\"message\":{\"id\":\"01a2/item_0\",\"role\":\"assistant\",\"content\":[{\"type\":\"tool_use\",\"id\":\"01a2/item_0\",\"name\":\"web_search\",\"input\":{\"query\":\"ghc latest\"}}]}}\n"
      ++ "{\"type\":\"user\",\"uuid\":\"\",\"message\":{\"role\":\"user\",\"content\":[{\"type\":\"tool_result\",\"tool_use_id\":\"01a2/item_0\",\"content\":\"GHC 9.14.2 is now available https://www.haskell.org/ghc/blog/x.html\\nInternal Error\",\"is_error\":false}]}}"},
   C{"a model codex has not: its words", r([started(), "{\"type\":\"item.completed\",\"item\":{\"id\":\"item_0\",\"type\":\"error\",\"message\":\"Model metadata for `gpt-nonesuch` not found.\"}}", turn(),
      "{\"type\":\"error\",\"message\":\"The 'gpt-nonesuch' model is not supported when using Codex with a ChatGPT account.\"}",
      "{\"type\":\"turn.failed\",\"error\":{\"message\":\"The 'gpt-nonesuch' model is not supported when using Codex with a ChatGPT account.\"}}"]),
    T.tx.join([took(), bad("The 'gpt-nonesuch' model is not supported when using Codex with a ChatGPT account.", "0")], "\n")},
   C{"the API's error: its message and status", r([started(), turn(), "{\"type\":\"error\",\"message\":\"" ++ api() ++ "\"}", "{\"type\":\"turn.failed\",\"error\":{\"message\":\"" ++ api() ++ "\"}}"]),
    T.tx.join([took(), bad("Invalid value: 'bogus'.", "400")], "\n")},
   C{"not signed in: 401", Nat.show(X.cx.code("Not logged in. Run `codex login`.")) ++ " " ++ Nat.show(X.cx.code("unexpected status 401 Unauthorized")) ++ " " ++ Nat.show(X.cx.code("You've hit your usage limit.")), "401 401 0"},
   C{"no event of codex's: as it is", r([started(), "{\"type\":\"mugen_exit\",\"code\":0}", "not json"]), "{\"type\":\"mugen_exit\",\"code\":0}\nnot json"},
   C{"usage: what was sent anew is the rest", J.js.write(X.cx.usage(Maybe.default(&2, J.Json, J.js.read("{\"input_tokens\":18241,\"cached_input_tokens\":17024,\"cache_write_input_tokens\":200,\"output_tokens\":7}"), J.JNull{}))),
    "{\"input_tokens\":1017,\"cache_read_input_tokens\":17024,\"cache_creation_input_tokens\":200,\"output_tokens\":7}"},
   C{"usage: none said", J.js.write(X.cx.usage(J.JObj{[]})), "{\"input_tokens\":0,\"cache_read_input_tokens\":0,\"cache_creation_input_tokens\":0,\"output_tokens\":0}"},
   C{"the state: the thread, then the last answer", X.cx.st.id(X.cx.st("01a2", "a\nb")) ++ "|" ++ X.cx.st.text(X.cx.st("01a2", "a\nb")) ++ "|" ++ X.cx.st.text(X.cx.st.said(X.cx.st("01a2", "a"), " ")), "01a2|a\nb|a"},
   C{"prompt: the texts, a blank line between", X.cx.prompt(["<chat>\n0|user: hi\n</chat>", X.cx.image(), "Turn: hi"]), "<chat>\n0|user: hi\n</chat>\n\n(an image, which mugen can't pass to codex)\n\nTurn: hi"},
   C{"args: no key of the environment's, the wrapper", T.tx.join(List.take(&2, String, args("/r/main.cx.prompt", "", False{}, False{}, []), 10n), " "),
    "-u OPENAI_API_KEY -u CODEX_API_KEY -u CODEX_ACCESS_TOKEN -u OPENAI_BASE_URL sh -c"},
   C{"args: the wrapper's own (the prompt, no seed, the tag, the system prompt, our answers, the chat's thread)", T.tx.join(List.take(&2, String, List.drop(&2, String, args("/r/main.cx.prompt", "", False{}, False{}, []), 11n), 6n), "|"),
    "/r/main.cx.prompt||gpt-6.3-astra:high:slow:plain|/r/main.cc.system|/r/main.cc.mcp.out|0"},
   C{"args: the chat's thread, fast, searching", T.tx.join(List.take(&2, String, List.drop(&2, String, args("/r/main.cx.prompt", "/r/codex", True{}, True{}, []), 11n), 6n), "|"),
    "/r/main.cx.prompt|/r/codex|gpt-6.3-astra:high:fast:search|/r/main.cc.system|/r/main.cc.mcp.out|0"},
   C{"args: a summary's, one of the threads they share", T.tx.join(List.take(&2, String, List.drop(&2, String, X.cx.args("codex", "", "/r/codex", X.cx.slots(), "/r/once.cx.system", "", Cm.cm.pick.model(Cm.cm.auto(2n)), Cm.cm.pick.effort(Cm.cm.auto(2n)), False{}, False{}, False{}, []), 11n), 7n), "|"),
    "|/r/codex|gpt-6-luna:low:slow:plain|/r/once.cx.system||8|codex"},
   C{"args: codex's, no tools", T.tx.join(List.drop(&2, String, args("", "", False{}, False{}, []), 17n), " "), head("disabled") ++ " " ++ off() ++ " -"},
   C{"args: fast, searching, our MCP server", T.tx.join(List.drop(&2, String, args("", "", True{}, True{}, [J.JStr{"-c"}, J.JStr{"relay"}]), 17n), " "),
    head("live") ++ " -c service_tier=\"priority\" " ++ off()
      ++ " -c mcp_servers.mugen.command=\"sh\" -c mcp_servers.mugen.args=[\"-c\",\"relay\"] -c mcp_servers.mugen.default_tools_approval_mode=\"approve\" -c mcp_servers.mugen.tool_timeout_sec=86400 -c mcp_servers.mugen.startup_timeout_sec=120 -"},
   C{"args: thoughts on, their summary asked", yn(String.contains(T.tx.join(args("", "", False{}, False{}, []), " "), "model_reasoning_summary=\"auto\"")), "y"},
   C{"args: thoughts off (and every summary's call), no summary of them asked", yn(String.contains(T.tx.join(X.cx.args("codex", "", "", 0n, "/s", "", "gpt-6-luna", "", False{}, False{}, False{}, []), " "), "model_reasoning_summary=\"none\"")), "y"},
   C{"args: no effort, none asked", yn(String.contains(T.tx.join(List.drop(&2, String, X.cx.args("codex", "", "", 0n, "/s", "", "gpt-6-luna", "", False{}, False{}, False{}, []), 17n), " "), "model_reasoning_effort")), "n"},
   C{"the wrapper: stdin from the prompt's file, a thread of its own with no seed", yn(String.starts_with(X.cx.sh(), "p=$0 d=$1 g=$2 s=$3 m=$4 n=$5\nshift 5\nprog=$1\nshift 2\nif [ -n \"$p\" ]; then exec < \"$p\" || exit 2; fi\nif [ -z \"$d\" ]; then exec \"$prog\" exec --ephemeral \"$@\"; fi\n")), "y"},
   C{"the wrapper: the seed resumed, else a thread of its own", yn(Bool.and(String.contains(X.cx.sh(), "{ \"$prog\" exec resume \"$(cat \"$d/id\")\" \"$@\"; echo $? > \"$d/status\"; } | tee \"$d/out\"\n"), String.ends_with(X.cx.sh(), "fi\nexec \"$prog\" exec --ephemeral \"$@\"\n"))), "y"},
   C{"the wrapper: a thread's lock, the first free of the shared ones", yn(Bool.and(String.contains(X.cx.sh(), "    exec 9> \"$d/once.$i.lock\"\n    if flock -n 9 2> /dev/null; then break; fi\n"), String.contains(X.cx.sh(), "  exec 9> \"$d/main.lock\"\n  flock 9 2> /dev/null\n  d=$d/main\n"))), "y"},
   C{"OpenAI's models", yn(X.cx.is("gpt-6.3-astra")) ++ yn(X.cx.is("gpt-6-luna")) ++ yn(X.cx.is("codex-auto-review")) ++ yn(X.cx.is("opus-5.5")) ++ yn(X.cx.is("gemini-4-carbon")) ++ yn(X.cx.is("")), "yyynnn"},
   C{"Luna by name", Cm.cm.default.effort("gpt-6-luna"), "low"},
   C{"other OpenAI compactors", Cm.cm.default.effort("gpt-6.3-astra"), "medium"},
   C{"the seed's tag", X.cx.tag("gpt-6-luna", "", False{}, False{}) ++ " " ++ X.cx.tag("gpt-6.2-sol", "max", True{}, True{}), "gpt-6-luna::slow:plain gpt-6.2-sol:max:fast:search"}]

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
