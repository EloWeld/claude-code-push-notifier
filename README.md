# Claude Code Push Notifier

Native macOS push notifications for [Claude Code](https://claude.com/claude-code) with a one-click button to jump back into the session via `claude --resume`.

## Why

Out of the box, Claude Code only talks to you inside the terminal. The moment you switch to another window or step away, you miss the signal that Claude finished a task or needs permission. This micro-project:

- hooks `Stop` and `PermissionRequest`;
- shows a native macOS notification with the Claude icon, contextual subtitle, and a sound;
- adds a **Resume** action button — clicking it opens a fresh Terminal.app window and runs `claude --resume <session_id>` in the original project directory.

## What the notification looks like

**Stop** (Claude has finished responding):
```
Claude · <project>
Done
«<last user prompt, ≤100 chars>»
                                                            [Resume]
```

**PermissionRequest** (Claude is asking for permission):
```
Claude · <project>
Permission · <tool_name>
<key tool_input fields, ≤90 chars>
                                                            [Resume]
```

For common tools (`Bash`, `Edit`, `Write`, `Read`, `Glob`, `Grep`, `WebFetch`, `WebSearch`, `Agent`, `Task`) the script surfaces meaningful fields: command / file path / pattern / URL. For unknown tools — the serialized `tool_input`.

## Click flow

1. Hook fires → `notify-alerter.sh` reads the JSON payload from stdin (async).
2. `alerter` shows the notification, waits up to 10 minutes for a click.
3. On click, a one-shot `~/.claude/tmp/resume-XXXXXX.command` is created with `cd <cwd> && claude --resume <id>`.
4. `open -a Terminal` opens a new Terminal.app window and runs the launcher.
5. After you exit claude, the launcher deletes itself; stale ones (>1h) get swept on the next run.

## Dependencies

- **macOS** (uses `osascript` and Terminal.app).
- **[alerter](https://github.com/vjeantet/alerter)** v26.5+ — native CLI for Notification Center with action-button support. **Not in Homebrew** — installs from the release zip.
- **jq** — usually preinstalled, otherwise `brew install jq`.

## Layout

```
claude-code-push-notifier/
├── README.md              this file
├── TODO.md                manual install, step by step
├── hooks-snippet.json     fragment to merge into ~/.claude/settings.json
├── scripts/
│   └── notify-alerter.sh  the wrapper (reads stdin, calls alerter)
├── assets/
│   ├── claude-code-icon.svg   icon source (rounded dark square + Claude glyph)
│   └── claude-code-icon.png   512×512 RGBA, rendered from SVG
└── .claude/
    └── skills/
        └── install-push-notifier/SKILL.md   automated install via Claude
```

## Install

Three options — pick whichever you like.

### A. Via the Claude skill (recommended)

```bash
git clone https://github.com/EloWeld/claude-code-push-notifier
cd claude-code-push-notifier
claude
```

Inside Claude:

```
/install-push-notifier
```

The skill runs preflight checks, asks before each destructive step (downloading the alerter binary, merging into `settings.json`), backs up `settings.json` as `settings.json.bak.<timestamp>`, and offers a smoke test. It's idempotent — safe to re-run for updates.

### B. Bootstrap "let Claude do it all"

In any live Claude session, paste:

```
Clone https://github.com/EloWeld/claude-code-push-notifier into /tmp/, cd into it, and run the install-push-notifier skill.
```

Claude will clone the repo, `cd` into it, pick up the project-scoped skill automatically, and start `/install-push-notifier`. From there it's the same dialog as option A.

### C. Manual

See [TODO.md](TODO.md) — 8 numbered steps from `curl` to a live smoke test.

## Customization

| What | Where | Default |
|---|---|---|
| Icon background color | `assets/claude-code-icon.svg` (`fill` on `<rect>`) | `#2a2a2a` |
| Logo color | same file, `fill` on `<path>` | `#D97757` (Claude orange) |
| Sounds | `notify-alerter.sh`, the `sound` variable per case | `Glass` / `Bottle` |
| Notification timeout | `notify-alerter.sh`, `--timeout 600` | 10 minutes |
| Text length | `notify-alerter.sh`, 2nd arg of `shorten` | 100 (Stop) / 90 (Permission) |
| Separator | `title="Claude · $project_tag"` etc. | `·` |

After editing the SVG, re-render the PNG:

```bash
qlmanage -t -s 512 -o assets assets/claude-code-icon.svg \
  && mv assets/claude-code-icon.svg.png assets/claude-code-icon.png
```

Available macOS sounds live in `/System/Library/Sounds/`.

## Known limitations

- **Same-session id**: Terminal.app can't "focus the specific tab that ran the session". Resume always opens a **new** window. If the previous window is still alive, you'll end up with two tabs pointing at the same session.
- **First trigger**: macOS will prompt for notification permission on the app that delivers (usually Script Editor or Terminal). Without explicit approval — silence.
- **`PermissionRequest` + Resume**: if the hook fires while the original session is still live, the new `--resume` window may briefly contend with the in-flight permission prompt. In practice claude treats it as a regular resume and continues from where it was. If you see duplicates, swap the action for "just activate Terminal" — one line in the script.
- **`alerter` is not in Homebrew**: you have to grab the zip manually (see TODO).
- **macOS Sequoia (15)+**: the sender app icon may be replaced with the default icon if its bundle id isn't registered in LaunchServices. Doesn't affect the `--app-icon` glyph.

## Debugging

```bash
# Test Stop without a live Claude session
echo '{"session_id":"test","cwd":"'"$PWD"'","transcript_path":""}' \
  | bash ~/.claude/scripts/notify-alerter.sh stop

# Test Permission
echo '{"session_id":"test","cwd":"'"$PWD"'","tool_name":"Bash","tool_input":{"command":"rm -rf /"}}' \
  | bash ~/.claude/scripts/notify-alerter.sh permission
```

If nothing shows up — check:

1. `~/.local/bin/alerter --help` runs cleanly;
2. The hook is in `~/.claude/settings.json`: `jq '.hooks.Stop, .hooks.PermissionRequest' ~/.claude/settings.json`;
3. **System Settings → Notifications** — the relevant app is allowed;
4. `Console.app` has no errors from `alerter`.

## License

MIT. Icon shape is based on the public Claude Code glyph at https://lobehub.com/icons/claudecode; the color `#D97757` belongs to Anthropic.
