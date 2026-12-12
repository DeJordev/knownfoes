# Changelog

All notable changes to Known Foes are recorded here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.0] - 2026-12-12

### Added

- Records your open-world killing blows on Known Enemies silently, with no alert, sound or chat message. Kills of other players, kills by group members and kills in instances are not recorded.
- History list now has separate Deaths and Kills columns, and the encounter detail shows each entry's outcome in words (`Death` or `Kill`), with streaks counted on deaths only.
- Summary overview card, lone Recognition Alerts, unit tooltips and `/knownfoes stats` now show your kills alongside your deaths.
- Known Foes saved data migrates automatically from schema v2 to v3, keeping all existing encounters, mutes and notes.

### Changed

- History list sorts by `Deaths` instead of combined encounter count, while `Last encounter` reflects the newest death or kill.
- Nemesis, top killers, recent deaths, deadliest zones, streaks and minimap tooltip activity stay death-only.
- Updated all 11 shipped locales (`enUS`/`enGB`, `esES`, `esMX`, `deDE`, `frFR`, `itIT`, `ptBR`, `ruRU`, `koKR`, `zhCN`, `zhTW`) for the new kill labels and strings.

## [0.1.0]

First release, for World of Warcraft: Forever.

### Added

- Records each open-world death to an enemy player: time, zone, your character and level, and the enemy's name, class, race and level.
- When the game does not name the killer, lists the enemy players seen in the last minute so you can pick one or record nothing.
- Shows an alert when a recorded enemy player comes into view (grouping enemies seen together and marking your Nemesis), with configurable cooldown and duration; during combat alerts wait until combat ends.
- `/knownfoes` (and a bindable key under **Known Foes** in Keybindings) opens a searchable, sortable history with a four-card summary header, per-enemy encounter details, death streaks, coloured level gaps, personal notes, and mute/delete controls.
- Adds an optional encounter summary line to unit tooltips for Known Enemies.
- A minimap button (shown by default and compatible with minimap button collectors) and addon compartment entry open the history and settings and show a summary on hover.
- Killer class, race and level come from recent sightings when available; later sightings fill in missing class and race while keeping the original encounter level.
- A Known Foes category in Settings: per-character alert toggle, sound toggle and sound choice, taskbar flash, unit tooltip toggle, alert cooldown and duration, draggable alert with inline Lock / right-click to lock, sample alert, minimap button toggle, muted list and full reset.
- Slash subcommands: `/knownfoes help`, `stats`, `mute <name>`, and `unmute <name>`.
- Nothing is recorded in instances, and nothing is ever sent out of the client.
- Localised for `enUS`/`enGB`, `esES`, `esMX`, `deDE`, `frFR`, `itIT`, `ptBR`, `ruRU`, `koKR`, `zhCN`, and `zhTW`.
