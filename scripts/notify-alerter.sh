#!/usr/bin/env bash
# Stop / PermissionRequest hook → alerter notification with "Resume" action.
#
# On Resume click, the script tries to FOCUS the originating terminal:
#   - Apple Terminal.app — finds the tab by tty and brings it forward.
#   - iTerm2 — finds the session by tty across windows × tabs × splits.
#   - VS Code integrated terminal — activates the VS Code app.
#   - Anything else / window already closed — falls back to a fresh Terminal.app
#     window running `cd <cwd> && claude --resume <session_id>`.
#
# Usage:
#   notify-alerter.sh stop        (default)
#   notify-alerter.sh permission

set -uo pipefail

ALERTER="$HOME/.local/bin/alerter"
ICON="$HOME/.claude/assets/claude-code-icon.png"

# ─── Capture parent terminal context AT HOOK START ────────────────────────
# (must happen before any blocking ops — async hooks can be reparented to 1)
CAPTURED_TTY=""
_tty=$(ps -o tty= -p "$PPID" 2>/dev/null | tr -d ' \t')
if [[ -n "$_tty" && "$_tty" != "?" && "$_tty" != "??" ]]; then
  CAPTURED_TTY="/dev/$_tty"
fi
CAPTURED_TERM="${TERM_PROGRAM:-}"

# ─── Parse hook payload ───────────────────────────────────────────────────
input="$(cat)"
session_id=$(printf '%s' "$input" | jq -r '.session_id // empty')
cwd=$(printf '%s' "$input" | jq -r '.cwd // empty')
transcript=$(printf '%s' "$input" | jq -r '.transcript_path // empty')

project_tag=$(basename "${cwd:-?}")

# Shorten + collapse whitespace + replace $HOME with ~
shorten() {
  local s="$1" n="${2:-80}"
  s="${s//$HOME/\~}"
  s=$(printf '%s' "$s" | tr '\n\t' '  ' | sed 's/  */ /g; s/^ //; s/ $//')
  if (( ${#s} > n )); then
    s="${s:0:$((n-1))}…"
  fi
  printf '%s' "$s"
}

# ─── Build notification content per mode ──────────────────────────────────
case "${1:-stop}" in
  permission)
    sound="Bottle"
    tool_name=$(printf '%s' "$input" | jq -r '.tool_name // "?"')
    details=$(printf '%s' "$input" | jq -r '
      .tool_input as $i |
      if   .tool_name == "Bash"          then ($i.command // "")
      elif .tool_name == "Edit"          then ($i.file_path // "")
      elif .tool_name == "MultiEdit"     then ($i.file_path // "")
      elif .tool_name == "Write"         then ($i.file_path // "")
      elif .tool_name == "Read"          then ($i.file_path // "")
      elif .tool_name == "NotebookEdit"  then ($i.notebook_path // "")
      elif .tool_name == "Glob"          then ($i.pattern // "")
      elif .tool_name == "Grep"          then "/" + ($i.pattern // "") + "/ " + ($i.path // "")
      elif .tool_name == "WebFetch"      then ($i.url // "")
      elif .tool_name == "WebSearch"     then ($i.query // "")
      elif .tool_name == "Agent"         then (($i.subagent_type // "") + " — " + ($i.description // ""))
      elif .tool_name == "Task"          then (($i.subagent_type // "") + " — " + ($i.description // ""))
      else ($i | tostring) end
    ' 2>/dev/null)
    title="Claude · $project_tag"
    subtitle="Permission · $tool_name"
    msg=$(shorten "$details" 90)
    [[ -z "$msg" ]] && msg="—"
    ;;
  *)
    sound="Glass"
    title="Claude · $project_tag"
    last_prompt=""
    if [[ -n "$transcript" && -f "$transcript" ]]; then
      last_prompt=$(jq -r '
        select(.type=="user" and (.message.content|type=="string"))
        | .message.content
      ' "$transcript" 2>/dev/null | tail -1)
    fi
    subtitle="Done"
    if [[ -n "$last_prompt" ]]; then
      msg="«$(shorten "$last_prompt" 100)»"
    else
      msg="Back to you"
    fi
    ;;
esac

# Fallback: no alerter or no session info → plain osascript, no button
if [[ ! -x "$ALERTER" || -z "$session_id" || -z "$cwd" ]]; then
  osascript -e "display notification \"$msg\" with title \"$title\" subtitle \"$subtitle\" sound name \"$sound\"" >/dev/null 2>&1 || true
  exit 0
fi

icon_args=()
[[ -f "$ICON" ]] && icon_args=(--app-icon "$ICON")

result=$("$ALERTER" \
  --title "$title" \
  --subtitle "$subtitle" \
  --message "$msg" \
  --sound "$sound" \
  --actions "Resume" \
  --timeout 600 \
  "${icon_args[@]}" \
  --json 2>/dev/null) || exit 0

choice=$(printf '%s' "$result" | jq -r '.activationValue // empty')
[[ "$choice" == "Resume" ]] || exit 0

# ─── Resume strategies ────────────────────────────────────────────────────

# Focus Terminal.app tab by tty. Returns 0 on success.
focus_terminal_app_tty() {
  [[ -z "$CAPTURED_TTY" ]] && return 1
  local out
  out=$(FOCUS_TTY="$CAPTURED_TTY" osascript <<'APPLESCRIPT' 2>/dev/null
tell application "Terminal"
  set targetTTY to (system attribute "FOCUS_TTY")
  repeat with w in windows
    repeat with t in tabs of w
      try
        if (tty of t) is targetTTY then
          set frontmost of w to true
          set selected of t to true
          activate
          return "ok"
        end if
      end try
    end repeat
  end repeat
  return "notfound"
end tell
APPLESCRIPT
)
  [[ "$out" == "ok" ]]
}

# Focus iTerm2 session by tty (matches across windows × tabs × splits). Returns 0 on success.
focus_iterm2_tty() {
  [[ -z "$CAPTURED_TTY" ]] && return 1
  local out
  out=$(FOCUS_TTY="$CAPTURED_TTY" osascript <<'APPLESCRIPT' 2>/dev/null
tell application "iTerm"
  set targetTTY to (system attribute "FOCUS_TTY")
  repeat with w in windows
    repeat with t in tabs of w
      repeat with s in sessions of t
        try
          if (tty of s) is targetTTY then
            tell s to select
            activate
            return "ok"
          end if
        end try
      end repeat
    end repeat
  end repeat
  return "notfound"
end tell
APPLESCRIPT
)
  [[ "$out" == "ok" ]]
}

# Activate any installed VS Code variant. Returns 0 on success.
focus_vscode() {
  local bid
  for bid in com.microsoft.VSCode com.microsoft.VSCodeInsiders com.visualstudio.code.oss com.vscodium; do
    if osascript -e "tell application id \"$bid\" to activate" 2>/dev/null; then
      return 0
    fi
  done
  return 1
}

# Last resort: open a new Terminal.app window and run `claude --resume`.
open_new_terminal_with_resume() {
  mkdir -p "$HOME/.claude/tmp"
  local launcher
  launcher=$(mktemp "$HOME/.claude/tmp/resume-XXXXXX")
  mv "$launcher" "$launcher.command"
  launcher="$launcher.command"
  cat > "$launcher" <<EOF
#!/bin/zsh
cd $(printf '%q' "$cwd")
claude --resume $(printf '%q' "$session_id")
rm -f "\$0"
EOF
  chmod +x "$launcher"
  open -a Terminal "$launcher"
  find "$HOME/.claude/tmp" -name 'resume-*.command' -mmin +60 -delete 2>/dev/null || true
}

# ─── Dispatch based on captured TERM_PROGRAM ──────────────────────────────
case "$CAPTURED_TERM" in
  Apple_Terminal)
    focus_terminal_app_tty || open_new_terminal_with_resume
    ;;
  iTerm.app)
    focus_iterm2_tty || open_new_terminal_with_resume
    ;;
  vscode)
    focus_vscode || open_new_terminal_with_resume
    ;;
  *)
    open_new_terminal_with_resume
    ;;
esac
