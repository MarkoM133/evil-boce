# Online play (step 3)

Host-authoritative over Tailscale (GDD 2). One player hosts; the host's game runs the rules
engine, the physics and the bots and is the only one that changes the state. Guests send moves
and render the state they are sent. Moving to a dedicated server later means running `NetHost`
without a scene; nothing else changes.

## Transport

- `NetLink`: one ENet endpoint (`ENetMultiplayerPeer` used directly, no SceneTree RPCs), polled
  every frame. Messages are JSON dictionaries with a `t` field. Reliable channel 0 for
  everything except ball positions, which go unreliable on channel 1 (`send_fast`).
- Host listens on port **7777** on all interfaces; guests connect to the host's Tailscale
  address (`100.x.y.z`). The lobby shows the host's `100.*` addresses.
- Every 3 s the host sends `ping`; ENet notices a dead link on its own and `peer_left` fires.
- A packet over 8 KB goes out gzipped behind a `0x01` byte (plain JSON always starts with `{`);
  in practice that is the states mid-match and the record at the end.

## Messages (`NetProtocol`)

| From | `t` | Fields | When |
|---|---|---|---|
| guest | `hello` | name, game_version, cards_version, net_version, spectate | right after the link is up; also on reconnect. `spectate`: only watch; the host answers slot -1, sends every state with both hands hidden and takes no moves |
| host | `welcome` / `reject` | slot, players, settings / reason | answer to hello |
| guest | `deck`, `ready` | engine deck dict / bool | lobby; a deck `DeckCode.check` refuses (outside Draft) is dropped and answered with `refused` ({move: {t: deck}}) |
| guest | `draft_pick` | id | Draft mode: the guest takes a hero or a card from the pack; refused with `refused` |
| host | `lobby` | players [{slot, name, ready, bot, connected, has_deck, shown}], settings, again | any lobby change; `again` = the host took everyone back after a match; `shown` = the seat's picks as the lobby shows them to the others (deck name, heroes, stages, cores; "" = random) |
| host | `start` | settings, players (record header), seed, cards_version | the host pressed Start, or a reconnect into a running match  `replay`: the host is streaming a replay to watch together (hands open, nobody moves; the host's controls drive it, the end sends `lobby` with `again`) |
| guest | `move` | Move dict | the player did something |
| host | `state` | redacted GameState dict, jump | after every accepted move or roll, to each guest separately; `jump` (a shared replay): shown at once, without animation |
| host | `speed` | speed | a replay watched together: the speed of the host's clock, 0 = paused |
| host | `refused` | move, reason | the engine (or the seat check) said no |
| host | `mines` | core, mines: [{kind, owner}] | a ball has just set off the mines under this core. Mines are their owner's secret, so a guest cannot know of the others' until now; it plays them as its own ball gets there |
| host | `glass` | hero, ball | a ball has just run into the hero on a Mirror stage's glass: it breaks on every screen now, the state follows with the roll |
| host | `blade` | id, ball, card, dmg | a ball has just run into a hidden blade. Where it lay was its player's secret until now, so the host tells everybody as it happens; the state follows with the roll |
| host | `balls` | p: {hero id: [x, y, z]} | ~20 Hz while the host's physics runs (unreliable) |
| host | `roll` | RollOutcome dict | the roll ended; the paths are for drawing |
| both | `dice` | slot (host) | who starts: a player threw its two balls. The guest says it without a slot, the host passes every throw on to all; each screen waits for the players at other computers (a seat that says nothing is thrown for after 16 s). The numbers come from the seed |
| guest | `kick` | hold, deg | the guest holds its rolling ball (`hold` true: the host slows its table down, so every screen sees it) and then lets it go turned by `deg` (`hold` false); the host checks that the ball may be kicked, clamps the angle and lets go by itself after 3 s |
| guest | `pause` / `resume` | why (pause: `"bug"` while writing a bug report, else empty) | sent while a bug report is written (F8), the only pause a player makes; the pauser or the host resumes |
| host | `paused` / `resumed` | by, name, why | why: `"bug"` shows "<name> is reporting a bug", `"wait"` (the host's own) "Waiting for everyone to come back"; the host passes on only words it knows |
| host | `clock` | clocks {slot: seconds left} | the move timer restarted for someone (`timer_seconds` > 0); guests count down from it and show it, the host makes the safe move when it runs out |
| host | `draft` | draft (DraftState dict) | the open pack only, the other packs empty and no `rng_state` (`DraftState.public_dict`); the Draft mode moved on: heroes picked, a pack dealt or picked from; when it is done the host starts the match with the drafted decks |
| host | `player` | slot, name, connected | a guest dropped or came back |
| host | `over` | summary, record | the match ended; `record` is the full MatchRecord (nothing is hidden any more) |

### What a guest may see (`NetProtocol.redact`)

The state a guest gets is the true state minus what GDD 11 keeps hidden: the opponent's hand
(a count of `?`), every deck's order (counts only), the others' aims, face-down cores' cards,
the others' mines (only `{id, owner, shown}` of each stays until it is shown; a spectator sees none),
where the others hid blades and marks (`hidden`: of theirs only `{id, kind, owner, hero, card}` stays, for a spectator of all),
and the card options of a decision that is not theirs (of what an effect remembers while it waits, `resume`, the others get only
the player, hero, card, stage and battle: the cards that could answer a KO stay out; a card picked to be shown is `?` for everyone
else until all have picked). Token cards (`players.*.tokens`, 2026-11-14) are open to
everyone and are not part of the hand count. Everything a guest's HUD shows comes
from this state, so there is nothing to leak.

A seat that sees the other side's aims this turn (`GameState.aim_peek`, when no seat of another team has it too) gets those aims in its state; every other seat still gets only its own. A walk picked in place of a throw (`aim {walk}`) is an aim and is hidden the same way until the throws go off.

### Versions

`hello` carries the game version and the `cards.json` version. A different game version is
rejected with "update the game"; a different cards version with "sync the shared folder and
join again" (the host never sends cards or images; Syncthing is required, GDD 2).

## Seats, reconnect, pause

- Seats are numbered in join order; the host is slot 0; bots are seats with `peer = -1`.
- A guest who drops **in a match** keeps the seat (`connected = false`); the host pauses the
  match. A `hello` with the same name takes the seat back and gets `start` + the current
  `state`. In the lobby a dropped guest's seat is removed.
- Watching a replay together: the host picks a replay from the lobby (WATCH A REPLAY TOGETHER),
  plays it and streams every frame (`start` with `replay`, then `state` with the hands open after every
  move, `roll` for the paths and `speed` for pause and speed); guests only watch, the host's controls drive it, Exit takes everyone
  back to the lobby (`lobby` with `again`). Spectators (`hello` with `spectate`, the lobby's
  WATCH) see a live match with both hands hidden and hold no seat.
- The match is paused only while someone writes a bug report (F8) or a player is missing, and both end by
  themselves: the box closes, the player is back. There is no pause button (removed 2026-12-17). When the writer
  drops, or the box closes while someone is missing, the pause becomes a wait for everyone (`"wait"`). While paused
  the host refuses moves with "paused".

## Lobby

- The host picks the map and the match rules (the same bar and panel as Local play,
  `MatchRules`); guests see them read-only. Changing them un-readies the guests.
- Each player picks a saved deck or a random one; a saved deck that breaks the deck rules is
  not sent and Ready stays off.
- While the other seat is empty it shows the host's address and BOT · EASY / BOT · HARD; a
  bot's seat has REMOVE to free it for a player.
- Each seat shows the others its picks (`shown`: deck name, heroes, stages, cores; random
  stays "?"), so both see what they play against before the start.
- A guest may not use the host's name (seats are found by name on reconnect).

## In the match scene

- **Host role**: `_apply` → `NetHost.apply` (the recorder behind it records the match as
  usual, so the host has the replay, the save and the stats); physics as in a local match,
  plus `send_balls` every 50 ms; `apply_roll` broadcasts the outcome and the states.
- **Client role**: `_apply` → `send_move`; `state_received` → redraw; `balls` move the frozen
  bodies; no recorder, no bots, no save (the host keeps them).
- Hot seat is unchanged; the network is a seat type, as GDD 2 wants.
- The host keeps its online match like a local one and can carry it on (Online > CONTINUE, `NetHost.resume_match`,
  2026-11-07): the table opens paused until the others join back under their names.
- **Continue from here, online** (`NetHost.continue_from(record, frame)`, 2026-11-13): while the host shows a replay
  to everyone (below), its CONTINUE FROM HERE turns that frame into a new match for the people at the table. Seat i
  of the lobby plays seat i of the record with the record's deck; a seat of the record nobody sits in stays a bot
  if it was one, else the host is told who is missing and the replay goes on. The recorder branches the record,
  so the replay is untouched; names in the new match are the players' own. Guests get a plain START and their
  (redacted) states, and their table opens again as a seat.
- Both only on the cards everyone has now (`NetHost.cards_mismatch`, Marko 2026-11-13): the host plays a recorded
  match by the record's cards, the guests' screens show their own, so a record of another cards version is refused
  with why, and Online does not offer such a saved match. Watching a replay together still works on any cards.

## End of a match

- The host saves the replay and writes the stats to the shared folder (once per match).
- The guest gets the full record in `over` and saves it to its own Replays; it can watch it
  from the end screen. Watching closes the online session.
- The host's end screen says "Back to the lobby": seats and decks stay, guests press Ready
  again, guests who left during the match lose their seat.

## Not done yet

- Spectator seats, timer per phase, 2v2 seats (step 4), a dedicated server build.
- A real test over Tailscale between two computers.

## Connection and dropped players (2026-11-08)

- The other side counts as gone after 15 seconds of silence (`NetLink.PATIENCE_MS`; 5 in ENet itself, and a computer that
  loaded the match for longer lost its link). Whoever closes the game is seen as gone at once.
- The ping above the other player's name is `NetLink.rtt_ms`, ENet's own round-trip statistic: nothing extra is sent.
- `GameSettings.recent_hosts` keeps the hosts this computer joined (name, address, time), for Online › JOIN.
- A guest that drops pauses the match (`NetHost._on_peer_left`), and the host sees `MatchHud.show_drop`; when it comes back the pause goes by itself. A guest that loses the host gets the same screen with only MAIN MENU.
