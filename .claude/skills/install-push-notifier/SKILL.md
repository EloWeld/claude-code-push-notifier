---
name: install-push-notifier
description: Install Claude Code Push Notifier on this macOS machine — downloads the alerter binary to ~/.local/bin, copies the notifier script and icon into ~/.claude/, and merges Stop + PermissionRequest hooks into ~/.claude/settings.json. Use this skill when the user is inside the claude-code-push-notifier repo and wants to install (or update) the push-notifier persistently. Confirms destructive steps with the user before touching settings.json.
---

# Install Claude Code Push Notifier

You are installing this project on the user's macOS machine. The repo root (current working directory when this skill fires) contains:

- `scripts/notify-alerter.sh`
- `assets/claude-code-icon.png`
- `hooks-snippet.json`
- `README.md`, `TODO.md`

Follow these phases in order. **Confirm with the user before each destructive step** (anything that writes outside the repo).

## Phase 1 — Preflight (no prompts)

Run these checks; if any fails, report and stop.

```bash
uname -s                     # must be Darwin
command -v jq                # must exist
command -v curl              # must exist
command -v unzip             # must exist
test -f scripts/notify-alerter.sh
test -f assets/claude-code-icon.png
test -f hooks-snippet.json
```

If `jq` is missing → tell the user `brew install jq` and stop.
If not macOS → stop with a clear message ("this project is macOS-only").

## Phase 2 — Install alerter (~1.7 MB)

Check if already present and working:

```bash
[ -x "$HOME/.local/bin/alerter" ] && "$HOME/.local/bin/alerter" --help >/dev/null 2>&1 && echo OK
```

If `OK` — skip to Phase 3.

Otherwise tell the user: "I'll download alerter v26.5 from https://github.com/vjeantet/alerter/releases — ~1.7 MB, ok?" and wait for confirmation.

On approval:

```bash
mkdir -p ~/.local/bin
curl -sL -o /tmp/alerter.zip https://github.com/vjeantet/alerter/releases/download/v26.5/alerter-26.5.zip
unzip -o /tmp/alerter.zip -d /tmp/
mv /tmp/alerter ~/.local/bin/
chmod +x ~/.local/bin/alerter
xattr -d com.apple.quarantine ~/.local/bin/alerter 2>/dev/null || true
rm /tmp/alerter.zip
~/.local/bin/alerter --help | head -1
```

Last line should print `OVERVIEW: A command-line tool to send macOS user notifications.`

If `~/.local/bin` isn't in the user's PATH, that's fine — the notifier script references the full path.

## Phase 3 — Copy script + icon

```bash
mkdir -p ~/.claude/scripts ~/.claude/assets ~/.claude/tmp
cp scripts/notify-alerter.sh ~/.claude/scripts/notify-alerter.sh
chmod +x ~/.claude/scripts/notify-alerter.sh
cp assets/claude-code-icon.png ~/.claude/assets/claude-code-icon.png
```

This is overwriting an existing notifier if the user has reinstalled — that's fine and expected.

## Phase 4 — Merge hooks into ~/.claude/settings.json (DESTRUCTIVE)

**Stop here and ask the user**: "I need to add `Stop` and `PermissionRequest` hooks to `~/.claude/settings.json`. Want me to back it up first (recommended) and merge?" — wait for explicit OK.

If `~/.claude/settings.json` exists, check whether either hook is already populated:

```bash
jq '.hooks.Stop // empty, .hooks.PermissionRequest // empty' ~/.claude/settings.json 2>/dev/null
```

If output is non-empty, show the existing config to the user and ask "Replace these with the push-notifier hooks?". If they say no, stop without touching the file.

On approval:

```bash
# Backup
test -f ~/.claude/settings.json && cp ~/.claude/settings.json ~/.claude/settings.json.bak.$(date +%Y%m%d-%H%M%S)

# Create base if missing
test -f ~/.claude/settings.json || echo '{}' > ~/.claude/settings.json

# Merge: replace just Stop and PermissionRequest, preserve everything else
jq --slurpfile s hooks-snippet.json '
  .hooks = (.hooks // {}) |
  .hooks.Stop = $s[0].hooks.Stop |
  .hooks.PermissionRequest = $s[0].hooks.PermissionRequest
' ~/.claude/settings.json > /tmp/settings.json.new
mv /tmp/settings.json.new ~/.claude/settings.json

# Validate
jq -e '.hooks.Stop[0].hooks[0].command, .hooks.PermissionRequest[0].hooks[0].command' ~/.claude/settings.json
```

If the validation step fails, restore from the backup and report the error.

## Phase 5 — Smoke test (optional, ask)

Ask: "Run a quick test notification now? It'll appear for ~4 seconds, you don't have to click anything."

If yes — fire a 4-second test, then cleanup:

```bash
echo "{\"session_id\":\"install-test\",\"cwd\":\"$PWD\",\"transcript_path\":\"\"}" \
  | "$HOME/.local/bin/alerter" \
      --title "Claude · install-test" \
      --subtitle "Done" \
      --message "Install OK" \
      --sound Glass \
      --actions Resume \
      --timeout 4 \
      --app-icon "$HOME/.claude/assets/claude-code-icon.png" \
      --json >/dev/null 2>&1
```

First run will trigger a macOS permission prompt for the sending app (usually Script Editor). Tell the user: "macOS will probably ask permission for Script Editor — allow it in System Settings → Notifications so future notifications go through."

## Phase 6 — Reload hooks

Tell the user: "Done. Reload hooks by opening `/hooks` once (it re-reads `settings.json`), or just restart Claude Code. The notifier won't fire in *this* session until then."

## Phase 7 — Summary

Print a concise summary:

```
Installed:
  ~/.local/bin/alerter
  ~/.claude/scripts/notify-alerter.sh
  ~/.claude/assets/claude-code-icon.png
  ~/.claude/settings.json  (Stop + PermissionRequest hooks)

Backup (if existed):
  ~/.claude/settings.json.bak.<timestamp>

Next:
  /hooks   (reload)
  or restart Claude Code
```

Point at README.md for customization, TODO.md for uninstall.

## Safety rules

- Never use `--no-verify` or skip git hooks (this skill doesn't commit anyway).
- Never modify `settings.json` without backup + explicit user OK.
- Never download or run a binary the user hasn't OK'd.
- If anything fails mid-install, stop immediately and explain — don't try to "fix" by guessing.
- Idempotent: re-running the skill should be safe (overwrites are explicit, settings backed up, alerter check skips on success).
