# Telegram status updates

`telegram_status.py` posts what the studio is working on to the team Telegram chat, so Nick (and his bots) can follow along. It reads GitHub with the `gh` CLI and sends through Tim's bot.

What it posts:
- First run: one message listing issues labelled `in-progress` and the open PRs.
- After that, only changes: an issue claimed, closed or put down; a PR opened, ready for review, approved, changes requested, merged or closed; and each new `Import and test` result.
- Everything found in one check (every 60 s by default) goes in one message, so a burst of activity is one post, not ten.

It only ever calls Telegram's `sendMessage`. It never calls `getUpdates`, so it does not fight the Claude Code Telegram plugin, which long-polls the same bot.

## Setup (once)

Needs Python 3.10+ and `gh` signed in to GitHub. No packages to install.

1. Bot token. By default the script reads it from the Telegram plugin's own file, `~/.claude/channels/telegram/.env`, so it is never copied. To use another bot, set `TELEGRAM_BOT_TOKEN` in the environment or in the config file below.
2. Chat id. Put it in `~/.config/4th-n-yeet/telegram-status.env` (outside the repo, never commit it):

   ```
   TELEGRAM_STATUS_CHAT_ID=-1234567890
   ```

   `TELEGRAM_STATUS_CHAT_ID` in the environment wins over the file. Group ids start with `-`. The groups the bot is in are listed in `~/.claude/channels/telegram/access.json`.

The state file (what was last posted) lives in `~/.local/state/4th-n-yeet/telegram-status.json`, outside git.

## Running it

From the repo root:

```bash
python3 tools/telegram_status/telegram_status.py --dry-run   # print what it would post, send nothing
python3 tools/telegram_status/telegram_status.py             # check once and post
python3 tools/telegram_status/telegram_status.py --watch     # keep running, check every 60 s
```

`--interval N` changes the gap between checks (at least 30 s). `--reset` forgets the saved state, so the next run posts the "working on now" summary again.

If GitHub or Telegram fails, that check is skipped without saving state, so nothing is lost: the changes go out on the next check.

To keep it running in the background on Linux, a user service works:

```bash
systemd-run --user --unit=4ny-telegram-status python3 "$PWD/tools/telegram_status/telegram_status.py" --watch
```

Stop it with `systemctl --user stop 4ny-telegram-status`.

## Other bots in the chat

Telegram bots do not see messages from other bots by default. For Nick's bots to read these posts in the group, Bot-to-Bot Communication Mode has to be on in BotFather for at least one of the two bots, and to see posts that don't mention them, Nick's bots need to be group admins with Group Privacy Mode off. See Telegram's [bot-to-bot page](https://core.telegram.org/api/bots/bot-to-bot). These posts never reply to anyone, so they can't start a bot reply loop on their own.
