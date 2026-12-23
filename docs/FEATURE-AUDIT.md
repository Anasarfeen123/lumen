# Lumen feature audit — first pass

**Date:** 2026-12-19  
**Scope:** shipped features described in [FEATURES.md](FEATURES.md), with extra attention to Halo.  
**Purpose:** distinguish code that exists from behavior that has been shown to work reliably. This is a repository and automated-test review, not a certification of every feature on every supported distribution.

## How to read this audit

- **Test-backed (narrow):** there are automated tests for specific behaviors. This does not establish the whole feature works in a live session.
- **Implemented, unverified:** source and UI paths exist, but this checkout has no meaningful automated coverage for the feature and no successful end-to-end desktop check was available.
- **Dependency- or account-gated:** behavior depends on hardware, external services, credentials, a companion app, or a supported distro setup. Treat it as unverified until tried in that setup.
- **Partial / overstated:** the documentation promises a broader or more dependable experience than the implementation or available evidence supports.
- **Not assessed:** a deeper review or live check is needed before making a claim.

The repo's tests are focused unit and regression tests. They are useful evidence for the named cases, but they are not a full desktop integration suite. Do not read “implemented” as “works properly.”

## Executive summary

Lumen has a substantial amount of real implementation, but confidence is uneven. The strongest evidence is around file-operation safety, selected scripts, and isolated data-handling edge cases. The weakest evidence is for the integrated shell experience: bar and island behavior, notifications, settings, planner, window management, lock flow, and most hardware/service integrations have no end-to-end coverage in this repo.

**Halo should be considered experimental and dependency-gated.** It has a large amount of code (provider routing, settings, context collection, skills, voice, screen/file input, agent tools and companion surfaces), but this checkout has no direct automated tests of conversation flow, provider compatibility, context boundaries, or agent actions. Existing AI tests cover usage/reset parsing and private cache writes, not whether Halo answers reliably. The feature guide and README describe a much broader finished assistant than the evidence justifies.

The public feature guide also has a documentation mismatch: it describes Ollama and Claude as the answer providers, while the current [Ai.qml](../shell/services/Ai.qml) contains several cloud providers, a custom OpenAI-compatible endpoint, and Smart routing. The user-facing claims should be pared back until these paths are checked individually.

## Feature health by area

| Area | First-pass status | Evidence and limits |
|---|---|---|
| Bar, Ribbon, Dynamic Island, devices, tray, Peek, context | **Implemented, unverified** | Components exist under `shell/modules/bar`, `shell/modules/island`, and `shell/services`. No tests in `tests/` exercise the running bar/island lifecycle, real device changes, tray menus, Peek, or multi-monitor behavior. |
| Control centre, Wi-Fi/Bluetooth, sound, brightness, notifications | **Implemented; dependency-gated** | UI and service code exist. Hardware, PipeWire, NetworkManager, BlueZ and notification-daemon behavior is environment-specific. No end-to-end checks in this repo establish the listed interactions. |
| Overview/search, app launch, commands, timers, workspaces, snapshots, switcher, clipboard, emoji, calculator | **Implemented, unverified** | Source exists under `shell/modules/overview`, `switcher`, and service scripts. No automated tests cover search ranking, actions, workspace restoration, clipboard privacy/paste, or live window switching. The 115-shortcut figure in the docs is not evidence of usability or conflict-free bindings. |
| Planner, notes, weather, calendar, agenda, to-dos | **Implemented; integration-dependent** | Planner and notes UI/services exist. Weather requires network/API responses; calendar requires user configuration. No end-to-end tests cover persistence, reminders, sync conflicts, or the full UI. |
| Desktop tools (file queue, copy/move/zip, storage, screenshot editor) | **Test-backed (narrow)** | `tests/test_desktop_tools.py` covers destination collision/symlink handling, atomic moves, cancellation, archive failures and related safety cases. This is the strongest tested product area, but it does not exercise all UI flows or platform file-manager interactions. |
| Lens / screen capture and OCR entry points | **Test-backed (narrow), dependency-gated** | `tests/test_lens.py` checks path containment, cleanup, crop bounds, durable copies and clipboard error handling. It does not validate live capture/OCR quality, compositor permissions, translation, or model handoff. |
| AmazeCC timetable, attendance, marks, exams, study tools | **Test-backed (narrow); external-service-dependent** | `tests/test_amazecc_college.py`, `test_amazecc_retry.py`, and `test_study.py` cover data parsing, cache/fallback behavior, retries and selected study helpers. Login, VTOP/API availability, freshness, all UI pages, notifications, and real timetable correctness remain unverified. |
| Lumen Link, KDE Connect, WhatsApp, Find My | **Dependency-/account-gated; not assessed** | There are integration surfaces and some isolated Find My crypto/replay/ring tests (`test_findmy.py`). Real device pairing, messaging notifications/reply handoff, campus network workarounds, and remote lost-mode flows need live tests. |
| Install | **Checked on clean systems (2026-12-23)** | `install.sh --yes` on fresh Fedora 44 and Arch containers, then the shell started on Quickshell 0.3.2 and reached the welcome screen; the Hyprland config passes `--verify-config` on 0.57.2. `.github/workflows/install.yml` repeats the package and download checks weekly on Fedora and Arch. Not checked: a login on real hardware, Debian and openSUSE beyond a dry run. |
| Backup, cloud backup, recovery, updates, uninstall | **Not assessed end to end** | Scripts and UI exist, but the current test suite does not exercise a full install, restore, cloud transfer, recovery boot, or package-manager update across supported distros. Treat destructive or recovery-related claims as unverified until separately tested. |
| Settings, themes, wallpaper, lock screen, security, power, hardware controls | **Implemented, mostly unverified** | Pages and services exist. `tests/test_qml_controls.py` and `test_qml_popup.py` target selected controls, not the many settings pages or actual system effects. Ten UI tests were skipped in this run because PySide6 was unavailable; the Quickshell popup test timed out. |
| Widgets, desktop visualizer, Drop Zone, captions, Exposé, Snap, PiP, gestures, Halo hands | **Implemented / dependency-gated; not assessed** | Modules and shortcuts exist, but no test coverage in this checkout establishes their end-to-end behavior. Hardware and compositor support varies for captions, gestures, PiP and input automation. |
| Halo text chat with local Ollama (the supported baseline) | **Test-backed** | `tests/test_halo_baseline.py`: streaming, loading states, Ollama's errors, Ollama stopped, answers cut off mid-stream, Stop closing the model's connection, and context only with its chip, through the real `Ai.qml` and `ai.sh` against a mock Ollama; plus an opt-in live check (`LUMEN_LIVE_OLLAMA=1`). The panel's rendering is compile-checked, not driven. |
| Halo cloud providers, Smart, skills, voice, vision, file/PDF input, agent, memory, routines and actions | **Experimental; unverified** | `Ai.qml`, `AiPanel.qml`, settings, scripts and related modules contain broad functionality. No tests in this suite validate prompt-to-response, provider/model compatibility, streamed output, cancellation, context opt-in, safe action confirmation, memory lifecycle, voice or agent plans. Existing `test_ai_usage.py` and `test_claude_status.py` concern quota monitoring only. |
| AI usage and reset reminders | **Test-backed (narrow), provider-data-dependent** | Tests cover parsing, unknown/missing limits, estimated Claude blocks, timestamps and private file permissions. Actual provider metadata availability, notification timing, install of ccusage, and the UI are not covered end to end. |

## Halo: specific first-pass findings

### What is present in code

- Multiple provider paths: local Ollama, several cloud APIs, an OpenAI-compatible custom endpoint, and Smart routing. This is broader than the user guide currently says.
- Context sources and slash skills, including system/project/screen/window/clipboard and selected-file inputs.
- Separate modules/scripts for voice, screen/lens, hands, memory, routing, and agent-style tool use.
- Settings for model/provider and related behavior.

### What is not established

- That each provider works with its current model defaults and request/stream formats.
- That the experience clearly reports missing models, invalid keys, network failures, rate limits, or unsupported vision/audio models.
- That context is collected only when the user expects it across every entry point (panel, voice, overview, island, hands, automation).
- That file/PDF support works across supported formats, sizes, and malformed inputs.
- That agent plans/actions are dependable, recover from partial failure, and consistently require the intended confirmation.
- That voice, captions, screen capture, and hands work on a normal installed desktop without extra setup surprises.
- That Halo is discoverable and useful without creating a large settings/shortcut/feature surface.

**Recommendation for product copy:** describe Halo as an optional experimental assistant, list only the paths verified on a clean install, and avoid presenting the full list of skills and autonomous capabilities as dependable features. A simple text-only path with one supported provider should be the reliability baseline before advertising the rest.

## Automated checks run

Command: `python3 -m unittest discover -s tests -v`

- **79 tests discovered**
- **68 passed**
- **10 skipped** because PySide6 is not installed (offscreen QML checks)
- **1 errored:** `test_reopen_dismiss_focus_exclusivity_and_reduced_motion` timed out after 15 seconds while launching `qs` against a temporary shell. This is inconclusive: it may be an environment/startup issue or a popup defect; it was not a passing UI check.

Passed areas include AI-usage parsing/privacy, AmazeCC data helpers/retry cases, desktop file-operation safety, Find My helper behavior, Lens helper safety, self-update preservation scenarios, and study helpers. See `tests/` for the precise cases.

## Second pass (same day): popup check, Halo baseline

**Popup check.** The timeout did not reproduce: 18 of 18 runs passed in 2–5 s, including 3 under full CPU load. Two likely causes were found and removed. (1) The fixture could hang instead of failing: an exception in a step left its timer running with no exit. Every step is now guarded, the fixture always exits with a status, and the harness reports the last step reached plus known environment problems. (2) The test shell shared the user's D-Bus session and registered a polkit agent there; services it activated could hold the output pipe open after a pass. The shell now runs under a private `dbus-run-session`, its output goes to a file, and its whole process group is killed at the end. A failure or hang now names its step.

**Environment.** This machine's Quickshell (`quickshell-git` 0.2.1) and `python3-pyside6` 6.11.2 were built against Qt 6.11.2 while the system has Qt 6.11.3. Quickshell warns that this "is likely to cause crashes", and PySide6 cannot load at all (a private-ABI symbol is missing), which is why the 10 PySide6 tests skip. The skip message now shows the real import error. `python3-pyside6` 6.11.3 is available from Fedora updates; Quickshell needs a rebuild.

**Halo baseline (local Ollama, text).** Checked, with two bugs fixed in `scripts/ai.sh`:

- *Stop did not stop the model.* Stop signalled only `ai.sh`. The `curl` under it kept the request open, so Ollama, or a billed cloud API, kept generating for up to 5 minutes (15 with an image). `ask` now runs in its own process group and ends the whole group on Stop. The model's connection closes within half a second.
- *An answer cut off mid-stream looked finished.* A dropped connection after some words now reports "lost mid-answer … incomplete" and keeps what arrived.
- Halo's "not ready" message now gives the cause (Ollama not running, no local models, no key, no server address) instead of "Halo isn't ready yet".

Settings → Halo now marks Smart, cloud models, your own server, voice, doing things, hands and memory as experimental. FEATURES.md and the README describe the Ollama text path as the supported setup and list the rest as experimental.

**Defaults narrowed.** New installs now start with Halo's experimental abilities off: the agent, hands, memory in answers, follow-up listening, the watchful doctor, morning brief, "while you were away", evening wrap-up and break nudges. Folder portals in the bar and the AI usage tools (whose background scan ran every two minutes for everyone) are opt-in too. Existing installs keep the values already in their `shell.json`; the two new keys (`folderPortals`, `aiUsageTools`) start off for everyone.

## Integrations in use: KDE Connect, backups, updates (same day)

Checked on the developer's machine against the real services, with "unavailable" simulated without disturbing them (an unreachable D-Bus, a network namespace, stand-in tools).

**Backups: not protecting anything.** The config lists 7 folders but has no drive destination and no daily timer. The Google Drive copy holds only part of `Desktop`, written 2 Nov, and no run ever recorded finishing. Cause, confirmed: Settings ran each backup as a child of the Backup page, so opening another page or closing Settings killed it (reproduced: unloading a page kills its process), nothing recorded the interruption, and the cloud log lived in `/run`, cleared at reboot. Fixed: `backup.sh start` / `cloud-backup.sh start` run detached in their own session, hold a lock (two cloud runs could previously overlap), report `running`, `progress` and `interrupted` in `status`, and keep the cloud log in the state folder. Settings follows a run through `status`, and says when the last one was interrupted. Tests: `tests/test_backup_runs.py`. Also: the `gdrive` remote uses rclone's shared Google client ID, which rclone says is retired during 2026. Settings now warns about it.

**KDE Connect: works; failure states were hidden.** The phone was paired and reachable over Wi-Fi. Not installed: reported correctly. Daemon unreachable: `doctor` said "running" because it only checked for the process. It now requires the daemon to answer, so Settings shows "KDE Connect isn't running" with a Start button. Ring, send clipboard, share, text, pair and unpair were fire-and-forget: the island said "Ringing" or "Clipboard sent" even when it failed. Now success shows only after it happened, and a failure says so. A stopped daemon is restarted by D-Bus activation on the next status call.

**Updates.** Lumen's own update check works online, and offline it says it couldn't reach GitHub. The system check (`updates.sh check`) waited without limit behind another dnf, such as an install left at its y/N prompt, leaving Settings on "Checking…" until the shell restarted. Now it reports another package manager at once, dnf and flatpak calls have time limits, and the Updates service gives up after 12 minutes with an error. Tests: `tests/test_updates_check.py`. Applying updates was not exercised on this machine: the checkout has uncommitted work, and `apply` refuses that by design; `tests/test_self_update.py` covers it in isolation.

**Still not done:** the everyday desktop flow in a real session now has a manual checklist, [DESKTOP-CHECKLIST.md](DESKTOP-CHECKLIST.md), which hasn't been run yet. The integrations still need checks against real services and devices.

## Limits of this pass

- No live interactive desktop or supported hardware matrix was available for this audit.
- No external accounts, VTOP service, local model server, cloud AI keys, phone, WhatsApp session, or backup target were exercised.
- Static source presence is not proof that a feature works from the UI.
- The worktree was already dirty before this audit. Existing edits were left untouched; conclusions describe the visible checkout, which may contain uncommitted behavior.
- This is a triage document, not a line-by-line code review or a promise that all advertised functionality is broken.

## Suggested next audit order

1. **Halo text-only baseline:** one provider, one question/answer, cancellation, clear errors, and opt-in context; then verify each extra provider separately.
2. **Core desktop loop:** login/startup, bar/island, overview/search, notifications, control centre, lock/unlock, settings open/save, logout/restart.
3. **Data and integrations:** planner/notes persistence, AmazeCC freshness and offline mode, KDE Connect, WhatsApp handoff, backup and restore.
4. **Optional surfaces:** Drop Zone, tools, captions/voice, gestures, widgets, PiP, Exposé, Snap and multi-monitor behavior.

Only promote a feature from “unverified” after a reproducible manual check or an automated test demonstrates the user-visible flow and its failure cases.
