# Bug reports (F8)

In a match, F8 (Settings › Keys) saves a bug report at once and opens a box for a note. The match waits
under the box: a local one as under the pause menu, an online one paused for everyone (PAUSE FOR
EVERYONE, resumed when the box closes; a pause someone else made stays). The box is big in the middle (the screenshot, the last
seconds, the note) or a card in the bottom right corner under the right column; Tab switches and the
game keeps the last choice. Enter saves, Shift+Enter is a new line, Esc saves with the note as it is.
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

- `format` 1, `status` `"new"` (set to `"seen"` once the dev has read it, `"fixed"` when fixed)
- `note`: the player's words, may be empty
- `at` (UTC), `player`, `game_version`, `cards_version`, `seat` (`local`, `host`, `client`)
- `where` ("TURN 4 · BATTLE"), `turn`, `phase`, `frame`: the replay frame (phase) the match was in;
  "Continue from here" on that frame of `replay.json` brings the match back to just before the bug
- `match_created` (the record's `created`), `players` (`slot`, `name`, `bot`, `heroes`)
- `log_tail`: the last 40 entries of the match log
- `window`: the window size in pixels
- `shot`, `clip_frames`, `replay`, `log`: the files that are there

## Reading them

The dev reads new reports at the start of a session and shows the list with an opinion on each (what it
looks like, where in the code); the fixes wait until Marko says which. Read the note, `shot.jpg`, a few
clip frames, `log.txt` for errors, then the replay frame when the state matters.
