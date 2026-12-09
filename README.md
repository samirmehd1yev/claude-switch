# claude-switch

Switch the **Claude desktop app** and the **`claude` CLI** between your accounts with one keystroke. Everything else (settings, skills, plugins, hooks, `CLAUDE.md`, MCP servers, chat history) stays exactly as it is, because it lives on your Mac and isn't tied to an account.

- **Menu bar:** `✳︎ main` shows the active account. Click it to pick another account.
- **Hotkey:** **⌃⌥⌘S** switches to the next account.
- **Both at once:** keep the app on one account and the terminal on another (`--cli`). The menu bar then shows `✳︎ main · ⌨ work`.
- **Shared chats:** Code chats you start on one account show up, and can be continued, on the others.

macOS only. This is an unofficial tool, not made by Anthropic.

## Install

**Homebrew:**

```bash
brew install samirmehd1yev/tap/claude-switch && claude-switch menubar
```

**From source:**

```bash
git clone https://github.com/samirmehd1yev/claude-switch && cd claude-switch && ./install.sh
```

Either way you need the Swift compiler for the menu-bar app (`xcode-select --install`). `claude-switch menubar` builds the app into `~/Applications` and adds a LaunchAgent so it starts at login.

To update, run `claude-switch update`. It uses `brew upgrade` for Homebrew installs and installs the latest release otherwise.

## Set up (once)

```bash
claude-switch save main      # name the account you're logged into now
claude-switch add work       # Claude restarts logged out → log in with your other account
claude-switch share-chats    # optional: show the same chat list on every account
```

If you use the `claude` CLI, run `/login` there once for each account. After that, every switch swaps the CLI login too.

## Commands

| Command | What it does |
|---|---|
| `claude-switch` | Switch the app and the terminal to the next saved account |
| `claude-switch NAME` | Switch both to `NAME` |
| `claude-switch --cli [NAME]` | Switch only the terminal `claude` login. The app keeps running |
| `claude-switch list` | List saved accounts (`*` = app, `>` = terminal) |
| `claude-switch save NAME` | Save the current login as `NAME` |
| `claude-switch add NAME` | Save the current login, then log out locally so you can log in to a new account |
| `claude-switch share-chats` | Link every account's Code chat list to the current one. New accounts are linked on their next switch |
| `claude-switch menubar [remove]` | Build and start the menu-bar app, or remove it |
| `claude-switch update` | Install the latest release |

### Using two accounts at the same time

The app can only be logged in to one account at a time, but the terminal `claude` login is separate:

```bash
claude-switch --cli work    # app stays on main, terminal claude now uses work
```

Restart any running terminal `claude` sessions afterwards so they pick up the new login. A normal `claude-switch NAME` puts both back on the same account.

## How it works

A switch saves the live login into `~/.claude-switch/<name>/`, closes Claude, puts the target account's login in place and reopens Claude. The login lives in two places:

- **Desktop app:** the `Cookies` database plus the `oauth:tokenCache*` and `lastKnownAccountUuid` keys in `config.json`, under `~/Library/Application Support/Claude/`.
- **CLI:** the `Claude Code-credentials` Keychain item and `oauthAccount` in `~/.claude.json`. Each saved copy is kept in the Keychain as `claude-switch / <name>`.

The app never logs out on the server, so saved logins stay valid. If Claude refuses to quit (for example because sessions are running), the switch forces it to close after about 8 seconds. Only one switch runs at a time.

`share-chats` turns `claude-code-sessions/<accountUuid>` into a link to the current account's folder. It merges in any chats first and backs up the original to `~/.claude-switch/.backups/`. The chat transcripts themselves are in `~/.claude/projects`, which every account already shares.

## Caveats

- This relies on the desktop app's internal file layout, which can change in any update. If a switch logs you out, log in again and run `claude-switch save NAME`.
- **Connectors added on claude.ai** (Slack, Linear and so on) and **artifacts** belong to each account. Connect connectors once on each account. To use an artifact on both accounts, share it with your other account using its Share button.
- **Don't use the app's "Log out" button** to switch. It can cancel the saved login on the server. Use `claude-switch` instead.
- Use this only with accounts that are yours.

## Test

```bash
./test.sh   # runs against a fake app folder and throwaway Keychain items; never touches your real login
```

## Uninstall

```bash
./install.sh --uninstall                                      # from-source install
claude-switch menubar remove && brew uninstall claude-switch  # Homebrew
```

Saved accounts stay in `~/.claude-switch` until you delete that folder.

## License

MIT
