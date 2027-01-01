# Drops a Stop that only pauses for background work; turns one that asks the user something into a question.
def asks:
  gsub("```[\\s\\S]*?```"; "") | gsub("`[^`\n]*`"; "")
  | [splits("\n[ \t]*\n") | select(test("\\S"))]
  | (length - 1) as $last
  | ([range($last; 0; -1) as $i | select(.[$i] | test("\\A(\\s*([-*]|[0-9]+[.)])\\s|[ \t]{2,})") | not) | $i] | first // 0) as $start
  | any(.[$start:][]; test("\\?([\\s*_)\"'\\]]|\\z)"));

if .hook_event_name != "Stop" then .
elif (.last_assistant_message // "") | asks then
  .hook_event_name = "Notification" | .notification_type = "elicitation_dialog"
elif ((.background_tasks // []) + (.session_crons // [])) != [] then empty
else . end
