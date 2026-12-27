extends GutTest
## Eating a meal (MealFx, Marko's picks E1 and P2): the food floats over the ball while it rolls and is eaten only when
## the ball has stopped and the hero stands; a plate the cook tosses first flies to the friend.

var fx: MealFx
var body: BallBody
var ball_view: BallView


func before_each() -> void:
	fx = MealFx.new()
	body = BallBody.new()
	body.ball_id = "a"
	body.tuning = PhysicsTuning.load_default()
	body.freeze = true
	add_child_autofree(body)
	ball_view = BallView.new()
	body.add_child(ball_view)
	fx.ball = func(id: String) -> BallBody: return body if id == "a" else null
	fx.view = func(id: String) -> BallView: return ball_view if id == "a" else null
	fx.front = func() -> float: return 1.0
	add_child_autofree(fx)


func test_the_food_waits_for_the_ball_to_stop() -> void:
	var fed: Array = []
	fx.fed.connect(func(id: String) -> void: fed.append(id))
	fx.take(CoreState.CURRY, Vector3(1, 0, 0), "a")
	assert_true(fx.feeds("a"))
	for i: int in 40:
		body.global_position.x += 0.05
		await wait_process_frames(1)
	assert_true(fx.feeds("a"), "still rolling: nothing is eaten")
	assert_eq(fed, [])
	ball_view.open()
	await wait_for_signal(fx.fed, 5.0)
	assert_eq(fed, ["a"])
	assert_false(fx.feeds("a"))


func test_a_tossed_plate_is_on_its_way_and_then_eaten() -> void:
	ball_view.open()
	fx.serve(CoreState.MEAT, Vector3(6, 0, 0), "a")
	assert_true(fx.feeds("a"), "in the air it already counts")
	fx.healed["a"] = 2
	await wait_for_signal(fx.fed, 5.0)
	assert_false(fx.feeds("a"))
	assert_false(fx.healed.has("a"), "the number was said")


func test_a_hero_that_left_the_table_eats_nothing() -> void:
	fx.take(CoreState.DESSERT, Vector3.ZERO, "a")
	body.visible = false
	await wait_process_frames(3)
	assert_false(fx.feeds("a"))
