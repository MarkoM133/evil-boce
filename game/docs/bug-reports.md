# Bug reports (F8)

F8 (Settings › Keys) works on every screen (Marko 2026-12-13). Outside a played match (menus, Decks, the
lobby, a replay, the end screen) the autoload `BugReporter` (`scenes/common/bug_reporter.gd`) saves the report
and shows the big box only (no corner card); the last seconds run across screen changes. A screen can name
the place with `bug_where()` and add fields with `bug_info()` (the match does both for a replay and its end
screen, `replay_record` becoming `replay.json`).

In a match, also over the pause menu (where the tab row also has a small F8 · REPORT A BUG button), F8 saves a bug report at once and opens a box for a note. The match waits
under the box: a local one as under the pause menu, an online one paused for everyone (resumed when the box
closes, or when its writer dropped and is back; a pause someone else made stays). The box is big in the middle (the screenshot, the last
seconds, the note) or a card in the bottom right corner under the right column; Tab switches and the
game keeps the last choice. Enter saves, Shift+Enter is a new line, Esc saves with the note as it is;
DISCARD, clicked twice, deletes the report again.
The end screen lists the match's reports above its buttons; a click opens one big to see it and edit the
note, ✕ twice deletes it.

## Where

`<shared folder>/data/bug-reports/<YYYY-MM-DD_HH-MM-SS>_<player>/`, or `user://bug-reports/` when no
shared folder is set. Written by `BugReports` (`game/data/bug_reports.gd`) the moment F8 is pressed, so a
crash right after keeps it.

| file | what |
| --- | --- |
| `report.json` | the fields below |
| `shot.jpg` | the screen at F8 (window size) |
| `clip/NNN.jpg` | the last ~10 s before it, 480×270 at 4 frames a second, oldest first (`BugClip`); none when Settings › Interface › Bug report clip is off |
| `replay.json` | the match record up to then (`docs/replay.md`); none for an online guest |
| `log.txt` | the last 300 lines of `user://logs/godot.log` |

`report.json`:

- `format` 1, `status` `"new"` (set to `"seen"` once the dev has read it, `"fixed"` when fixed, `"closed"` when there is nothing to fix)
- `note`: the player's words, may be empty
- `at` (UTC), `player`, `game_version`, `cards_version`, `seat` (`local`, `host`, `client`, `replay`)
- `where` ("TURN 4 · BATTLE", "PAUSE · TURN 4 · BATTLE", "PAUSE › SETTINGS · …", "REPLAY · …", "END SCREEN",
  "MAIN MENU", "DECKS", "LOBBY", …; the match fields below only in a match), `turn`, `phase`, `frame`: the replay frame (phase) the match was in;
  "Continue from here" on that frame of `replay.json` brings the match back to just before the bug
- `match_created` (the record's `created`), `players` (`slot`, `name`, `bot`, `heroes`)
- `log_tail`: the last 40 entries of the match log
- `window`: the window size in pixels
- `shot`, `clip_frames`, `replay`, `log`: the files that are there

## Reading them

The dev reads new reports at the start of a session and shows the list with an opinion on each (what it
looks like, where in the code); the fixes wait until Marko says which. Read the note, `shot.jpg`, a few
clip frames, `log.txt` for errors, then the replay frame when the state matters.

## After a crash

While the game runs (a window, not the tests or a `-s` tool), `BugReporter` keeps `user://session.json`:
when it started, its version, where it was (the same `where` as a report) and a beat every 5 s. A clean
quit removes it. Found at the next start, the main menu (once its splash is gone) opens `CrashBox`: when
and where, the last lines of that session's log (of the older logs Godot keeps, the one last written
nearest the last beat), a note, REPORT or IGNORE. REPORT writes a report like F8 into a folder ending in
`_crash`, with `crash: true`, `crashed_at`, that session's `game_version` and `where`, its log as
`log.txt` and, when the crash came in a match, the saved match (`user://saves/current*.json`) as
`replay.json`. There is no screenshot or clip.
