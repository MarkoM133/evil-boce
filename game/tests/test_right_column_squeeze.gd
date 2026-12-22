extends GutTest
## The right column gives way to the prompt card and the buttons under it: its Stages box folds first, then its
## Assists go, and each comes back once the place it had fits again (Marko 2026-12-22).


func test_it_stays_as_it_is_while_the_corner_is_clear_of_it() -> void:
	var was: Array[float] = [0.0, 0.0]
	assert_eq(MatchHud.squeeze_level(0, 631.0, 712.0, was), 0)
	assert_eq(MatchHud.squeeze_level(0, 706.0, 712.0, was), 0, "the gap is kept")


func test_it_gives_way_a_level_at_a_time_and_no_further_than_two() -> void:
	var was: Array[float] = [0.0, 0.0]
	assert_eq(MatchHud.squeeze_level(0, 631.0, 600.0, was), 1, "the Stages box folds")
	assert_eq(was[0], 631.0, "where it ended open is kept")
	assert_eq(MatchHud.squeeze_level(1, 512.0, 600.0, was), 1, "and that is enough")
	assert_eq(MatchHud.squeeze_level(1, 512.0, 500.0, was), 2, "the Assists go when it is not")
	assert_eq(was[1], 512.0)
	assert_eq(MatchHud.squeeze_level(2, 440.0, 400.0, was), 2, "there is nothing more to give")


func test_it_comes_back_once_the_place_it_had_fits_again() -> void:
	var was: Array[float] = [631.0, 512.0]
	assert_eq(MatchHud.squeeze_level(2, 440.0, 500.0, was), 2, "512 does not fit under 500 yet")
	assert_eq(MatchHud.squeeze_level(2, 440.0, 600.0, was), 1, "the Assists are back")
	assert_eq(MatchHud.squeeze_level(1, 512.0, 600.0, was), 1, "631 does not fit under 600")
	assert_eq(MatchHud.squeeze_level(1, 512.0, 712.0, was), 0, "the Stages box opens again")
