class_name ReplaySteps
extends RefCounted
## Plays one frame of a MatchRecord again, step by step: the frame's moves and rolls go through the rules in the
## order they happened, so watching a replay looks like the match did (card by card, throw by throw) and not like a
## jump from phase to phase. The recorded state of the next frame always has the last word: what the rules of today
## make of an old record may differ, and a move they refuse ends the steps (only its roll paths are still shown).

const MOVE: String = "move"
const ROLL: String = "roll"
const KNOCKBACK: String = "knockback"

var engine: RulesEngine
var record: MatchRecord
## The frame being played and the state as it is now in it.
var frame: int = -1
var state: GameState
## The rules refused a recorded move or roll: the rest of the frame is not played, only its paths.
var refused: String = ""

var _played: GameState
var _moves: Array = []
var _rolls: Array = []
var _m: int = 0
var _r: int = 0


static func of(engine_: RulesEngine, record_: MatchRecord, frame_: int) -> ReplaySteps:
	var s := ReplaySteps.new()
	s.engine = engine_
	s.record = record_
	s.frame = frame_
	s.state = record_.state_at(frame_)
	s._moves = JsonUtil.as_array(record_.frames[frame_].get("moves", []))
	s._rolls = JsonUtil.as_array(record_.frames[frame_].get("rolls", []))
	return s


## What comes next: MOVE, ROLL, KNOCKBACK, or "" when the frame is played out.
func next() -> String:
	if refused.is_empty() and _r < _rolls.size():
		if state.awaiting_roll:
			return ROLL
		if not state.pending_knockbacks.is_empty():
			return KNOCKBACK
	if refused.is_empty() and _m < _moves.size():
		return MOVE
	return ROLL if _r < _rolls.size() else ""


## Started: something of the frame has been played.
func begun() -> bool:
	return _m > 0 or _r > 0


func move() -> Move:
	return Move.from_dict(JsonUtil.as_dict(_moves[_m]))


func roll() -> RollOutcome:
	return RollOutcome.from_dict(JsonUtil.as_dict(_rolls[_r]))


## Plays the next step into `state`. After the last one `state` is the record's own of the next frame.
func advance() -> void:
	var err: String = ""
	match next():
		MOVE:
			err = engine.apply(state, move())
			_m += 1
		ROLL:
			if refused.is_empty() and state.awaiting_roll:
				err = engine.apply_roll(state, roll())
			elif refused.is_empty():
				err = "nothing was thrown"
			_r += 1
		KNOCKBACK:
			err = engine.apply_knockback(state, roll())
			_r += 1
	if not err.is_empty():
		refused = err
	if next().is_empty() and frame + 1 < record.frame_count():
		_played = state
		state = record.state_at(frame + 1)


## After the last step: the parts of the state the rules made otherwise than recorded ("" the same).
func differs() -> String:
	if _played == null:
		return ""
	var mine: Dictionary = _played.to_dict()
	var theirs: Dictionary = state.to_dict()
	var out := PackedStringArray()
	for k: Variant in theirs:
		# Through JSON: the record has been there, and 1 and 1.0 are the same.
		var a: String = JSON.stringify(JSON.parse_string(JSON.stringify(mine.get(k))), "", true)
		if a != JSON.stringify(JSON.parse_string(JSON.stringify(theirs[k])), "", true):
			out.append(str(k))
	return ", ".join(out)
