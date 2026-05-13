# Manual install

Step-by-step checklist. From zero to working notifications in ~3 minutes.

> Prefer automation? Use the [`/install-push-notifier`](README.md#a-via-the-claude-skill-recommended) skill instead — same steps, but Claude runs them for you with confirmations and a settings.json backup.

## 1. Install `alerter` (~1.7 MB)

```bash
mkdir -p ~/.local/bin
cd /tmp
curl -sL -o alerter.zip https://github.com/vjeantet/alerter/releases/download/v26.5/alerter-26.5.zip
unzip -o alerter.zip
mv alerter ~/.local/bin/
chmod +x ~/.local/bin/alerter
xattr -d com.apple.quarantine ~/.local/bin/alerter 2>/dev/null || true
rm /tmp/alerter.zip
```

Check:

```bash
~/.local/bin/alerter --help | head -3
```

Should print `OVERVIEW: A command-line tool to send macOS user notifications.`

## 2. Install `jq` (if missing)

```bash
command -v jq >/dev/null || brew install jq
```

## 3. Copy the script and icon

From the repo root:

```bash
mkdir -p ~/.claude/scripts ~/.claude/assets ~/.claude/tmp
cp scripts/notify-alerter.sh ~/.claude/scripts/
chmod +x ~/.claude/scripts/notify-alerter.sh
cp assets/claude-code-icon.png ~/.claude/assets/
```

(The SVG is only needed if you plan to re-render the PNG.)

## 4. Wire the hooks into `~/.claude/settings.json`

Open `~/.claude/settings.json` (create it if missing) and **merge** the content of `hooks-snippet.json` into the `"hooks"` section. If `Stop` or `PermissionRequest` already exist — replace them with the ones from the snippet.

Minimal case (no existing settings file):

```bash
cp hooks-snippet.json ~/.claude/settings.json
```

If the file already exists and has other config — open it in an editor and paste the two arrays (`Stop`, `PermissionRequest`) under the `"hooks"` key. Validate:

```bash
jq -e '.hooks.Stop[0].hooks[0].command, .hooks.PermissionRequest[0].hooks[0].command' ~/.claude/settings.json
```

You should see both strings starting with `bash ~/.claude/scripts/notify-alerter.sh ...` printed.

## 5. Smoke test without a live Claude session

```bash
echo '{"session_id":"test","cwd":"'"$PWD"'","transcript_path":""}' \
  | bash ~/.claude/scripts/notify-alerter.sh stop
```

A notification titled `Claude · <current-dir>` with a **Resume** button should appear. The script blocks for up to 10 minutes waiting for a click — dismiss the banner or Ctrl-C the terminal.

## 6. Allow notifications in macOS

On the first trigger, macOS will ask Script Editor (or whichever app is delivering) for notification permission. Allow it:

**System Settings → Notifications** → find `Script Editor` (or `alerter` if it shows up separately) → enable `Allow Notifications` + `Banners` or `Alerts`.

## 7. Reload hooks

Inside a live Claude Code session:

- open `/hooks` (UI command — re-reads the config), or
- just close and re-launch Claude Code.

## 8. End-to-end check

Give Claude a trivial task (e.g. `ls`). When it finishes — you should get a notification showing your last prompt in `«»` quotes with a Resume button. Click it — a fresh Terminal.app window opens in the project dir and runs `claude --resume <id>`.

---

## Optional: backup and git

```bash
# Back up settings.json before editing
cp ~/.claude/settings.json ~/.claude/settings.json.bak

# git init for the repo itself
cd path/to/claude-code-push-notifier
git init && git add -A && git commit -m "init: claude code push notifier"
```

## Uninstall

```bash
rm ~/.claude/scripts/notify-alerter.sh
rm ~/.claude/assets/claude-code-icon.png
rm -rf ~/.claude/tmp/resume-*.command
rm ~/.local/bin/alerter   # only if you installed it just for this
# then remove the Stop/PermissionRequest blocks from ~/.claude/settings.json by hand
```
