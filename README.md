# claude-switch

Switch the **Claude desktop app** and the **`claude` CLI** between your accounts with one keystroke. Everything else (settings, skills, plugins, hooks, `CLAUDE.md`, MCP servers, chat history) stays exactly as it is, because it lives on your Mac and isn't tied to an account.

- **Menu bar:** `✳︎ main` shows the active account. Click it to pick another account.
- **Hotkey:** **⌃⌥⌘S** switches to the next account.
- **Shared chats:** Code chats you start on one account show up, and can be continued, on the others.
- **CLI:** `claude-switch`, for scripts and terminals.

macOS only. This is an unofficial tool, not made by Anthropic.

## Install

```bash
git clone https://github.com/samirmehd1yev/claude-switch && cd claude-switch && ./install.sh
```

You need the Swift compiler (`xcode-select --install`). The installer puts the CLI in `~/.local/bin`, the menu-bar app in `~/Applications`, and a LaunchAgent in `~/Library/LaunchAgents` so the app starts at login.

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
| `claude-switch` | Switch to the next saved account |
| `claude-switch NAME` | Switch to a specific account |
| `claude-switch list` | List saved accounts (`*` marks the current one) |
| `claude-switch save NAME` | Save the current login as `NAME` |
| `claude-switch add NAME` | Save the current login, then log out locally so you can log in to a new account |
| `claude-switch share-chats` | Link every account's Code chat list to the current one. New accounts are linked on their next switch |

## How it works

A switch saves the live login into `~/.claude-switch/<current>/`, closes Claude, puts the target account's login in place and reopens Claude. The login lives in three places:

- **Desktop app:** the `Cookies` database plus the `oauth:tokenCache*` and `lastKnownAccountUuid` keys in `config.json`, under `~/Library/Application Support/Claude/`.
- **CLI:** the `Claude Code-credentials` Keychain item and `oauthAccount` in `~/.claude.json`. Each saved copy is kept in the Keychain as `claude-switch / <name>`.

The app never logs out on the server, so saved logins stay valid. If Claude refuses to quit (for example because sessions are running), the switch forces it to close after about 8 seconds. Only one switch runs at a time.

`share-chats` turns `claude-code-sessions/<accountUuid>` into a link to the current account's folder. It merges in any chats first and backs up the original to `~/.claude-switch/.backups/`. The chat transcripts themselves are in `~/.claude/projects`, which every account already shares.

## Caveats

- This relies on the desktop app's internal file layout, which can change in any update. If a switch logs you out, log in again and run `claude-switch save NAME`.
- **Connectors added on claude.ai** (Slack, Linear and so on) belong to each account. Connect them once on each account.
- **Don't use the app's "Log out" button** to switch. It can cancel the saved login on the server. Use `claude-switch` instead.
- Use this only with accounts that are yours.

## Test

```bash
./test.sh   # runs against a fake app folder and throwaway Keychain items; never touches your real login
```

## Uninstall

```bash
./install.sh --uninstall      # saved accounts stay in ~/.claude-switch until you delete it
```

## License

MIT
