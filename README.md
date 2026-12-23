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

## Tabs and widgets

The opened notch has a tab bar. Home, Agents and Alerts come first, and **Menu > Customize tabs** lets you add your own, choose their name, icon and widgets, change their order, or hide them. Agents lists the last steps of every session that is working, and always stays visible, because approvals and questions are answered there.

Widgets: AWS session, CPU and RAM, Claude limits, focus timer, to-dos, calendar, file tray, and clipboard history.

Drag files onto the notch to keep them in the tray, then drag them out or send them by AirDrop. The tray only remembers where each file is: removing one from it never deletes the file, and dragging it out makes a copy.

The clipboard history keeps the last 20 texts and images you copied; click one to copy it again. It starts once you allow it in **System Settings > Privacy & Security**, skips what password managers mark as private, stays in memory only, and is gone when NotchOps quits.

- **Calendar** shows the accounts set up in the macOS Calendar app, after you allow access. A new build may ask for permission again, because local builds have no developer signature.
- **Claude limits** shows the 5-hour and weekly usage that Claude Code sends to the status line command. Your status line script must save its input where NotchOps reads it:

  ```sh
  INPUT="$(cat)"
  CACHE="/tmp/claude-usage-data-$(id -u).json"
  echo "$INPUT" > "$CACHE.tmp" && mv "$CACHE.tmp" "$CACHE"
  ```

 Tabs, to-dos, timer settings and the list of files in the tray are stored only on this Mac.

## Notices

Any local script can show an alert in the notch by writing a JSON file to `~/.notchops/notices/`:

```sh
cat > ~/.notchops/notices/backup.tmp <<'JSON'
{
  "title": "Backup failed",
  "message": "The disk is full",
  "level": "error",
  "url": "https://example.com/logs",
  "expires_at": "2030-01-01T12:00:00Z"
}
JSON
mv ~/.notchops/notices/backup.tmp ~/.notchops/notices/backup.json
```

Only `title` is required. `level` is `info`, `warning` or `error`. Writing to a temporary name first keeps a half-written file from being read. Reuse the same file name to update an alert, and delete the file to clear it. Dismissing an alert in the notch deletes its file. Files over 64 KB are ignored, and only `http` and `https` links open.

## AWS session

After `aws sso login`, the opened notch shows how long the session lasts and warns 15 minutes before it ends. NotchOps reads the expiry dates that the AWS CLI caches under `~/.aws`. It does not keep, log or send the credentials stored next to them. With several SSO accounts, it shows the one that ends last.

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

### Install

`scripts/install.sh` builds the app, copies it to `/Applications`, opens it and turns on **Launch at Login**. Run it again to update; updates keep your Launch at Login choice.

## How it works

On launch, NotchOps adds its hooks to Claude Code's `settings.json` and keeps the previous version in `settings.json.notchops-backup`. The hooks report session state through a Unix socket at `/tmp/notchops.sock`. Turn them off under **Hooks** in the menu.

NotchOps has its own hooks and socket, so it does not change a Vibe Notch installation. Quit Vibe Notch while using NotchOps, because both draw in the notch.

For an isolated run, set `CLAUDE_CONFIG_DIR` and `NOTCHOPS_SOCKET`.

## License

Apache 2.0. See [LICENSE.md](LICENSE.md) and [NOTICE](NOTICE).
