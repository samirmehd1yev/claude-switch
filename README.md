# claude-switch

Switch the **Claude desktop app** and the **`claude` CLI** between your accounts with one keystroke. Everything else (settings, skills, plugins, hooks, `CLAUDE.md`, MCP servers, chat history) stays exactly as it is, because it lives on your Mac and isn't tied to an account.

- **Menu bar:** `✳︎ main 3%·81%` shows the active account and its 5-hour and weekly usage. Click it to see every account's usage and pick one.
- **Auto-switch:** when an account reaches its limit, terminal `claude` moves to the account with the most room left. The app gets a notification, or switches too if you allow it. Optionally, it moves back to your preferred account once that account has room again.
- **Limit warning:** a notification when you reach a limit, naming the best account to switch to.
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
| `claude-switch usage [--json]` | 5-hour and weekly usage for each account, with when it was last seen |
| `claude-switch best` | Switch the app and the terminal to the account with the most room left |
| `claude-switch auto [on\|off]` | Turn automatic switching on or off. With no argument, shows the settings and what it would do right now |
| `claude-switch log [N]` | The last N switches: when, from, to, and why (default 20) |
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

### Auto-switch

```bash
claude-switch auto on                              # defaults: 5-hour 90%, week 95%
claude-switch auto on --five-hour 85 --week 90     # your own limits
claude-switch auto on --prefer main,work           # use main first, then work; others only when both are full
claude-switch auto on --app                        # also switch the desktop app automatically (restarts Claude)
claude-switch auto                                 # settings, every account's usage, and what it would do now
claude-switch auto off
```

The menu-bar app checks once a minute (**Auto-switch at usage limits** turns it on or off there too):

- **When the terminal's account reaches a limit,** terminal `claude` moves to the best other account: preferred accounts first, then the most room left. The app keeps running. Restart any running `claude` sessions to pick up the new login.
- **When the app's account reaches a limit,** you get a notification naming the best account, and **Switch to best account** in the menu does it in one click. With `--app`, the app switches by itself. That restarts Claude, which is why it's off by default.
- **Accounts never chosen:** any account that is over either limit, and any account without a saved login for that side (app or terminal), so an automatic switch can never log you out.
- **Moving back:** with `--prefer`, once a preferred account is well under its limits again (20 points under on the 5-hour limit, 5 on the week) and at least 15 minutes have passed since the last automatic move, it moves back.
- **When every account is full,** nothing moves, and the notification says which account frees up first.

Every switch, manual or automatic, is recorded in `~/.claude-switch/switch.log` with the time, the accounts and the reason, and never any tokens. A switch that fails partway puts the previous account back.

### Usage

```
$ claude-switch usage
* main         5-hour  17% (resets 19:00)   week  83% (resets Sat 21:00)   [live Wed 15:58]
  work         5-hour  28%   week  71%   [app Wed 14:18]
```

Usage comes from two sources, and the newer reading wins:

- **Live (`live`):** Anthropic's usage service, the one behind Claude Code's `/usage`, asked with the account's own terminal `claude` login. It's exact and includes reset times. It only works for accounts that are logged in to terminal `claude` (run `/login` once per account) and whose login token hasn't expired yet. `claude-switch` never refreshes tokens; terminal `claude` does that itself whenever you use it. It asks at most every 5 minutes per account, and if the service rate-limits it, it keeps the last reading and waits.
- **App history (`app`):** `plan-usage-history.json`, which the desktop app writes every few hours. No network requests and no tokens. That file only tags samples by organization, so `claude-switch` records when each account becomes active and assigns samples by time. When you switch away from an account, its last reading is kept.

Either way, a reading whose 5-hour window has since reset shows 0%.

## How it works

A switch saves the live login into `~/.claude-switch/<name>/`, closes Claude, puts the target account's login in place and reopens Claude. The login lives in two places:

- **Desktop app:** the `Cookies` database plus the `oauth:tokenCache*` and `lastKnownAccountUuid` keys in `config.json`, under `~/Library/Application Support/Claude/`.
- **CLI:** the `claudeAiOauth` entry inside the `Claude Code-credentials` Keychain item, plus `oauthAccount` in `~/.claude.json`. That Keychain item also holds connector and MCP logins (`mcpOAuth`). Those aren't tied to a Claude account, so they're never swapped and stay shared. Each saved account token is kept in the Keychain as `claude-switch / <name>`.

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
