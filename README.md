# Claude Code Push Notifier

![macOS](https://img.shields.io/badge/macOS-13%2B-black?logo=apple)
![shell](https://img.shields.io/badge/shell-bash-1f425f?logo=gnubash&logoColor=white)
![license](https://img.shields.io/badge/license-MIT-green)
![status](https://img.shields.io/badge/status-stable-brightgreen)

Native macOS push notifications for [Claude Code](https://claude.com/claude-code) with a one-click **Resume** button that jumps you straight back into the originating terminal tab (or starts a fresh `claude --resume` if the tab is gone).

> **TL;DR** — Hook `Stop` and `PermissionRequest` → get a native Notification Center banner with the Claude icon, the project name, and the last prompt. Click **Resume** → land back in the exact terminal tab you left. Install in one command via the bundled Claude skill.

<p align="center">
  <img src="assets/example.png" alt="Two stacked macOS notifications: a Permission · Bash request showing the command, and a Done banner showing the user's last prompt" width="520">
</p>

## Why

Out of the box, Claude Code only talks to you inside the terminal. The moment you switch to another window or step away, you miss the signal that Claude finished a task or needs permission. This micro-project:

- hooks `Stop` and `PermissionRequest`;
- shows a native macOS notification with the Claude icon, contextual subtitle, and a sound;
- adds a **Resume** action button — clicking it focuses the original terminal tab when possible, or opens a fresh Terminal.app window running `claude --resume <session_id>` in the project directory.

## What the notification looks like

**Stop** (Claude has finished responding) — title `Claude · <project>`, subtitle `Done`, body is the last user prompt (≤100 chars).

**PermissionRequest** (Claude is asking for permission) — title `Claude · <project>`, subtitle `Permission · <tool_name>`, body is the key field of `tool_input` (≤90 chars).

For common tools (`Bash`, `Edit`, `Write`, `Read`, `Glob`, `Grep`, `WebFetch`, `WebSearch`, `Agent`, `Task`) the script surfaces meaningful fields: command / file path / pattern / URL. For unknown tools — the serialized `tool_input`.

## Click flow

1. Hook fires → `notify-alerter.sh` reads the JSON payload from stdin (async). At the very first line of the script it also captures the **parent terminal's tty** (`ps -o tty= -p $PPID`) and `TERM_PROGRAM` env var — needed later, before any async detachment can reparent the process.
2. `alerter` shows the notification, waits up to 10 minutes for a click.
3. On Resume click, the script tries to focus the **originating terminal**:
   - `TERM_PROGRAM=Apple_Terminal` → AppleScript walks `windows × tabs`, finds the tab whose `tty` matches the captured one, brings the window forward and selects that tab. **No new `claude --resume` is started** — the live session is already in that tab, you just type your next prompt.
   - `TERM_PROGRAM=iTerm.app` → AppleScript walks `windows × tabs × sessions` (so split panes work too), matches `tty`, selects that session and activates iTerm2. Same idea: no new process, you land in the live tab.
   - `TERM_PROGRAM=vscode` → activates VS Code via bundle id (`com.microsoft.VSCode`, then `…VSCodeInsiders`, `…code.oss`, `com.vscodium`). VS Code's AppleScript surface doesn't let us focus a specific terminal panel, so we just bring the app forward — your last-focused integrated terminal comes with it.
   - Anything else, **or the originating window has been closed since** → fallback: a one-shot `~/.claude/tmp/resume-XXXXXX.command` is generated with `cd <cwd> && claude --resume <id>`, `open -a Terminal` launches a fresh Terminal.app window with it. The launcher self-deletes after you exit claude; stale ones (>1 h) are swept on the next run.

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

<details>
<summary><b>C. Manual install (8 steps)</b></summary>

See [TODO.md](TODO.md) — numbered steps from `curl`-ing the alerter binary to a live smoke test. Use this if you want to know exactly what touches your machine, or if you're scripting the install yourself.

</details>

## Compatibility

| Terminal | Notification | Resume click |
|---|---|---|
| **Apple Terminal** | ✅ full | ✅ focuses the exact tab via `tty` match |
| **iTerm2** | ✅ full | ✅ focuses the exact session (works across split panes) via `tty` match |
| **VS Code** integrated terminal | ✅ full | ⚠️ focuses the app, not the specific panel |
| **Ghostty / Warp / kitty / WezTerm** | ✅ full | ↪︎ fallback: spawns a new Terminal.app window with `claude --resume` |
| Originating tab already closed | ✅ full | ↪︎ same fallback |

| macOS | Status |
|---|---|
| 13 Ventura | ✅ tested |
| 14 Sonoma | ✅ tested |
| 15 Sequoia | ✅ works; sender app icon may fall back to default if the bundle id isn't registered in LaunchServices — see Known limitations |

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

- **VS Code focus is app-wide, not panel-specific**: when Resume fires from a VS Code integrated terminal, we can only bring the VS Code app forward — we can't pinpoint a specific terminal panel. The user lands in whichever editor/terminal was last active in the front window.
- **Unknown terminals (Ghostty, Warp, kitty, WezTerm, …)** fall through to the "new Terminal.app window with `claude --resume`" path. They're not detected and not focused. Easy to extend in `notify-alerter.sh` if you need them — pattern is the same as the `Apple_Terminal` / `iTerm.app` branches.
- **Async hook reparenting**: `async: true` hooks may be detached from claude after spawn, so the script captures `$PPID`'s tty in its **first line**, before alerter blocks. If that capture fails (parent already dead), the script falls back to "new Terminal.app window".
- **First trigger**: macOS will prompt for notification permission on the app that delivers (usually Script Editor or Terminal). Without explicit approval — silence.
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
