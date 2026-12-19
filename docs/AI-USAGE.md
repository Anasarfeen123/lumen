# AI usage and reset reminders

Off by default. Turn it on in **Settings → Halo → General → AI usage and reset reminders**, or search for **AI usage & reset reminders** (opening it turns it on). Until then nothing scans in the background and the Tools page is hidden. Then open **Tools → AI usage**.

The main shell checks local reset metadata every two minutes and refreshes
ccusage reports every five minutes. It sends one notification 5 minutes before
a reset time and one when that time arrives. Choose 5, 15 or 30 minutes with the
lead-time button. Disable all reminders with the notification button.

## Sources and accuracy

- **Codex:** the latest `token_count.rate_limits` metadata retained in local
  session/archived-session JSONL logs. Primary and secondary windows use the
  provider's recorded reset timestamp, percentage and duration. Old snapshots
  are labelled; this monitor does not query or sign into the account remotely.
- **Claude Code:** its documented status-line input provides both `five_hour`
  and `seven_day` account-limit percentages and reset timestamps. The local
  `claude-usage-status.py` bridge stores only these fields, with mode 600, and
  prints a compact quota line. No login token or OAuth endpoint is used. Until
  Claude has supplied real five-hour data, a ccusage activity-block estimate can
  be shown and is labelled explicitly. Missing weekly data stays unknown.
- **Other limits:** enter the provider name and a future local date/time
  (`YYYY-MM-DD HH:MM`). This works for Claude weekly limits and other services
  where a trustworthy reset timestamp is not recorded locally.
- **Usage totals:** offline ccusage daily reports across detected supported
  coding CLIs, including cached tokens. Local totals need not equal account-wide
  usage. No subscription allowance is inferred from token totals.

Reaching a recorded reset time does not prove the provider has restored your
allowance. Notifications never consume banked resets, redeem credits, change
limits, run model requests or send account messages.

## Install

The requested ccusage version is pinned to **20.0.47**. Its normal location is
`~/.local/share/lumen/ccusage`, separate from system packages. To install it on
another machine, explicitly run `scripts/install-ccusage.sh`. Runtime reads use
`--offline`; they never install packages or fetch pricing. A preinstalled
`ccusage` on PATH or `LUMEN_CCUSAGE_BIN` can also be used.

The helper reads only rate-limit fields from Codex records and exports no
prompts, responses or credentials. Snapshots, manual reminders and notification
history are stored under `~/.local/state/lumen/ai-usage*.json`. Python-written
snapshots use mode 600.

Sources:
- https://github.com/ccusage/ccusage
- https://ccusage.com/guide/blocks-reports
- https://ccusage.com/guide/codex/
- https://learn.chatgpt.com/docs/app-server (account rate-limit fields)

## Sync fixes included

Weather refreshes are deferred until a newly selected city is readable from the
settings adapter, with an explicit startup refresh. Concurrent refreshes are
coalesced; stale responses from a previous city are discarded. Invalid and
incomplete forecasts show errors without being presented as successful data.

AmazeCC retries a dropped/reset connection or temporary server error once, with a one-second delay. It
never retries rejected credentials, captcha errors or rate limits. A persistent
VTOP outage is still an upstream failure; cached academic data is retained.

## Five-hour and weekly views

The panel always has separate **Claude Code · 5-hour**, **Claude Code · Weekly**,
**Codex · 5-hour** and **Codex · Weekly** cards. Each real window shows percentage
used, countdown, reset date and observation time. A missing window is labelled
**Not reported yet**, never zero. Provider quota weeks and ccusage's calendar-week
token report are separate.

The Claude bridge is configured as the local `statusLine` command in
`~/.claude/settings.json` without changing other settings. Claude reloads it
automatically. Real limits appear after an API response has supplied account
metadata. Existing custom status lines are never overwritten. Removing that
`statusLine` field disconnects the bridge. A private settings backup is kept in
Lumen's state backup directory.

Official bridge schema: https://code.claude.com/docs/en/statusline
