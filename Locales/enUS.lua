-- English strings: the source locale. Every user-facing string has a key here.

local _, ns = ...

---@type table<string, KnownFoesStrings> Locale tables by locale code; resolved in `Core.lua`.
ns.locales = {}

ns.locales.enUS = {
  DATA_UNREADABLE = "Known Foes: the saved history could not be read. It is not shown, and new deaths are not recorded.",
  HISTORY_TITLE = "Known Foes: Known Enemies",
  HISTORY_IN_COMBAT = "Known Foes: the history window opens only out of combat.",
  HISTORY_EMPTY = "No Known Enemies yet. Enemy players who kill you in the open world appear here.",
  HISTORY_NO_MATCH = "No Known Enemy matches the search.",
  HISTORY_ROW_LAST_PLACE = "Last place: %s",
  HISTORY_NOTE = "Note:",
  -- The argument is the user's note.
  HISTORY_ROW_NOTE = "Note: %s",
  HISTORY_ROW_HINT = "Click to see the Encounters",
  -- Deaths in the streak, minutes it spans.
  HISTORY_ROW_STREAK = "Longest streak: ×%d in %d min",
  -- The action's name in the client's Keybindings panel.
  BINDING_TOGGLE = "Open or close the history",
  SEARCH = "Search",
  SUMMARY_TITLE = "Summary",
  SUMMARY_SUBTITLE = "Account totals",
  -- Number of deaths, number of kills, across the account.
  SUMMARY_TOTALS = "Deaths: %d · Kills: %d",
  SUMMARY_KNOWN_ENEMIES = "Known Enemies: %d",
  -- Known Enemy's name.
  SUMMARY_NEMESIS = "Nemesis: %s",
  SUMMARY_TOP = "Most Encounters",
  SUMMARY_TOP_SUBTITLE = "Who killed you most",
  -- Known Enemy's name, number of deaths.
  SUMMARY_TOP_LINE = "%s · %d",
  SUMMARY_RECENT = "Recent deaths",
  SUMMARY_RECENT_SUBTITLE = "Latest PvP deaths",
  -- Enemy player's name, date of the death.
  SUMMARY_RECENT_LINE = "%s · %s",
  SUMMARY_ZONES = "Deadliest zones",
  SUMMARY_ZONES_SUBTITLE = "Where you died most",
  -- Zone name, number of deaths there.
  SUMMARY_ZONE_LINE = "%s · %d",
  COLUMN_NAME = "Name",
  COLUMN_CLASS = "Class",
  COLUMN_DEATHS = "Deaths",
  COLUMN_KILLS = "Kills",
  COLUMN_LAST = "Last encounter",
  UNKNOWN_CLASS = "Unknown",
  ALERT_TITLE = "Known Enemy",
  ALERT_TITLE_NEMESIS = "Known Enemy · Nemesis",
  ALERT_TITLE_GROUP = "Known Enemies",
  ALERT_TITLE_GROUP_NEMESIS = "Known Enemies · Nemesis",
  -- The names of the other Known Enemies in the group alert.
  ALERT_GROUP_DETAILS = "With %s",
  -- The names of the Known Enemies shown, how many others there are.
  ALERT_GROUP_MORE = "%s and %d more",
  -- Class name, number of deaths, time since the last Encounter (one of the AGO_ strings).
  ALERT_DETAILS = "%s · Deaths: %d · Last: %s",
  -- Class name, number of deaths, number of kills, time since the last Encounter
  -- (one of the AGO_ strings). Shorter than ALERT_DETAILS so it fits the alert.
  ALERT_DETAILS_KILLS = "%s · Deaths: %d, Kills: %d · %s",
  AGO_NOW = "just now",
  AGO_MINUTES = "%d min ago",
  AGO_HOURS = "%d h ago",
  AGO_DAYS = "%d d ago",
  -- `date` format for Encounter times in the history window. A two-digit year keeps
  -- it inside the detail's date column.
  DATE_FORMAT = "%m/%d/%y %H:%M",
  BACK = "Back",
  MUTE = "Mute",
  UNMUTE = "Unmute",
  MUTED = "Muted: no alerts",
  DELETE = "Delete",
  -- Known Enemy's name, number of Encounters.
  DELETE_CONFIRM = "Delete %s and all their Encounters (%d)? This cannot be undone.",
  DELETE_CONFIRM_BUTTON = "Delete",
  CANCEL = "Cancel",
  COLUMN_DATE = "Date",
  -- What happened in an Encounter: the Character died, or killed the enemy.
  COLUMN_OUTCOME = "Outcome",
  OUTCOME_DEATH = "Death",
  OUTCOME_KILL = "Kill",
  COLUMN_PLACE = "Place",
  COLUMN_STREAK = "Streak",
  COLUMN_CHARACTER = "Character",
  COLUMN_LEVEL_GAP = "Level ±",
  COLUMN_PROVENANCE = "Provenance",
  -- Subzone, zone.
  PLACE_FORMAT = "%s, %s",
  UNKNOWN_PLACE = "Unknown",
  -- Character's name, level.
  CHARACTER_FORMAT = "%s (%d)",
  -- Shown as the level gap when the enemy's level is unknown, as the client shows such a level.
  UNKNOWN_LEVEL = "??",
  -- Provenance of the killer's identity in an Encounter.
  PROVENANCE_OBSERVED = "Observed",
  PROVENANCE_INFERRED = "Inferred",
  PROVENANCE_USER = "Entered by you",
  PROVENANCE_UNKNOWN = "Unknown",
  PICKER_TITLE = "Who killed you?",
  PICKER_HINT = "Enemy players seen in the last minute. Pick your killer to record the death, or dismiss to record nothing.",
  -- Enemy player's name, class, level (or UNKNOWN_LEVEL).
  PICKER_ROW = "%s · %s · Level %s",
  PICKER_ROW_HINT = "Click to record them as your killer",
  PICKER_DISMISS = "Dismiss",
  SETTINGS_TITLE = "Known Foes",
  SETTINGS_PER_CHARACTER = "These options apply to this character only.",
  SETTINGS_ALERTS = "Show an alert when a Known Enemy is in sight",
  SETTINGS_SOUND = "Play a sound with each alert",
  SETTINGS_FLASH = "Flash the taskbar icon with each alert",
  SETTINGS_TOOLTIP = "Show encounter count in unit tooltips",
  -- The name of the chosen alert sound (one of the SOUND_ strings).
  SETTINGS_SOUND_CHOICE = "Alert sound: %s",
  -- Cooldown between alerts for the same Known Enemy, in minutes.
  SETTINGS_COOLDOWN = "Alert cooldown: %d min",
  -- Seconds an alert stays visible before fading out.
  SETTINGS_DURATION = "Alert duration: %d s",
  SOUND_RAID_WARNING = "Raid warning",
  SOUND_READY_CHECK = "Ready check",
  SOUND_UI_RAID_BOSS_WHISPER_WARNING = "Boss whisper",
  SOUND_ALARM_CLOCK_WARNING_3 = "Alarm clock",
  SETTINGS_MOVE_ALERT = "Move alert",
  SETTINGS_LOCK_ALERT = "Lock alert",
  SETTINGS_MINIMAP = "Show the minimap button",
  SETTINGS_SAMPLE = "Show a sample alert",
  SETTINGS_IN_COMBAT = "Known Foes: the settings open from the minimap only out of combat.",
  SETTINGS_MUTED = "Muted Known Enemies",
  SETTINGS_MUTED_EMPTY = "No muted Known Enemies.",
  SETTINGS_RESET = "Reset all data",
  -- Number of Encounters.
  SETTINGS_RESET_CONFIRM = "Delete all %d Encounters and every mute, for every character on this account? This cannot be undone.",
  SETTINGS_RESET_CONFIRM_BUTTON = "Reset",
  CMD_HELP = "Known Foes: /knownfoes [help, stats, mute <name>, unmute <name>]",
  -- The argument is the word the user typed.
  CMD_UNKNOWN = 'Known Foes: unknown command "%s". Type /knownfoes help.',
  -- The argument is the command, mute or unmute.
  CMD_NAME_NEEDED = "Known Foes: /knownfoes %s needs the name of a Known Enemy.",
  CMD_NO_MATCH = 'Known Foes: no Known Enemy named "%s".',
  -- Arguments: the name typed, then the names it matches.
  CMD_AMBIGUOUS = 'Known Foes: several Known Enemies are named "%s": %s. Use the full name, or the history window.',
  CMD_MUTED = "Known Foes: muted %s.",
  CMD_UNMUTED = "Known Foes: unmuted %s.",
  CMD_STATS_EMPTY = "Known Foes: no deaths recorded.",
  -- Arguments: number of deaths, number of kills, number of Known Enemies.
  CMD_STATS = "Known Foes: deaths %d, kills %d, Known Enemies %d.",
  -- Arguments: the Nemesis's name, its number of deaths.
  CMD_STATS_NEMESIS = "Known Foes: Nemesis %s, deaths %d.",
  ALERT_SAMPLE_NAME = "Sample Enemy",
  ALERT_PREVIEW_NAME = "Drag to move the alert",
  ALERT_PREVIEW_DETAILS = "Right-click or click Lock when done.",
  ALERT_LOCK = "Lock",
  TOOLTIP_KNOWN_ENEMIES = "Known Enemies: %d",
  -- Enemy player's name, time since the death (one of the AGO_ strings).
  TOOLTIP_LAST_DEATH = "Last death: %s, %s",
  TOOLTIP_NO_DEATHS = "No deaths recorded.",
  TOOLTIP_DEATHS_TODAY = "Deaths today: %d",
  -- Number of deaths to this Known Enemy, time since the last one (one of the AGO_ strings).
  TOOLTIP_UNIT_LINE = "Known Foes: killed you ×%d, last %s",
  -- Number of deaths, number of kills, time since the newest Encounter (one of the AGO_ strings).
  TOOLTIP_UNIT_LINE_KILLS = "Known Foes: killed you ×%d, you killed ×%d, last %s",
  -- Number of kills, time since the newest Encounter (one of the AGO_ strings).
  TOOLTIP_UNIT_LINE_KILLS_ONLY = "Known Foes: you killed ×%d, last %s",
  TOOLTIP_LEFT_CLICK = "Left-click: open or close the history",
  TOOLTIP_RIGHT_CLICK = "Right-click: open the settings",
}
