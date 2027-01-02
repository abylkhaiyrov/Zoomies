# AI limits

Zoomies shows how much of your Codex and Claude Code limits is used and when each window resets. It never asks you to
sign in and never stores a password or token: you sign in inside Codex or Claude Code themselves.

The first time you turn a limits setting on, Zoomies shows the full path of the program it found, the exact command,
how often it runs and who it contacts. Cancel leaves the setting off. Settings always show the program in use. What each
program receives from Zoomies is listed in [privacy.md](privacy.md).

## Codex

Turn on **Settings → Codex Limits → Show Codex Limits**. Zoomies starts `codex app-server`, calls
`account/rateLimits/read` and exits it. That method is marked experimental by Codex and may change. Zoomies reads it at
most once a minute while the panel is open and every five minutes otherwise.

For another account, sign in to it with its own settings folder and add that folder in Settings:

```sh
CODEX_HOME="$HOME/.codex-work" codex login
```

## Claude Code

Turn on **Settings → Claude Code Limits → Show Claude Limits**. Zoomies runs `claude -p "/usage"` and reads the session
and weekly lines of its answer. No prompt is sent to a model. It uses `claude` from your `PATH` locations or the one
bundled with the VS Code, Cursor, Windsurf or Antigravity extension, so a terminal install is not required.

The answer is text meant for people, so a new Claude Code release can change it. Zoomies then shows that it could not
read the limits.

For another account, sign in with its own settings folder and add that folder in Settings:

```sh
CLAUDE_CONFIG_DIR="$HOME/.claude-work" claude
```

Zoomies does not read Claude credentials: Anthropic
[does not permit third-party apps](https://code.claude.com/docs/en/legal-and-compliance) to collect them.

## Speed source

Each account can drive the runner: choose it under **Speed Source**. The runner uses the fullest window of that account.

## Not supported yet

Gemini (including models in Antigravity) and Grok.
