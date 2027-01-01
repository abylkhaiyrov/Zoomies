# What Zoomies runs and sends

Zoomies has no telemetry, no update check and no account. Out of the box it makes no network request and starts no other
program. The three settings below are off until you turn them on.

## Settings that reach the network

| Setting | What runs | Address | When | Data |
| ------- | --------- | ------- | ---- | ---- |
| **Show Codex Limits** | `codex app-server`, asked for `account/rateLimits/read` over standard input | OpenAI; the `codex` program chooses the host | When you turn it on, then every 5 minutes, and when the panel opens (at most once a minute). Once per account folder. Stopped after 20 s. Not during sleep or on the lock screen | `codex` signs the request with its own sign-in. Zoomies reads back the plan name, used share, window length and reset time |
| **Show Claude Limits** | `claude -p /usage --no-session-persistence --strict-mcp-config --settings '{"disableAllHooks":true}'` | Anthropic; the `claude` program chooses the host | Same schedule. Stopped after 30 s | `claude` uses its own sign-in. Zoomies reads the usage text and keeps the session and weekly shares and reset times |
| **Show External IP** | No program: Zoomies sends one HTTPS GET itself | `https://api.ipify.org` | When the panel opens, at most every 5 minutes. 3 s timeout | The service sees your external IP address and the standard headers macOS adds to a request. It answers with the address |

Zoomies does not read, store or send the tokens of Codex or Claude Code. Those programs are not part of Zoomies and may
make requests of their own, such as refreshing a sign-in or sending their telemetry; their own settings control that.

## Which program is used

Zoomies shows the path in Settings and asks before it starts one for the first time. It takes the first that exists:

- Codex: `/opt/homebrew/bin/codex`, `/usr/local/bin/codex`, `~/.local/bin/codex`, `~/.npm-global/bin/codex`,
  `~/.bun/bin/codex`, `/Applications/Codex.app/Contents/Resources/codex`.
- Claude Code: `~/.local/bin/claude`, `~/.claude/local/claude`, `/opt/homebrew/bin/claude`, `/usr/local/bin/claude`,
  then the newest one bundled with the VS Code, Cursor, Antigravity or Windsurf extension.

## What the program receives from Zoomies

Only these environment variables. Nothing else from the environment of Zoomies is passed on.

| Program | Variables |
| ------- | --------- |
| `codex` | `HOME`, `USER`, `LOGNAME`, `TMPDIR`, `HTTP_PROXY`, `HTTPS_PROXY`, `ALL_PROXY`, `NO_PROXY` and their lower-case forms, `CODEX_HOME` (only for an added account folder), plus a fixed `PATH` and `LANG` |
| `claude` | `HOME`, `USER`, `LOGNAME`, `TMPDIR`, `CLAUDE_CONFIG_DIR` (only for an added account folder), plus a fixed `PATH` and `LANG` |

`claude` is started in the Zoomies folder in `~/Library/Application Support/`.

## Other things you start yourself

| Action | What happens |
| ------ | ------------ |
| **How to add a metric** | Opens the metrics folder and a GitHub page in your browser |
| **Report a Problem** | Opens the GitHub issues page in your browser |
| **Open Activity Monitor** | Opens Activity Monitor |
| **Restart Now** after changing the language | `/bin/sh` waits for Zoomies to quit and opens it again with `/usr/bin/open`. No network |

## What stays on the Mac

Zoomies reads system counters (processor, memory, disk, battery, network byte counters), the files in its own folder and
the settings folders you add. While the panel is open it also reads the names and processor time of your processes
through the system library `libproc`, without administrator rights, so processes of other users, including system
services, stay invisible. The shares shown are of the whole Mac. Nothing of that is stored or sent anywhere.
