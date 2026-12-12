# Known Foes

A World of Warcraft: Forever addon that remembers the enemy players who killed you and shows you an alert, visible only to you, when you see them again.

## What it does

- When an enemy player kills you in the open world, Known Foes records the death: who, where, when, and both levels. The game's death information does not include the killer's class, race or level, so the addon takes them from what it saw of that player in the minute before; if it did not see them, they stay unknown. Class and race are filled in when you see the player again; the level is not, because it is their level at the time of the death. If the game does not say who landed the killing blow, it lists the enemy players you saw in the last minute so you can pick one, or dismiss the list to record nothing.
- When you land the killing blow on one of those players in the open world, Known Foes records that too, silently: no alert and nothing in chat. Only players already in your history count; kills of anyone else, kills by your group and kills in instances are not recorded.
- When one of those players comes into view again (nameplate, target or mouseover), a small alert shows their name (and says so if they are your Nemesis), class, how many times they have killed you, how many times you have killed them if you have, and how long ago your last encounter was. You get at most one alert per player per cooldown (5 minutes by default, configurable in Settings). An alert that comes up during combat waits until combat ends, and is dropped if the fight lasted more than a minute after the sighting. Players who come into view within two seconds of each other, or who waited out the same fight, share one alert: it names the first (your Nemesis, if they are among them), one more, and how many others there are. Each of them still counts as alerted, and the sound plays once.
- `/knownfoes` opens the history outside combat. At the top it sums up your history: how many times you have died and how many kills you have taken back, your Nemesis (the player who has killed you most, the most recent one if there is a tie), the players with the most deaths, your latest deaths and the three zones where you died most. The list shows each player's deaths and kills in separate columns. You can search it, sort it by name, deaths or last encounter, look at each encounter (each one says whether it was a death or a kill; three or more deaths to the same player within five minutes of each other are marked as a streak, and the list's tooltip shows the longest; the level gap is coloured from red, much higher than you, to grey, much lower, and always shown as a signed number), write a note of up to 120 characters about a player (it shows in the list's tooltip and the search finds it, but alerts never show it), mute a player so they no longer trigger alerts, or delete them.
- In the game's Keybindings, under Known Foes, you can bind a key that opens and closes the history like `/knownfoes` (it has no key by default). When your mouse rests on a Known Enemy who is not muted, outside instances, the game's tooltip gets one extra line: how many times they have killed you, how many times you have killed them if you have, and how long ago your last encounter was.
- `/knownfoes help` lists the other commands, which answer only in your own chat window. `stats` prints your deaths, your kills, your Known Enemies and your Nemesis with the times they killed you. `mute <name>` and `unmute <name>` change a player's alerts, also during combat. If a name fits several players, nothing changes and the matches are listed; type the full name or use the history.
- The minimap button and the addon's entry in the addon compartment (the addon menu by the minimap) work the same way: left-click opens or closes the history, right-click opens the settings, and hovering shows how many enemy players you have recorded, who killed you last and how long ago, and how many times you have died today, counting all your characters. Both open only outside combat.
- Nothing is recorded in battlegrounds, arenas, dungeons, raids or other instances.

The addon includes translations for English, Spanish (`esES` and `esMX`), German, French, Italian, Portuguese (Brazil), Russian, Korean, Simplified Chinese, and Traditional Chinese.

## Installing

Download `KnownFoes-<version>.zip` from the GitHub Releases page and extract it into the `Interface/AddOns` folder of your Forever client, so you end up with `Interface/AddOns/KnownFoes/KnownFoes_Forever.toc`. Restart the client.

## Settings

Open the game's Settings, then **AddOns**, then **Known Foes**:

- Turn alerts on or off, turn the alert sound on (off by default), flash the taskbar icon (off by default), and toggle the unit tooltip line (on by default). These apply to the current character only.
- Choose the alert sound from four client sounds, set the alert cooldown (1–30 min, default 5 min), and set how long alerts stay on screen (4–15 s, default 8 s).
- Click **Move alert** to drag the preview anywhere on screen, then right-click it or click **Lock** directly on the preview. While locked, the alert cannot be clicked and never targets anyone.
- Show a sample alert to see and hear what an alert looks and sounds like. It uses an invented player, records nothing, and plays the sound only if you turned it on. It does not appear during combat.
- Show or hide the minimap button, for the current character only. You can drag the button around the edge of the minimap; it settles there when you release it. The addon compartment entry stays either way. Minimap button collectors that gather the minimap's named buttons, such as EllesmereUI's, can take it.
- Unmute players.
- Reset all data. This deletes every recorded death, mute and note for all characters on the account, and cannot be undone.

## Privacy

Known Foes keeps everything on your computer, in the client's `WTF` folder. It never sends addon messages, never writes to chat channels and never shares your history with other players. Like any addon's saved data, the history is a global table while the game runs, so other addons you install can read it. It stores only what the history needs: the time, zone and subzone of each death, your character's name, surname and level, and the enemy player's GUID (the game's ID for that character), name, surname, class, race and level. It also stores the notes you write about enemy players, which only you type.

## Building from source

You need Linux or macOS with `make`, a C compiler, `curl`, `tar`, `unzip` and `git`. On Windows, use WSL.

```sh
make setup   # install the pinned development tools into .tools/
make check   # lint, format check, tests and type check
```

`make setup` installs its own Lua 5.1, LuaRocks, busted, luacheck, StyLua, Lua Language Server and WoW API annotations, so nothing is installed system-wide. Every download is checked against a pinned SHA-256, except the rocks LuaRocks installs (busted, luacheck and their dependencies), which are pinned by exact version. Other commands:

| Command | What it does |
| --- | --- |
| `make test` | Runs the busted tests in `spec/`, including the scenarios that play the whole addon against a simulated client. |
| `make lint` | Runs luacheck. |
| `make format` | Formats the code with StyLua. |
| `make format-check` | Checks the formatting without changing files. |
| `make typecheck` | Runs Lua Language Server diagnostics. |
| `make package` | Builds `dist/KnownFoes-<version>.zip` from the last commit and checks that it holds only the files the TOC loads, the TOC and the licence. On a `vX.Y.Z` tag the version must match the TOC's `## Version`; elsewhere it comes from `git describe`. Uncommitted changes are not packaged. |
| `make install-dev` | Copies the working tree into `$WOW_ADDONS_DIR/KnownFoes` (see below). |
| `make install-selftest` | Generates the self-test addon in `$WOW_ADDONS_DIR/KnownFoesSelfTest` (see below). |
| `make selftest-report` | Writes the self-test's results to `$OUT/selftest-report.md` and its screenshots to `$OUT/contact-sheet.html`. |

## Running the scenarios

Scenarios are the tests in `spec/scenarios/`. They play the whole addon against a simulated client, so they need no game. `make test` runs them with the other tests. To run one file:

```sh
.tools/bin/busted spec/scenarios/recognition_spec.lua
```

[CONTRIBUTING.md](CONTRIBUTING.md#scenarios) explains how to write one.

## Installing a development copy

Point `WOW_ADDONS_DIR` at the `Interface/AddOns` folder of your Forever client and run:

```sh
make install-dev WOW_ADDONS_DIR="<Forever install folder>/Interface/AddOns"
```

You can also save `WOW_DIR` and `WOW_ADDONS_DIR` in a gitignored `local.mk` file in the repository root so `make install-dev`, `make install-selftest` and `make selftest-report` work without passing paths each time.

Then type `/reload` in game. Restart the client instead if a file was added or removed or the TOC changed. The command writes only to the `KnownFoes` folder inside `WOW_ADDONS_DIR` and replaces it on each run. It marks its copy with a `.dev-install` file and refuses to replace a `KnownFoes` folder without that mark, such as a release install or a symlink; add `FORCE=1` to replace it anyway. Your saved data lives in the client's `WTF` folder and is not touched.

## Running the self-test in game

The self-test is a development addon that runs a copy of Known Foes inside the real client, fed with invented enemy players. In English and in Spanish it sees one, dies to them, records the death and checks the alert. It then shows every view (history list and detail, settings, the alert, the alert for a Nemesis, the alert for a group and the picker), takes a screenshot of each and checks that:

- no Lua error was raised;
- no text is cut, and no texts or controls overlap;
- no text belongs to the other language (class names come from the client and are not checked);
- the alert's animation runs in order and ends where it started;
- Escape closes the history window and the picker, and their rows show a tooltip;
- every client atlas and tooltip layout the views ask for exists;
- the client globals, `SOUNDKIT` entries, frame templates and atlases the addon depends on are present (`/kfselftest probe` runs these capability checks on their own in under a second, without screenshots or UI scale changes).

It also photographs the history list at the smallest UI scale, to judge by eye.

Each check passes, fails with a reason, or is skipped with a reason when the client does not let it look. A skipped check proves nothing: judge it on screen. The self-test targets, casts and sends nothing, and it is never part of a release package.

The copy uses the same saved variable names as Known Foes, and the client stores them in the self-test's own file, so your history is neither read nor written. Back up `KnownFoes.lua` in `WTF/Account/<account>/SavedVariables` before the first run anyway.

1. Install it, with the client closed:

   ```sh
   make install-selftest WOW_ADDONS_DIR="<Forever install folder>/Interface/AddOns"
   ```

2. Disable Known Foes in the addon list and enable Known Foes Self-Test.
3. Out of combat and outside instances, type `/kfselftest` and leave the screen alone for about a minute. If it refuses, it says why. It lowers the UI scale near the end and puts it back, also when combat, an instance or a reload stops the run.
4. Type `/reload` to save the results and to clear what the copy left in memory, then write the report:

   ```sh
   make selftest-report WOW_DIR="<Forever install folder>" OUT="<folder for the report>"
   ```

   Open `contact-sheet.html` in a browser to look at the screenshots; it works offline. Add `MOCKUP="<design.html>"` to show a design below them. The screenshots show your whole screen, chat included, so look before you share them.

5. Disable the self-test and enable Known Foes again.

### Measuring performance

The self-test also measures what a copy of the addon costs with a full history of 2,000 invented Encounters: the time to load it, its memory after two minutes idle with the history window never opened, and its idle CPU. It takes two logins, one with an empty history to measure the self-test itself and one with the full one. Keep Known Foes disabled and enable as few other addons as you can.

1. Out of combat and outside instances, type `/kfselftest perf`.
2. Log out to the character screen and log back in. Do not open anything, and stay out of combat until the chat says the first half is done, a little over two minutes later.
3. Log out and back in again, and wait for the chat to say the measurement is done.
4. Type `/reload`, then run `make selftest-report` as above.

Entering combat or an instance, logging out too early or reinstalling the self-test stops the measurement; start again from step 1. `/kfselftest` refuses to run while a measurement is waiting.

The report compares load and memory (the full history less the empty one, so without what the addon uses with no history) against 30 ms and 7,168 KB, and idle CPU against 0 ms. The copy receives no events from the game, so its idle CPU covers only its timers and frame scripts. A value the client did not give, or a profiler that is off, is reported as not measured.

Run `make install-selftest` again after changing the code; the report names the commit the copy was made from. Like `install-dev`, it writes only to its own folder, marked with a `.selftest-install` file, and needs `FORCE=1` to replace a folder without that mark.

## License

MIT. See [LICENSE](LICENSE).
