extends GutTest

const SAMPLE: String = """{
  "version": 7,
  "cards": [
    {"id": "OP1-001", "name": "Luffy", "type": "Hero", "color": "Cyan", "wt": 2,
     "stats": {"hp": 8, "rng": 4}, "sprite": "sprites/OP1-001.png"},
    {"id": "OP1-005", "name": "Kaido", "type": "Hero", "color": "Blue", "wt": 3.0,
     "stats": {"hp": 12, "rng": 3}, "ballColor": "#123456", "ballColor2": "#761976"},
    {"id": "OP1-009", "name": "Observation Haki", "type": "Action"},
    {"id": "OP1-099", "name": "Gone", "type": "Hero", "deleted": true}
  ]
}"""


func test_parse_heroes() -> void:
	var db := CardDb.new()
	db.root_dir = "C:/data-root"
	db.parse(SAMPLE)
	assert_true(db.is_ok())
	assert_eq(db.version, 7)
	assert_eq(db.card_count, 3)
	assert_eq(db.heroes.size(), 2)
	var luffy: HeroDef = db.heroes[0]
	assert_eq(luffy.id, "OP1-001")
	assert_eq(luffy.set_code, "OP1")
	assert_eq(luffy.wt, 2)
	assert_eq(luffy.rng, 4)
	assert_eq(luffy.hp, 8)
	assert_eq(luffy.ball_color, Palette.hero("Cyan"))
	assert_eq(luffy.sprite_path, "C:/data-root/data/sprites/OP1-001.png")
	var kaido: HeroDef = db.heroes[1]
	assert_eq(kaido.wt, 3)
	assert_eq(kaido.ball_color, Color("#123456"))
	assert_eq(kaido.ball_accent, Color("#761976"))
	assert_eq(kaido.sprite_path, "")


func test_bad_json() -> void:
	var db := CardDb.new()
	db.parse("not json")
	assert_false(db.is_ok())
	assert_eq(db.heroes.size(), 0)


func test_missing_folder() -> void:
	var db: CardDb = CardDb.load_from("Z:/does/not/exist")
	assert_false(db.is_ok())


## The logo's grab animation (2026-11-13): its layers come from the shared folder's branding/logo-anim, all of them
## or none (the menu keeps the still logo then).
func test_the_logo_animation_needs_all_its_layers() -> void:
	var root: String = ProjectSettings.globalize_path("user://test_logo_anim")
	var dir: String = root.path_join("data").path_join(CardDb.LOGO_ANIM_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	var db := CardDb.new()
	db.root_dir = root
	assert_eq(db.logo_anim_dir(), "", "no layers")
	assert_null(db.logo_clean())
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	for f: String in CardDb.LOGO_ANIM_FILES:
		if f != "eyes.png":
			img.save_png(dir.path_join(f))
	assert_eq(db.logo_anim_dir(), "", "one missing")
	img.save_png(dir.path_join("eyes.png"))
	assert_eq(db.logo_anim_dir(), dir)
	assert_not_null(db.logo_clean())
	for f: String in CardDb.LOGO_ANIM_FILES:
		DirAccess.remove_absolute(dir.path_join(f))


## Card Studio's portraits (2026-12-22): the picture of a hero carries its frame, and a slot of any shape shows that
## part. The same numbers as test/portraits.test.mjs.
func test_a_portrait_says_what_a_panel_shows() -> void:
	var root: String = ProjectSettings.globalize_path("user://test_portraits")
	DirAccess.make_dir_recursive_absolute(root.path_join("data/thumbs"))
	var img := Image.create(1000, 700, false, Image.FORMAT_RGB8)
	img.save_jpg(root.path_join("data/thumbs/OP1-001.aa.jpg"))
	img.save_jpg(root.path_join("data/thumbs/OP1-005.aa.jpg"))
	img.save_jpg(root.path_join("data/thumbs/OP1-007.aa.jpg"))
	var f := FileAccess.open(root.path_join("data/portraits.json"), FileAccess.WRITE)
	f.store_string('{"version": 1, "cards": {"OP1-001": {"x": 0.2, "y": 0.3, "h": 0.4, "art": "art/a.png|0.5,0.5,1"}, "OP1-005": {"x": 0.2, "y": 0.3, "h": 0.4, "end": {"x": 0.2, "y": 0.5, "h": 0.2}}}}')
	f.close()
	var db := CardDb.new()
	db.root_dir = root
	db.parse('{"version": 1, "cards": [{"id": "OP1-001", "name": "Luffy", "type": "Hero", "image": "images/OP1-001.aa.png"}, {"id": "OP1-005", "name": "Kaido", "type": "Hero", "image": "images/OP1-005.aa.png"}, {"id": "OP1-007", "name": "Zoro", "type": "Hero", "image": "images/OP1-007.aa.png"}]}')
	var tex: Texture2D = db.thumb("OP1-001")
	var px: Vector2 = tex.get_size()
	var wide: Rect2 = HeroSlice.portrait_region(tex, 1.1)
	assert_almost_eq(wide.position * px, Vector2(46, 70), Vector2(0.01, 0.01))
	assert_almost_eq(wide.size * px, Vector2(308, 280), Vector2(0.01, 0.01))
	var tall: Rect2 = HeroSlice.portrait_region(tex, 0.8)
	assert_almost_eq(tall.position * px, Vector2(60, 35), Vector2(0.01, 0.01))
	assert_almost_eq(tall.size * px, Vector2(280, 350), Vector2(0.01, 0.01))
	assert_eq(HeroSlice.card_art_region(tex, 1.1), wide, "the menu's strip too")
	assert_false(HeroSlice.portrait_region(db.thumb("OP1-007"), 1.1).has_area(), "without a frame it is cut as before")
	assert_true(HeroSlice.card_art_region(db.thumb("OP1-007"), 1.1).has_area())
	# One place with a frame of its own: the end screen and other tall tiles; the rest show the common frame.
	var own: Texture2D = db.thumb("OP1-005")
	var end_part: Rect2 = HeroSlice.portrait_region(own, 0.8, &"end")
	assert_almost_eq(end_part.size * px, Vector2(140, 175), Vector2(0.01, 0.01))
	assert_eq(HeroSlice.portrait_region(own, 0.8), end_part, "a tall tile with no place named")
	assert_eq(HeroSlice.portrait_region(own, 0.8, &"match"), tall, "a tall panel in a match keeps the common frame")
	assert_eq(HeroSlice.portrait_region(own, 1.1), wide)


## An Assist's frame (2026-12-22) is for the Assists box of a match alone. The same numbers as test/portraits.test.mjs.
func test_an_assist_has_a_frame_for_the_assists_box_only() -> void:
	var root: String = ProjectSettings.globalize_path("user://test_assist_frames")
	DirAccess.make_dir_recursive_absolute(root.path_join("data/thumbs"))
	var img := Image.create(750, 1050, false, Image.FORMAT_RGB8)
	img.save_jpg(root.path_join("data/thumbs/OP1-040.aa.jpg"))
	img.save_jpg(root.path_join("data/thumbs/OP1-041.aa.jpg"))
	var f := FileAccess.open(root.path_join("data/portraits.json"), FileAccess.WRITE)
	f.store_string('{"version": 1, "cards": {"OP1-040": {"x": 0.5, "y": 0.3, "h": 0.18, "art": "art/a.png|0.5,0.5,1"}}}')
	f.close()
	var db := CardDb.new()
	db.root_dir = root
	db.parse('{"version": 1, "cards": [{"id": "OP1-040", "name": "Chopper", "type": "Assist", "image": "images/OP1-040.aa.png"}, {"id": "OP1-041", "name": "Usopp", "type": "Assist", "image": "images/OP1-041.aa.png"}]}')
	var tex: Texture2D = db.thumb("OP1-040")
	var px: Vector2 = tex.get_size()
	var part: Rect2 = HeroSlice.portrait_region(tex, 104.0 / 46.0, HeroSlice.ASSIST_PLACE)
	assert_almost_eq(part.position * px, Vector2(161.35, 220.5), Vector2(0.01, 0.01))
	assert_almost_eq(part.size * px, Vector2(427.3, 189), Vector2(0.01, 0.01))
	assert_false(HeroSlice.portrait_region(tex, 1.1).has_area(), "any other tile cuts it as before")
	assert_false(HeroSlice.portrait_region(tex, 0.8, &"end").has_area())
	assert_false(HeroSlice.portrait_region(db.thumb("OP1-041"), 104.0 / 46.0, HeroSlice.ASSIST_PLACE).has_area(), "without a frame the box shows its band")


## An Assist's frame on its art itself (2026-12-27): cut out of the art, any part of it; without the file the box goes
## back to the card. The same numbers as test/portraits.test.mjs.
func test_an_assist_frame_on_the_art_itself() -> void:
	var part: Rect2 = HeroSlice.cut_of(Vector2(1920, 1080), CardDb.ASSIST_ASPECT, Vector3(0.25, 0.5, 0.4), Rect2(0, 0, 1, 1))
	assert_almost_eq(part.position, Vector2(0, 324), Vector2(0.01, 0.01))
	assert_almost_eq(part.size, Vector2(976.7, 432), Vector2(0.01, 0.01))
	var root: String = ProjectSettings.globalize_path("user://test_assist_art")
	DirAccess.make_dir_recursive_absolute(root.path_join("data/art"))
	var img := Image.create(960, 540, false, Image.FORMAT_RGB8)
	img.fill_rect(Rect2i(0, 0, 480, 540), Color.RED)
	img.save_png(root.path_join("data/art/a.png"))
	var f := FileAccess.open(root.path_join("data/portraits.json"), FileAccess.WRITE)
	var frame: String = '{"x": 0.5, "y": 0.3, "h": 0.18, "pic": {"x": 0.2, "y": 0.5, "h": 0.3}}'
	f.store_string('{"version": 1, "cards": {"OP1-040": %s, "OP1-041": %s, "OP1-042": {"x": 0.5, "y": 0.3, "h": 0.18}}}' % [frame, frame])
	f.close()
	var db := CardDb.new()
	db.root_dir = root
	db.parse('{"version": 1, "cards": [{"id": "OP1-040", "type": "Assist", "art": "art/a.png"}, {"id": "OP1-041", "type": "Assist", "art": "art/gone.png"}, {"id": "OP1-042", "type": "Assist", "art": "art/a.png"}]}')
	var tex: Texture2D = db.assist_pic("OP1-040")
	assert_not_null(tex)
	assert_almost_eq(tex.get_size().aspect(), CardDb.ASSIST_ASPECT, 0.02)
	assert_almost_eq(tex.get_image().get_pixel(5, 5).r, 1.0, 0.02, "the left of the art")
	assert_null(db.assist_pic("OP1-041"), "no file: the card is cut")
	assert_null(db.assist_pic("OP1-042"), "a frame on the card only")
	db.portraits.erase("OP1-042")
	db._assist_pics.clear()
	assert_almost_eq(db.assist_pic("OP1-042").get_size().aspect(), CardDb.ASSIST_ASPECT, 0.02, "no frame at all: a cut of the art, not squeezed")
	assert_almost_eq(CardDb.start_pic(Vector2(1920, 1080)), Vector3(0.5, 0.4252, 0.7863), Vector3.ONE * 0.0001)
	assert_almost_eq(CardDb.start_pic(Vector2(1000, 400)), Vector3(0.5, 0.5, 1.0), Vector3.ONE * 0.0001)
