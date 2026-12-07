# usage-import: the fields of a transcript's line that usageimport reads
# (bend/tools/UsageImport.bend, which says what they mean), a tab between
# them; any other line gives nothing (one cut short, as a transcript being
# written ends, too: the lines are read raw, jq -R). $pre: what the work dir's name
# starts with in Claude Code's projects (the agent's or main's name follows).
(try fromjson catch empty)
| (input_filename | split("/") | .[-2] | ltrimstr($pre)) as $who
| if .type == "assistant" and (.message.usage | type) == "object" then
    ["a", (.timestamp // ""), (.sessionId // ""), $who, (.message.id // ""), (.message.model // ""),
     (.message.usage.input_tokens // 0), (.message.usage.cache_read_input_tokens // 0), (.message.usage.cache_creation_input_tokens // 0)]
  elif .type == "user" then
    (.message.content) as $c
    | ["u", (.timestamp // ""), (.sessionId // ""), $who,
       (if ($c | type) == "array" and any($c[]; (.type // "") == "tool_result") then "0" else "1" end),
       (if ($c | type) == "array" and any($c[]; (.type // "") == "text" and ((.text // "") | startswith("Compaction:"))) then "1" else "0" end)]
  elif .type == "api-request-shape" then
    ["s", "", (.sessionId // ""), $who, ((.shape.tools // []) | length | tostring),
     (if any(.shape.system[]?; ((.text? // "") | test("You check a goal\\."))) then "1" else "0" end)]
  else empty end
| @tsv
