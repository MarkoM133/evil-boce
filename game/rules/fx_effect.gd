class_name FxEffect
extends RefCounted
## One effect of a card in the fx language (docs/fx-keywords.md). A card's `fx` field holds
## one effect per line; FxTextParser writes the same language from the card text.
##
##   WHEN [ONCE] [OPTIONAL] [RANGE] [INSTEAD] [BONUS [Colour]] [IF COND [ARG]]: ACTION; ACTION; ...
##   ACTION = VERB [TARGET] [ARGS...]      e.g. BUFF SELF PWR 2000 TURN
##
## WHEN:  PLAY (as the card is played), PREROLL / ROLL / POSTROLL / BATTLE / END (an Action
##        is playable only then; a hero, equipment, evolution, assist or stage ability fires
##        or may be used then), PASSIVE (while in play), REVEAL (stage turned face up),
##        PLAYED (a card in play: each time a card is played; IF TAG … says which, CARD_HERO is the hero it was played for).
## Flags: ONCE = once per turn, OPTIONAL = "may" (used through the use_ability move),
##        RANGE = targets must be within the hero's range.
## IF:    ACTIVATED (the hero is activated this turn), WIN (runs after the hero's side wins
##        the current battle), EQUIPPED {Trait} (an enemy in the battle has that trait).
## BONUS [Colour]: a colorless card's colour bonus (2026-11-01): the effect counts only when the
##        hero the card is played for (SELF) is one of the card's bonus colours, or that colour.
## INSTEAD: the effect replaces the one right before it on the card when its own BONUS / IF
##        hold; otherwise it is skipped. Both share the WHEN of the one before.

## WOULD_KO (Team Bucciarati, 2026-11-30): a card in the hand with such a line may be played, in any phase, as the
## hero it is played for would be KO'd ("When X would be KO'd, you may play this card from your hand"), and at no
## other time. On an Action the line's actions are what the card does; on an Evolution the line is bare.
## START (DQ2, 2026-12-09): a card in play whose line fires as the Start phase begins, before anyone picks a hero.
## CORE_USED (2026-12-27): fires each time a hero spends a Core or deactivates one: a line of a stage for a hero
## standing on it, of the hero's own cards for that hero, of an Assist for its player's heroes. SELF is that hero.
## DISCARDED, DEALT, HURT (DQ3, 2026-12-28): the player discarded a card; SELF dealt DMG to a hero or KO'd it; SELF
## took DMG. They wait until everything the move set going is over (GameState.triggers). OPTIONAL on them asks.
const WHENS: Array[String] = ["PLAY", "START", "PREROLL", "ROLL", "POSTROLL", "BATTLE", "END", "PASSIVE", "REVEAL", "PLAYED", "WOULD_KO", "CORE_USED",
	"DISCARDED", "DEALT", "HURT", "CLAIMED", "RINGED_OUT", "ANYTIME"]
## Lines of a card in play that answer something that happened: never part of what playing the card does.
const TRIGGER_WHENS: Array[String] = ["PLAYED", "CORE_USED", "DISCARDED", "DEALT", "HURT", "CLAIMED", "RINGED_OUT"]
const CONDS: Array[String] = ["ACTIVATED", "WIN", "OPP_EQUIPPED", "COPIES",
	# DQ1 (2026-11-22), see docs/fx-keywords.md:
	"OPP_COUNT", "OPP_PWR", "GRAVE", "GRAVE_MORE", "OPP_PLAYED", "PWR_TIED", "LOW_HP", "ON_STAGE", "CLAIMED_LAST_TURN",
	"WIN_ALLY", "LOSE_BELOW", "TAG",
	# Team Bucciarati (2026-11-30): LOSE waits for the battle like WIN ("If you lose this Battle, …"); STAYS: the hero
	# is its player's activated hero and Stays this turn (with REQUIRE: "Play this card only if your Hero Stays").
	"LOSE", "STAYS",
	# DQ2 (2026-12-09), see docs/fx-keywords.md, "Words that came with DQ2".
	"HAS_EVO", "OPP_TAG", "TWO_ON_ONE", "NO_BATTLE", "PUT_ENERGY", "KO_LAST_TURN", "IN_PLAY", "ALLIES", "GRAVE_CARD", "WIN_HALF",
	# 2026-12-27: won, and its hits are not dealt yet (FxRuntime.run_won_first).
	"WIN_FIRST",
	# DQ3 (2026-12-28), see docs/fx-keywords.md, "Words that came with DQ3".
	"SAME_STAGE", "FEWER_STAGES", "QUIET_TURN", "WEARS", "FULL_HP", "IN_START", "WON_LAST_TURN", "FALLEN",
	"FOR", "BY_OPP",
	# DQ4 (2026-12-29), see docs/fx-keywords.md, "Words that came with DQ4". LOSE_FIRST: lost, and the hits are not dealt yet.
	"LOSE_FIRST", "ALONE", "OPP_IN_RANGE", "OPP_HALF", "OPP_CLAIMED_LAST_TURN", "HIT_WITHIN", "FACE_OFF", "IN_FORM", "KO_BY_SELF",
	# 2026-12-30: the opponent is ahead by that many points.
	"OPP_LEADS"]
## Card types as a filter word (COST, the TAG condition of a PLAYED line).
const TYPE_WORDS: Array[String] = ["ACTION", "EQUIPMENT", "EVOLUTION", "ASSIST", "COMBO"]
## Conditions known only once the battle is over: the effect waits for it (FxRuntime.on_battle_done).
const BATTLE_END_CONDS: Array[String] = ["WIN", "WIN_ALLY", "LOSE_BELOW", "LOSE", "WIN_HALF", "WIN_FIRST", "LOSE_FIRST"]
## Of those, the ones that run as the winner is named, before the hits.
const BEFORE_HITS: Array[String] = ["WIN_FIRST", "LOSE_FIRST"]
## Verbs of a BATTLE IF WIN line that arm as the card is played and count only on a win: they change how the win
## itself is dealt (the hit, where the loser flies), which is over by the time the other IF WIN lines run.
const ARMED_VERBS: Array[String] = ["FULL_HIT", "HIT_ALL", "AIM_KNOCKBACK"]
const COLORS: Array[String] = ["CYAN", "YELLOW", "PURPLE", "RED", "BLUE", "GREEN"]
## Verb -> [takes a target, number of extra args at least].
const VERBS: Dictionary[String, Array] = {
	"BUFF": [true, 2],          # BUFF <target> <STAT> <n> [TURN] [VS_HALF] [PER <COUNTER> [arg]]  (VS_HALF: DMG, on a WIN_FIRST line: only for a hit on a hero with half its HP or less)
	"DAMAGE": [true, 1],        # DAMAGE <target> <n|DMG> [TRUE] [QUIET] [MORE <n> GRAVE {Tag} <k>]  (MORE: n more with k such cards in the player's graveyard; QUIET: this DMG sets off no DEALT or HURT line)
	"HEAL": [true, 1],          # HEAL <target> <n>
	"MOVE": [true, 1],          # MOVE <target> <n>  (the player picks a hex up to n away)
	"KNOCKBACK": [true, 1],     # KNOCKBACK <target> <n> [AWAY|TOWARDS]
	"STATUS": [true, 1],        # STATUS <target> <NAME> [turns]
	"DAMAGE_MOD": [true, 1],    # DAMAGE_MOD <target> <n> [BY_OPP]  (added to damage taken; passive or TURN; BY_OPP, passive: only to DMG of the opponent)
	"REMOVE_EVO": [true, 0],    # REMOVE_EVO <target>
	"WALL": [false, 0],         # WALL [n]  (player picks the hex)
	"REVEAL_CORE": [false, 0],  # REVEAL_CORE  (pick a face-down core)
	"ACTIVATE_CORE": [false, 0],# ACTIVATE_CORE  (pick a core on the field for SELF)
	"DEACTIVATE_CORE": [true, 0], # DEACTIVATE_CORE <target> [n]
	"CHARGE": [true, 1],        # CHARGE <ME|OPP> <n>
	"DISCHARGE": [true, 1],     # DISCHARGE <ME|OPP> <n>
	"DRAW": [true, 1],          # DRAW <ME|OPP> <n> [PER <COUNTER> [arg]]
	"DISCARD": [true, 1],       # DISCARD <ME|OPP> <n>  (that player picks)
	"COST": [true, 1],          # COST <ME|OPP> <n|FREE> [{Trait}|PHASE] [COSTS_UPTO <n>] [NEXT] [OTHER]  (passive cost change; FREE NEXT OTHER: the next card in this battle for another hero than SELF is played without paying its cost)
	"NO_CLAIM": [true, 0],      # NO_CLAIM <ME|OPP|hero group>  (no stage claim this turn: the player, or those heroes)
	"ROLL_AGAIN": [false, 0],   # ROLL_AGAIN  (the activated hero rolls once more)
	"REVERSE_ROLL": [false, 0], # REVERSE_ROLL  (the activated hero goes back to where the Roll phase found it)
	"COST_DAMAGE": [false, 1],  # COST_DAMAGE <n>  (paid by SELF before the rest)
	"OWN_COST": [false, 1],     # OWN_COST <n>  (this card costs ±n; read when the cost is worked out)
	"CHOOSE": [true, 0],        # CHOOSE <ME|OPP> [ACTION; ACTION] [ACTION; ACTION]  (that player picks a branch)
	"RECYCLE": [true, 1],       # RECYCLE <ME|OPP> <n> [TOP|BOTTOM|SHUFFLE]  (graveyard top -> deck)
	"PICK_CORE": [false, 0],    # PICK_CORE  (choose a core on the field; MOVE_CORE / TRAP_CORE use it)
	"MOVE_CORE": [false, 1],    # MOVE_CORE <n>  (the picked core, up to n hexes)
	"TRAP_CORE": [false, 1],    # TRAP_CORE <n>  (an enemy hero activating the picked core this turn takes n)
	"HOLD_HIT": [true, 0],      # HOLD_HIT SELF  (after a win: deal no DMG, double Knockback)
	"FULL_HIT": [true, 0],      # FULL_HIT OPP  (with BATTLE IF WIN: the hit lands whole on the loser's hero, none on cards from the hand)
	"NOOP": [false, 0],         # NOOP  (nothing; a "no" branch for CHOOSE)
	"FREE_PLAY": [false, 1],    # FREE_PLAY <max cost> [{Trait}] [Type]  (play a card from hand on SELF for free)
	"SWAP": [true, 0],          # SWAP FRIENDLY [ENGAGED]  (SELF and that hero trade hexes)
	"DUEL_TOP": [false, 2],     # DUEL_TOP <STAT> <n> [PICK]  (players show their top card; higher cost gets +n: PICK = one hero the winner picks)
	"MOVE_ID": [false, 2],      # MOVE_ID <hero id> <n>  (one hero of a group move; written by the runtime)
	"COMPANION": [false, 0],    # COMPANION  (PLAY, on an Assist: its companion goes on a free hex next to the hero; the player picks)
	"HIDE": [false, 1],         # HIDE <reach> [energy]  (the Assist's companion: one hero of its player within reach hides inside, for that energy)
	"WANDER": [false, 1],       # WANDER <n>  (END: the Assist's companion walks 1..n hexes in a direction drawn by lot)
	"TOKEN": [true, 1],         # TOKEN <ME|OPP> <token card id> [n]  (that player gets n of that token beside the hand)
	"TELEPORT": [true, 1],      # TELEPORT <SELF|FRIENDLY> <n|STAGE|BESIDE {Tag}>  (to a free hex up to n away, or on a stage in SELF's range; BESIDE, SELF only, from the start zone too: next to another friendly hero with the tag; nothing in between matters)
	"TELEPORT_ID": [false, 2],  # TELEPORT_ID <hero id> <n|STAGE>  (the hero picked for TELEPORT FRIENDLY; written by the runtime)
	"APPROACH": [false, 1],     # APPROACH <n>  (SELF steps up to n hexes towards the nearest opponent hero of its battle)
	"RETURN_LATER": [true, 0],  # RETURN_LATER SELF  (as the End phase starts the hero goes back to where the Battle phase found it)
	"DRAIN_STAGE": [false, 1],  # DRAIN_STAGE <n|ALL>  (n of the opponents' Energy leaves the stage SELF stands on; ALL: all of it leaves every stage)
	"REVEAL_STAGE": [false, 0], # REVEAL_STAGE  (a face-down stage of an opponent in SELF's range turns face up)
	"CURSE_STAGE": [false, 0],  # CURSE_STAGE  (for the rest of the match no Battle Phase cards for opponents' heroes on the stage SELF stands on)
	"NEGATE_LAST": [false, 0],  # NEGATE_LAST [{Tag}] [RANGE <n>] [COSTS_UPTO <n>] [TAKE] [PICK]  (PICK: any one of theirs in this battle, the player says which; else the last Battle Phase card an opponent played in this battle is undone; TAKE: SELF gets the Power of its stat box)
	"REMOVE_ASSIST": [true, 0], # REMOVE_ASSIST OPP  (one of that player's Assists goes to their graveyard; the card's player picks)
	"GAIN_ASSIST": [false, 0],  # GAIN_ASSIST  (the Assist the player removed this turn comes into play on their side)
	"EQUIP_OTHER": [false, 0],  # EQUIP_OTHER [{Tag}]  (this Equipment goes on another friendly hero in SELF's range, one with the tag)
	"DUEL_HAND": [false, 2],    # DUEL_HAND <STAT> <n> [PICK]  (each player in the battle shows a card from the hand; the higher cost gets +n)
	"SHOW_CARD": [false, 1],    # SHOW_CARD <slot>  (that player picks the card to show; written by the runtime)
	"DUEL_SHOWN": [false, 2],   # DUEL_SHOWN <STAT> <n> [PICK]  (the shown cards are compared; written by the runtime)
	"SACRIFICE": [false, 0],    # SACRIFICE  (the Assist whose line it is goes to the graveyard: "put this Assist into the graveyard")
	"SAVE_KO": [true, 0],       # SAVE_KO <target>  (passive, Assist: the first of those heroes that would be KO'd stays at 1 HP; the Assist goes to the graveyard; EQUIPPED on an Equipment: the hero wearing it, the Equipment goes; SELF on an Evolution: its hero, the Evolution goes)
	"SHIELD": [true, 1],        # SHIELD <target> <n>  (passive, Assist: when one of those heroes would take a battle hit of n or less, its player may put the Assist into the graveyard instead)
	"PREVENT": [false, 2],      # PREVENT <hero id> <n>  (the next hit of n or less on that hero this turn does nothing; written by the runtime)
	"HEAL_LATER": [true, 1],    # HEAL_LATER <target> <n>  (those heroes heal n as the End phase starts)
	"RING_OUT_DRAW": [false, 1],# RING_OUT_DRAW <n>  (if an opponent's hero is ringed out in this Battle phase, the player draws n)
	"GAIN_TAG": [true, 1],      # GAIN_TAG <target> {Tag} [TURN|KEEP]  (those heroes carry the tag: while the card is in play, this turn, or KEEP: until KO'd)
	"PAY": [false, 1],          # PAY <n>  (the player pays n Energy; without it the effect does not start)
	"PAY_HP": [true, 1],        # PAY_HP <target> <n>  (each of those heroes with more than n HP may lose n, its player says for each; PAID are the ones that did)
	"PAY_HP_ASK": [false, 2],   # PAY_HP_ASK <hero id> <n>  (one hero of a PAY_HP: pay or not; written by the runtime)
	"PICK_SELF": [false, 0],    # PICK_SELF  (an Assist's ability with two of the player's heroes acting: which one is "your Hero"; written by the runtime)
	"RECYCLE_PICK": [true, 1],  # RECYCLE_PICK <p> <TOP|BOTTOM|SHUFFLE> {Tag}  (one card of a RECYCLE with a tag, picked by the player; written by the runtime)
	"KO": [true, 0],            # KO <target> [HP <n>]  (that hero goes down; HP n: only one with n HP or less)
	"HEAL_MOD": [true, 1],      # HEAL_MOD <target> <n> [BY]  (passive: those heroes heal n more; BY: heals from cards played for the source's hero)
	"NEXT_CARD": [false, 3],    # NEXT_CARD <ANY|{Tag}> <STAT> <n> [OTHER]  (the next card with the tag the player plays this turn gives its hero that much more; OTHER: the next card in this battle for another hero than SELF)
	"WEAKEN_CARD": [false, 1],  # WEAKEN_CARD <n> [PER <COUNTER> [arg]]  (PLAYED: the card just played gives its hero up to n less Power)
	"BOTTOM": [true, 1],        # BOTTOM <ME|OPP> <n>  (that player puts n cards from the hand on the bottom of the deck)
	"REQUIRE": [false, 1],      # REQUIRE <COND> [args]  (the card is played only when the condition holds: "Play this card only if …")
	"TERRAIN": [false, 1],      # TERRAIN <Ice|Mud|Ramp|Wind|Fire> [PICK]  (PICK: a face-up stage of the player's choice; else the stage SELF stands on gets that terrain)
	# Team Bucciarati (2026-11-30), see docs/fx-keywords.md:
	"ZIPPERS": [false, 1],      # ZIPPERS <n>  (a pair of Zippers on two empty hexes up to n from SELF; the player picks both)
	"ZIPPER_HEX": [false, 1],   # ZIPPER_HEX <n>  (one hex of a ZIPPERS; written by the runtime)
	"CLOUD": [false, 0],        # CLOUD  (a Virus Cloud on an empty hex the player picks; in SELF's range with RANGE)
	"INFECT": [true, 0],        # INFECT <target>  (those heroes become Infected)
	"SEE_AIMS": [false, 0],     # SEE_AIMS  (this turn the player sees where the opponent's heroes aim before launching)
	"KICK": [true, 0],          # KICK <target>  (this turn that hero's ball may be kicked once while it rolls)
	"SLOW": [true, 0],          # SLOW <target>  (this turn those heroes' balls move at half speed)
	"REWIND": [true, 0],        # REWIND <target>  (that hero goes back to where it was as this turn began)
	"SWAP_BODIES": [false, 0],  # SWAP_BODIES  (two heroes the player picks swap bodies; in SELF's range with RANGE)
	"BODY": [false, 0],         # BODY  (one hero of a SWAP_BODIES; written by the runtime)
	"ARROW_CORE": [false, 0],   # ARROW_CORE  (a face-up Arrow Core on a random empty hex far from every hero)
	"LADYBUG": [false, 0],      # LADYBUG  (a face-up Ladybug Core on an empty hex the player picks; in SELF's range with RANGE)
	"HIT_ALL": [false, 0],      # HIT_ALL [NOT_DMG <n>]  (with BATTLE IF WIN: SELF's hit lands on every loser it reaches; not while it has exactly n DMG)
	"AIM_KNOCKBACK": [false, 0],# AIM_KNOCKBACK  (with BATTLE IF WIN: the card's player says which way each loser flies)
	"KB_DIR": [false, 1],       # KB_DIR <hero id>  (one loser of an AIM_KNOCKBACK; written by the rules)
	"COPY_STATS": [true, 0],    # COPY_STATS <target> [TURN]  (SELF has that hero's DMG, Power, Range and Knockback this turn)
	"COPY_LAST": [false, 0],    # COPY_LAST  (the effects of the last Battle Phase card an opponent played in this battle run for SELF)
	"CLEANSE": [true, 0],       # CLEANSE <target>  (bad effects an opponent put on those heroes go: Infected, can't Roll, …)
	"KO_REACT": [false, 1],     # KO_REACT <hero id>  (that hero would be KO'd: its player may play a WOULD_KO card for it; written by the rules)
	"DISCARD_PICK": [true, 1],  # DISCARD_PICK <ME|OPP> <n>  (the card's player looks at that player's hand and picks the card that is discarded)
	"MIN_COST": [false, 1],     # MIN_COST <n>  (this card never costs less than n, whatever discounts say; read when its price is worked out)
	"CORE_LIMIT": [true, 1],    # CORE_LIMIT <target> <n>  (passive: that hero's own ability may deactivate up to n cores)
	"JOIN": [true, 0],          # JOIN FRIENDLY [n]  (SELF moves next to a friendly hero; in the same battle this turn each of the two gets +n Power)
	"JOIN_HEX": [false, 1],     # JOIN_HEX <hero id> [n]  (the hex of a JOIN; written by the runtime)
	"DRAW_LATER": [true, 1],    # DRAW_LATER <ME|OPP> <n> [NO_BATTLE]  (draws as the End phase starts; NO_BATTLE: only if SELF was in no battle this turn)
	"SOFT_WALL": [false, 0],    # SOFT_WALL  (a wall the player picks, or a new one until the end of the turn: balls that hit it this turn stop)
	"SILENCE": [false, 0],      # SILENCE  (stage, passive: in a battle the heroes on it have no ability)
	"KB_BONUS": [false, 1],     # KB_BONUS <n>  (stage, passive: a battle's knockback on it is n more)
	"KO_DRAW": [false, 1],      # KO_DRAW <n> [EACH]  (stage, passive: the player of a hero KO'd on it draws n; EACH: every player does)
	# DQ2 (2026-12-09), see docs/fx-keywords.md:
	"PERMANENT": [false, 0],    # PERMANENT [RING_OUT]  (passive, on an Evolution or Equipment: no card removes it; RING_OUT: it stays through a ring-out too)
	"REMOVE_EQUIP": [true, 1],  # REMOVE_EQUIP <target> {Tag} [ALL]  (an Equipment with the tag comes off that hero; ALL: every one)
	"UNEQUIP": [false, 2],      # UNEQUIP <hero id> {Tag}  (which Equipment of a REMOVE_EQUIP; written by the runtime)
	"REVIVE": [false, 1],       # REVIVE <n>  (a KO'd hero of the player comes back in its start zone as the base hero with n HP)
	"DIG": [false, 2],          # DIG <n> {Tag} [SHOW_ANY]  (look at the top n cards of the deck; one with the tag may go to the hand, the rest to the bottom in a random order; SHOW_ANY: any number of them may be shown, one of those goes to the hand, COUNT is how many)
	"SCRY": [false, 0],         # SCRY  (the player looks at the top card of the deck and may put it on the bottom)
	"SET_HP_LATER": [true, 1],  # SET_HP_LATER <target> <n>  (as the End phase starts those heroes are at n HP)
	"SET_COST": [true, 1],      # SET_COST <ME|OPP> <n> [filters] [LATER] [IF_KO]  (passive: while the card is in play, COMBO PART {Tag}: combos with such a card in them; else the next card it fits costs n: this turn, or LATER next turn; IF_KO: only if the player KO'd an opponent's hero this turn)
	"TALLY": [false, 1],        # TALLY <n>  (counts on the card whose line it is; the actions after it run on the n-th time only)
	"LOCK_STAGE": [false, 1],   # LOCK_STAGE <turns>  (heroes on the stage SELF stands on can't Roll, be in a battle or put Energy into it)
	"MOVE_STAGE": [false, 1],   # MOVE_STAGE <reach>  (the stage SELF stands on moves up to that many hexes, with all that stands on it)
	"COPY_ABILITY": [true, 0],  # COPY_ABILITY <target> [TURN]  (this turn SELF has that hero's ability in place of its own)
	"TRADE_IN": [false, 2],     # TRADE_IN {Card name} <n>  (on the card itself: a card called that may go from the hand or the hero to the graveyard, then this card costs ±n)
	"MELT": [false, 1],         # MELT {Tag} [{Tag that counts twice}]  (any number of the player's equipped cards with the tag go to the graveyard; COUNT is how much)
	"TUCK": [false, 1],         # TUCK <n>  (the Assist whose line it is goes into its player's deck as the n-th card from the top)
	"BATTLE_PRIZE": [false, 1], # BATTLE_PRIZE <n> [filters]  (the winner of the next battle plays their next card that fits for ±n)
	"WALK": [true, 1],          # WALK <target> <n>  (ROLL line of a card in play: as the Roll phase starts, that hero, if it Rolls, may move up to n spaces instead of being thrown)
	"DISCARD_FOR_LAST": [false, 0], # DISCARD_FOR_LAST  (the player discards half the cost, rounded up, of the last Battle Phase card an opponent played in this battle)
	# The card rework of 2026-12-26, see docs/fx-keywords.md:
	"SCATTER_CORES": [false, 0],# SCATTER_CORES  (the cores this effect deactivated land on random empty hexes, not back in range by hand)
	"DISCARD_PART": [false, 1], # DISCARD_PART {Name} [{Name} …]  (the player's cards in play called that go to the graveyard: a table combo that uses up its parts)
	"MEAL": [false, 1],         # MEAL <n|RANDOM> [FOR {Name}]  (n meals of the player's choice on empty hexes SELF reaches; RANDOM: a random meal on a random one; FOR: the cook is the player's hero called that)
	"MEAL_PICK": [false, 0],    # MEAL_PICK  (which meal; written by the runtime)
	"MEAL_HEX": [false, 0],     # MEAL_HEX  (where it goes; written by the runtime)
	"SHOT": [false, 1],         # SHOT <n> [FROM {Name}]  (a shot in a straight line from SELF, or from the player's hero called that: the player picks a hero with nothing between them, friend or foe; it takes n DMG)
	"ANY_COLOR": [false, 1],    # ANY_COLOR {Tag}  (passive: cards with the tag are played for this hero whatever their colour)
	"BAN_TAG": [false, 1],      # BAN_TAG {Tag}  (passive: opponents play no card with the tag in a battle this hero is in)
	"STOP_MOVES": [false, 3],   # STOP_MOVES {Name} <reach> <energy>  (passive, on an Assist: when an opponent's card or ability would move a hero within reach of the hero called that, its player may pay that much Energy and the card or ability has no effect)
	"SWAY": [true, 0],          # SWAY <target>  (this turn those heroes' balls sway as they roll)
	"LEAP": [false, 2],         # LEAP <reach> <knockback> [<dmg>]  (ROLL line of a card played where an aim goes: in place of its throw SELF lands on an empty hex up to that far away, and every hero next to it there, its own side's too, takes the DMG and is knocked back that many hexes, away from it)
	"EXTRA_BALL": [false, 1],   # EXTRA_BALL <wt>  (ROLL line, after the hero's roll: the player throws one more ball of that weight from the hero's space; it hits heroes like any ball, takes no cores and leaves the map when it stops)
	"SALVO": [false, 0],        # SALVO  (on a token card: any number of it may be played as one play)
	"KEEP_TOKENS": [false, 2],  # KEEP_TOKENS {Token name} <n>  (passive: the player's tokens called that stay at the end of the turn, n at most)
	# DQ3 (2026-12-28), see docs/fx-keywords.md:
	"COST_DISCARD": [false, 1], # COST_DISCARD <n> [PHASE <P>]  (an additional cost: the player discards n cards, of that phase, of their choice; not played without them)
	"DISCARD_ANY": [false, 0],  # DISCARD_ANY [{Tag}]  (the player discards 0 or more cards, with the tag; COUNT is how many)
	"PAY_UPTO": [false, 1],     # PAY_UPTO <n>  (the player pays 0 to n Energy; COUNT is how much)
	"SHUFFLE_THIS": [false, 0], # SHUFFLE_THIS  (the card just played is shuffled into its player's deck, not left in the graveyard)
	"DRAW_PLAY": [false, 2],    # DRAW_PLAY {Tag} <n>  (draw 1 card; one with the tag may be played for n this turn)
	"LAST_STAND": [false, 2],   # LAST_STAND <reach> <n>  (passive, Equipment: SELF would be KO'd: it stays at 0 HP until the End phase, then every other hero up to <reach> hexes away takes n DMG and SELF is KO'd)
	"REBIRTH": [true, 0],       # REBIRTH <target>  (it loses this battle and would be KO'd: it stays at 1 HP and is at full HP at the end of the turn)
	"SEARCH": [true, 1],        # SEARCH ME <ANY|{Tag}> [TYPE] [OF {Hero}] [FREE]  (one such card of the whole deck, or none, goes to the hand, shown to all; the deck is shuffled; OF: an Evolution of that hero; FREE: this turn it is played without paying its cost)
	"ENERGY_NEEDS": [false, 1], # ENERGY_NEEDS <n>  (stage, passive: a player puts Energy into it only with n of its heroes on it)
	"TO_HAND": [false, 1],      # TO_HAND {Name} [{Name} …]  (passive: those cards go back to the hand when they would go from play to the graveyard)
	"GO_HOME": [true, 0],       # GO_HOME SELF  (to its start zone; no ring-out: nothing falls off it, no DMG, no point)
	"WALL_LINE": [false, 1],    # WALL_LINE <turns> PER COUNT  (up to COUNT connected wall hexes, one wall, until the end of the turns-th turn, this one the first)
	"GRAVE_EVO": [false, 1],    # GRAVE_EVO {Name}  (that hero of the player on the map gets an Evolution it could be given now from the graveyard, free)
	"SLEEP": [true, 2],         # SLEEP <target> DRAW <n> | HEAL <n> [NOT_IN_START]  (each End phase, this one too, until the hero is activated or enters a battle; NOT_IN_START: or is in the start zone)
	"MARK_HITTERS": [false, 3], # MARK_HITTERS <pwr> <dmg> <turns>  (an opponent's hero that deals SELF DMG in this battle has that much less until the end of the turns-th turn, this one the first)
	"GRUDGE": [true, 1],        # GRUDGE ENEMY <n>  (names a hero wherever it is: SELF has +n Power in a battle with it this turn)
	"HAND_OVER": [false, 1],    # HAND_OVER {Name}  (SELF's Cores and Equipment go to that hero of the player on the map, whatever it may wear; it is LAST for the actions after)
	"KEEP_GEAR": [false, 1],    # KEEP_GEAR <hero id>  (which Equipment stays when a HAND_OVER gave too many; written by the runtime)
	"LET_CORE_GO": [false, 1],  # LET_CORE_GO <hero id>  (which Core is let go when a HAND_OVER gave too many; written by the runtime)
	"HIT_BACK": [false, 1],     # HIT_BACK <n>  (an opponent's hero that deals SELF DMG in this battle takes n times as much)
	"DIG_TAKE": [false, 0],     # DIG_TAKE  (which of the cards shown by a DIG … SHOW_ANY goes to the hand; written by the runtime)
	# DQ4 (2026-12-29), see docs/fx-keywords.md:
	"DMG_CAP": [true, 1],       # DMG_CAP <target> <n>  (those heroes have n DMG at most until the end of the turn)
	"SHOW_HAND": [true, 0],     # SHOW_HAND OPP | ENEMY  (that player shows the whole hand; ENEMY: names a hero wherever it is, and its player shows the cards that can be played for it)
	"RETRIEVE": [false, 1],     # RETRIEVE {Name} [{Name} …]  (one card called that goes from the player's graveyard to the hand)
	"GRAVE_EQUIP": [false, 0],  # GRAVE_EQUIP  (an Equipment from the player's graveyard goes on SELF without paying its cost)
	"TAX": [true, 1],           # TAX <target> <n>  (the next Battle Phase card played for that hero this turn costs n more)
	"UNDONE_BONUS": [false, 1], # UNDONE_BONUS <n>  (if an opponent undid a card the player played in this battle, SELF gets n times what it gave; the player picks among several)
	"TARGET_BUFF": [false, 2],  # TARGET_BUFF <STAT> <n>  (passive: a friendly hero that a card played for SELF picks gets that much this turn)
	"CATCH_CORE": [false, 0],   # CATCH_CORE  (spent cores: the Core a battle SELF's side wins knocks off a loser goes to SELF)
	"STEAL_CORE": [true, 0],    # STEAL_CORE ENEMY [MAY]  (one Core of that hero goes to SELF)
	"TAKE_CORE": [false, 1],    # TAKE_CORE <hero id>  (which Core of a STEAL_CORE; written by the runtime)
	"MELTED": [false, 3],       # MELTED {Name} <STAT> <n>  (passive, Equipment: when the card called that puts this one into the graveyard, the hero it works for gets that much and that card goes to the graveyard)
	"CLEAR_ASSISTS": [false, 0],# CLEAR_ASSISTS  (every Assist in play, all players', goes to the graveyard)
	"SAVE": [true, 1],          # SAVE FRIENDLY <n>  (WOULD_KO line with RANGE: the card is played for a hero that has the falling one, a friend, in range; that one stays at n HP)
	"HAND_FIRST": [true, 0],    # HAND_FIRST SELF  (passive: DMG SELF would take is paid with that many cards from the hand; too few: the hand is discarded and SELF is KO'd)
	"HAND_PAYS": [false, 1],    # HAND_PAYS <n>  (which cards go for a HAND_FIRST; written by the rules)
	"UNLOCK_STAGE": [false, 0], # UNLOCK_STAGE  (a stage of the player's choice: its glass breaks, what locks or curses it ends, it has its own terrain again, and what its card asks before Energy goes in is off for the match)
	"MOVE_PAIR": [true, 1],     # MOVE_PAIR ENEMY <n>  (SELF and that hero move n spaces in one direction the player picks; each stops at what is in its way)
	"PAIR_DIR": [false, 2],     # PAIR_DIR <hero id> <n>  (which way a MOVE_PAIR goes; written by the runtime)
	"WALL_STAGE": [false, 0],   # WALL_STAGE  (walls on the free hexes all around the stage SELF stands on, until SELF or an opponent's hero on it now is KO'd)
	"BLADE": [false, 2],        # BLADE <n> <most>  (a hidden blade on an empty hex: the first ball to touch it takes n DMG from SELF; the player's most+1st replaces its oldest)
	"BLOOM": [false, 0],        # BLOOM  (a hidden mark on an empty hex, one per player: in the Preroll phase SELF, activated and about to roll, may move to it instead)
	"GO_TO_BLOOM": [false, 1],  # GO_TO_BLOOM <mark id>  (SELF moves to it and is not thrown this turn; written by the runtime)
	"SEE_MINES": [false, 0],    # SEE_MINES  (passive: while SELF is its player's activated hero, that player sees every mine)
	"FORM_ON": [false, 2],      # FORM_ON {Card name} <token id>  (the player's hero that is that card now takes the token Evolution on)
	"BECOME_KOED": [false, 0],  # BECOME_KOED [{Tag}...]  (SELF becomes a copy of the hero it has just KO'd until it is KO'd itself; its only tags are these)
	"KO_SEARCH": [false, 1],    # KO_SEARCH <ANY|{Tag}> [TYPE] [OF {Hero}] [BY {Hero}]  (if an opponent's hero is KO'd this turn, by that hero of the player's when BY names one, once: a SEARCH ME)
}
## A TOKEN is never made in the End phase (it would be gone at once) nor by a passive (GDD 10, 2026-11-14).
const NO_TOKEN_WHENS: Array[String] = ["END", "PASSIVE"]
const HERO_TARGETS: Array[String] = ["SELF", "EQUIPPED", "ENEMY", "FRIENDLY", "ALL_FRIENDLY", "ALL_ENEMY", "CARD_HERO", "PAID",
	"ALL_OTHER_IN_RANGE", "ALL_FRIENDLY_IN_RANGE", "ALL_ENEMY_IN_RANGE", "ALL_FRIENDLY_IN_BATTLE", "ALL_HEROES", "EACH_HERO", "MOST_HP", "MOST_PWR", "MOST_ENERGY", "MOST_ASSISTS", "MOST_CARDS",
	# Team Bucciarati (2026-11-30): OTHER = one other hero the player picks, friend or foe ("another Hero in Range");
	# the heroes of SELF's battle: the other side's, or everyone but SELF.
	"OTHER", "ALL_ENEMY_IN_BATTLE", "ALL_OTHER_IN_BATTLE",
	# SELF_OR_FRIENDLY = one hero of the player's, SELF or another ("your Hero or a friendly Hero in Range");
	# LAST = the hero the action before picked ("They also heal 2 HP").
	"SELF_OR_FRIENDLY", "LAST",
	# The player's heroes hidden in a companion.
	"ALL_HIDDEN",
	# DQ4 (2026-12-29): SELF and its friends in Range; everyone on a stage an opponent claimed last turn.
	"SELF_AND_FRIENDLY_IN_RANGE", "ALL_ON_OPP_CLAIM",
	# HITTER = the hero whose DMG set a HURT line off.
	"HITTER"]
## Targets that are one hero the player picks (asked for when several fit).
const PICKED_TARGETS: Array[String] = ["ENEMY", "FRIENDLY", "OTHER", "SELF_OR_FRIENDLY"]
const PLAYER_TARGETS: Array[String] = ["ME", "OPP"]
## WGT (DQ2): the hero's weight, under PASSIVE only ("The equipped Hero gets +1 Weight").
const STATS: Array[String] = ["PWR", "DMG", "KB", "RNG", "HP", "WGT"]
const COUNTERS: Array[String] = ["TRAIT_EQUIPPED", "CORES", "MISSING_HP", "ENERGY", "LOW_HP_FRIENDLY", "LOW_HP_OTHER_FRIENDLY", "COUNT",
	"OPP_IN_BATTLE", "HP", "GRAVE", "OPP_HP",
	# DQ3 (2026-12-28).
	"DEALT", "LOST", "TAKEN_TURN", "ALLY_IN_BATTLE",
	# DQ4 (2026-12-29).
	"OPP_DMG", "OPP_CORES", "ALL_GRAVES"]

var when: String = "PLAY"
var once: bool = false
var optional: bool = false
var range: bool = false
var cond: String = ""
var cond_arg: String = ""
## Every word after the condition's name ("GRAVE {Avan Style} 3"); cond_arg is the first of them.
var cond_args: PackedStringArray = PackedStringArray()
## The conditions after an AND, all of which have to hold too: [{"cond", "args": PackedStringArray}].
var also: Array[Dictionary] = []
var bonus: bool = false
var bonus_color: String = ""
## BONUS {Tag}: the bonus counts for a hero called that or carrying that tag (2026-11-21).
var bonus_tag: String = ""
var instead: bool = false
## Each action: {"verb": String, "target": String, "args": PackedStringArray,
## "branches": Array[Array[Dictionary]] (CHOOSE only)}.
var actions: Array[Dictionary] = []
## The fx line this came from.
var line: String = ""


func to_fx() -> String:
	var head: PackedStringArray = PackedStringArray([when])
	if once:
		head.append("ONCE")
	if optional:
		head.append("OPTIONAL")
	if range:
		head.append("RANGE")
	if instead:
		head.append("INSTEAD")
	if bonus:
		head.append("BONUS")
		if not bonus_tag.is_empty():
			head.append("{%s}" % bonus_tag)
		elif not bonus_color.is_empty():
			head.append(bonus_color)
	if not cond.is_empty():
		head.append("IF")
		head.append(cond)
		if not cond_args.is_empty():
			head.append_array(cond_args)
		elif not cond_arg.is_empty():
			head.append(cond_arg)
		for more: Dictionary in also:
			head.append("AND")
			head.append(str(more["cond"]))
			head.append_array(JsonUtil.as_strings(more["args"]))
	var parts := PackedStringArray()
	for a: Dictionary in actions:
		parts.append(action_to_fx(a))
	if parts.is_empty():
		return " ".join(head) + ":"
	return " ".join(head) + ": " + "; ".join(parts)


static func action_to_fx(a: Dictionary) -> String:
	var out: PackedStringArray = PackedStringArray([str(a.get("verb", ""))])
	var target: String = str(a.get("target", ""))
	if not target.is_empty():
		out.append(target)
	out.append_array(JsonUtil.as_strings(a.get("args", [])))
	for branch: Variant in JsonUtil.as_array(a.get("branches", [])):
		var items := PackedStringArray()
		for b: Variant in JsonUtil.as_array(branch):
			items.append(action_to_fx(JsonUtil.as_dict(b)))
		out.append("[" + "; ".join(items) + "]")
	return " ".join(out)


## Plain English for one action, for buttons and choice dialogs.
## `theirs`: it is read by the other player (they choose what the card does), so its "you" is their opponent.
static func describe(a: Dictionary, theirs: bool = false) -> String:
	var verb: String = str(a.get("verb", ""))
	var target: String = str(a.get("target", ""))
	var args: PackedStringArray = JsonUtil.as_strings(a.get("args", []))
	var names: Dictionary = {"ME": "your opponent", "OPP": "you", "SELF": "their Hero", "ENEMY": "your Hero in Range",
		"FRIENDLY": "one of their Heroes", "EQUIPPED": "the equipped Hero"} if theirs else {"ME": "you", "OPP": "your opponent",
		"SELF": "your Hero", "ENEMY": "an enemy Hero", "FRIENDLY": "one of your Heroes", "EQUIPPED": "the equipped Hero"}
	var who: String = names.get(target, target.to_lower().replace("_", " "))
	var end: String = "" if who == "you" else "s"
	var n: String = args[0] if not args.is_empty() else ""
	var plural: String = "" if n == "1" else "s"
	match verb:
		"BUFF":
			return "%s get%s %s %s" % [who, end, ("+" + args[1] if not args[1].begins_with("-") else args[1]) if args.size() > 1 else "", n]
		"DAMAGE":
			return "%s take%s %s DMG" % [who, end, n]
		"HEAL":
			return "%s heal%s %s" % [who, end, "to full HP" if n == "FULL" else n + " HP"]
		"CHARGE":
			return "%s gain%s %s Energy" % [who, end, n]
		"DISCHARGE":
			return "%s lose%s %s Energy" % [who, end, n]
		"DRAW":
			return "%s draw%s %s card%s" % [who, end, n, plural]
		"DISCARD":
			return "%s discard%s %s card%s" % [who, end, n, plural]
		"TOKEN":
			return "%s get%s %s token%s" % [who, end, args[1] if args.size() > 1 else "a", "s" if args.size() > 1 and args[1] != "1" else ""]
		"HOLD_HIT":
			return "Deal no DMG, double Knockback"
		"FULL_HIT":
			return "The whole hit lands on the hero"
		"NOOP":
			return "Deal DMG as usual"
		"MOVE":
			return "%s moves up to %s" % [who, n]
		"KNOCKBACK":
			return "Knock %s back %s" % [who, n]
	return action_to_fx(a)


## An "if you win" line that must already hold when the hit is dealt (FULL_HIT): it runs as the card
## is played and only counts on a win, instead of waiting for the battle like other IF WIN lines.
func arms_on_play() -> bool:
	if cond != "WIN" or actions.is_empty():
		return false
	for a: Dictionary in actions:
		if not ARMED_VERBS.has(str(a["verb"])):
			return false
	return true


## An effect whose condition is known only when the battle is over ("If you win this Battle, …").
func waits_for_battle() -> bool:
	return BATTLE_END_CONDS.has(cond)


## Does it run as the winner is named, before the hits (WIN_FIRST, LOSE_FIRST)?
func before_hits() -> bool:
	return BEFORE_HITS.has(cond)


## Every condition of the effect: [{"cond", "args"}], the first one first.
func conds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not cond.is_empty():
		out.append({"cond": cond, "args": cond_args})
	out.append_array(also)
	return out


## Sets the condition and its arguments; what stood after an AND goes.
func set_cond(name: String, args: Array = []) -> void:
	cond = name
	cond_args = PackedStringArray()
	for a: Variant in args:
		cond_args.append(str(a))
	cond_arg = cond_args[0] if not cond_args.is_empty() else ""
	also = []


## Does this effect fire or become usable in `phase` (GameState phase name)?
func matches_phase(phase: String) -> bool:
	return when == phase.to_upper()


func has_verb(verb: String) -> bool:
	for a: Dictionary in actions:
		if str(a.get("verb", "")) == verb:
			return true
	return false


# --- parsing the fx language --------------------------------------------------------

## Parses every non-empty line; `errors` collects what could not be read (one per bad line).
static func parse_all(fx: String, errors: PackedStringArray = PackedStringArray()) -> Array[FxEffect]:
	var out: Array[FxEffect] = []
	for raw: String in fx.split("\n"):
		var line: String = raw.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		var e: FxEffect = parse_line(line)
		if e == null:
			errors.append(line)
		else:
			out.append(e)
	return out


static func parse_line(line: String) -> FxEffect:
	var colon: int = line.find(":")
	if colon < 0:
		return null
	var e := FxEffect.new()
	e.line = line
	# A {Tag} in the head stays whole, and keeps its spelling for BONUS {Tag}.
	var head: PackedStringArray = _tokens(line.substr(0, colon).strip_edges().to_upper())
	var spelt: PackedStringArray = _tokens(line.substr(0, colon).strip_edges())
	if head.is_empty() or not WHENS.has(head[0]):
		return null
	e.when = head[0]
	var i: int = 1
	while i < head.size():
		match head[i]:
			"ONCE":
				e.once = true
			"OPTIONAL":
				e.optional = true
			"RANGE":
				e.range = true
			"INSTEAD":
				e.instead = true
			"BONUS":
				e.bonus = true
				if i + 1 < head.size() and COLORS.has(head[i + 1]):
					e.bonus_color = head[i + 1]
					i += 1
				elif i + 1 < head.size() and head[i + 1].begins_with("{") and head[i + 1].ends_with("}"):
					e.bonus_tag = spelt[i + 1].trim_prefix("{").trim_suffix("}").strip_edges()
					i += 1
			"IF":
				if i + 1 >= head.size() or not CONDS.has(head[i + 1]):
					return null
				e.cond = head[i + 1]
				i += 1
				# The condition is the last thing in the head: every word after its name is its argument, up to an
				# AND, which opens another one. A {Tag} keeps its spelling.
				while i + 1 < head.size():
					if head[i + 1] == "AND":
						# What the battle's end decides comes first, never after an AND.
						if i + 2 >= head.size() or not CONDS.has(head[i + 2]) or BATTLE_END_CONDS.has(head[i + 2]):
							return null
						e.also.append({"cond": head[i + 2], "args": PackedStringArray()})
						i += 2
						continue
					var word: String = spelt[i + 1] if head[i + 1].begins_with("{") else head[i + 1]
					if e.also.is_empty():
						e.cond_args.append(word)
					else:
						var words: PackedStringArray = e.also[-1]["args"]
						words.append(word)
						e.also[-1]["args"] = words
					i += 1
				if not e.cond_args.is_empty():
					e.cond_arg = e.cond_args[0]
			_:
				return null
		i += 1
	var body: String = line.substr(colon + 1).strip_edges()
	if body.is_empty():
		return e
	for part: String in _split_top(body, ";"):
		var a: Dictionary = parse_action(part.strip_edges())
		if a.is_empty():
			return null
		e.actions.append(a)
	# ANYTIME (DQ4, 2026-12-29): an ability its player may use in any phase; nothing else has no phase of its own.
	if e.when == "ANYTIME" and not e.optional:
		return null
	if NO_TOKEN_WHENS.has(e.when) and _has_verb_in(e.actions, "TOKEN"):
		return null
	return e


## Is the verb among the actions, CHOOSE branches included?
static func _has_verb_in(list: Array, verb: String) -> bool:
	for x: Variant in list:
		var a: Dictionary = JsonUtil.as_dict(x)
		if str(a.get("verb", "")) == verb:
			return true
		for branch: Variant in JsonUtil.as_array(a.get("branches", [])):
			if _has_verb_in(JsonUtil.as_array(branch), verb):
				return true
	return false


## One action; {} when it is not valid.
static func parse_action(text: String) -> Dictionary:
	var tokens: PackedStringArray = _tokens(text)
	if tokens.is_empty():
		return {}
	var verb: String = tokens[0].to_upper()
	if not VERBS.has(verb):
		return {}
	var spec: Array = VERBS[verb]
	var takes_target: bool = spec[0]
	var min_args: int = spec[1]
	var a: Dictionary = {"verb": verb, "target": "", "args": PackedStringArray()}
	var i: int = 1
	if takes_target:
		if i >= tokens.size():
			return {}
		var t: String = tokens[i].to_upper()
		if not HERO_TARGETS.has(t) and not PLAYER_TARGETS.has(t):
			return {}
		a["target"] = t
		i += 1
	var args := PackedStringArray()
	var branches: Array = []
	while i < tokens.size():
		var tok: String = tokens[i]
		if tok.begins_with("["):
			var inner: String = tok.substr(1, tok.length() - 2)
			var branch: Array = []
			for part: String in _split_top(inner, ";"):
				var b: Dictionary = parse_action(part.strip_edges())
				if b.is_empty():
					return {}
				branch.append(b)
			branches.append(branch)
		elif tok.begins_with("{") or tok.contains(":"):
			# Traits and hero ids keep their case.
			args.append(tok)
		else:
			args.append(tok.to_upper())
		i += 1
	if args.size() < min_args:
		return {}
	a["args"] = args
	if not branches.is_empty():
		a["branches"] = branches
	if verb == "CHOOSE" and branches.size() < 2:
		return {}
	if verb == "BUFF" and (not STATS.has(args[0]) or not args[1].is_valid_int()):
		return {}
	if verb == "TOKEN" and (not PLAYER_TARGETS.has(str(a["target"])) or (args.size() > 1 and (not args[1].is_valid_int() or args[1].to_int() < 1))):
		return {}
	return a


## Splits on `sep` outside [...] brackets.
static func _split_top(text: String, sep: String) -> PackedStringArray:
	var out := PackedStringArray()
	var depth: int = 0
	var cur: String = ""
	for ch: String in text:
		if ch == "[":
			depth += 1
		elif ch == "]":
			depth -= 1
		if ch == sep and depth == 0:
			out.append(cur)
			cur = ""
		else:
			cur += ch
	if not cur.strip_edges().is_empty():
		out.append(cur)
	return out


## Space-separated tokens, keeping [...] and {...} groups whole.
static func _tokens(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var cur: String = ""
	var depth: int = 0
	for ch: String in text:
		if ch == "[" or ch == "{":
			depth += 1
		elif ch == "]" or ch == "}":
			depth -= 1
		if ch == " " and depth == 0:
			if not cur.is_empty():
				out.append(cur)
			cur = ""
		else:
			cur += ch
	if not cur.is_empty():
		out.append(cur)
	return out
