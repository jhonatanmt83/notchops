# NotchOps

Your Mac's notch as an ops console: Claude Code sessions, approvals and questions without switching windows.

NotchOps is a fork of [Vibe Notch](https://github.com/farouqaldori/vibe-notch) (previously Claude Island) by Farouq Aldori.

## Features

- **Live sessions**: every Claude Code session and what it is doing
- **Status that corrects itself**: the notch checks the session transcript, so a late or lost event does not leave it on "Working"
- **Approvals**: Deny, Allow, or Always (keeps the rule Claude Code suggests; hover to see it)
- **Questions**: answer Claude's questions from the notch
- **Chat history** with Markdown

No analytics and no automatic updates.

## Requirements

- macOS 15.6 or later
- Claude Code
- Python 3

## Build

The Command Line Tools with a macOS 26 SDK are enough. Xcode is optional.

```bash
scripts/build-app.sh
open build/NotchOps.app
```

Run the tests:

```bash
scripts/test.sh
```

## How it works

On launch, NotchOps adds its hooks to Claude Code's `settings.json` and keeps the previous version in `settings.json.notchops-backup`. The hooks report session state through a Unix socket at `/tmp/notchops.sock`. Turn them off under **Hooks** in the menu.

NotchOps has its own hooks and socket, so it does not change a Vibe Notch installation. Quit Vibe Notch while using NotchOps, because both draw in the notch.

For an isolated run, set `CLAUDE_CONFIG_DIR` and `NOTCHOPS_SOCKET`.

## License

Apache 2.0. See [LICENSE.md](LICENSE.md) and [NOTICE](NOTICE).
