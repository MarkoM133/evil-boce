class_name CardDb
extends RefCounted
## Reads cards.json and images straight from the shared data folder. Loaded when a match or
## the sandbox starts, kept until it ends.

const PLACEHOLDER_FX: String = "res://data/placeholders/card_fx.json"

var root_dir: String = ""
var version: int = 0
var card_count: int = 0
## Card id -> small image in data/thumbs/ (same name as the full image, as .jpg).
var thumbs: Dictionary[String, String] = {}
var heroes: Array[HeroDef] = []
## Card id -> its standee sprite (heroes and evolutions that have one).
var sprite_paths: Dictionary[String, String] = {}
## The art of each card (data/art/…) and how the card crops it ({x, y, zoom}): a companion's token shows it.
var art_paths: Dictionary[String, String] = {}
## A companion's 3D model (.glb in the shared folder; Card Studio › Look), by card id (Marko 2026-12-02).
var model_paths: Dictionary[String, String] = {}
var art_crops: Dictionary[String, Dictionary] = {}
## A card's subtype (Companion), and the rule terms of data/terms.json ({name, text, subtype?}), for the
## box beside a card (Marko 2026-11-21).
var subtypes: Dictionary[String, String] = {}
var terms: Array[Dictionary] = []
## Which part of a hero's card its panels show (data/portraits.json, Card Studio > Portraits): middle x, y and height,
## in 0..1 of the card; under "" the common frame, under a place (HeroSlice.PLACES) its own one.
var portraits: Dictionary[String, Dictionary] = {}
## An Assist's frame on its art itself ("pic" in portraits.json, Marko 2026-12-27): middle x, y and height in 0..1 of the
## art; and the pictures cut by them (assist_pic).
var art_frames: Dictionary[String, Vector3] = {}
var _assist_pics: Dictionary[String, Texture2D] = {}
## Rules-side view of the same cards (placeholder fx applied).
var catalog: CardCatalog = CardCatalog.new()
var error: String = ""

var _textures: Dictionary[String, Texture2D] = {}
## The shape of a picture in the Assists box (js/portraits.js), and the size its cut is kept at.
const ASSIST_ASPECT: float = 104.0 / 46.0
const ASSIST_PIC_PX := Vector2i(416, 184)
## Core hex tokens cut out of their cards (core_token).
var _tokens: Dictionary[String, Texture2D] = {}


## `root` is the shared folder (the one with data/, decks/, ...).
static func load_from(root: String) -> CardDb:
	var db := CardDb.new()
	db.root_dir = root
	var path: String = db.data_dir().path_join("cards.json")
	if not FileAccess.file_exists(path):
		db.error = "cards.json not found in %s" % db.data_dir()
		return db
	db.parse(FileAccess.get_file_as_string(path))
	return db


func data_dir() -> String:
	return root_dir.path_join("data")


func parse(text: String) -> void:
	heroes.clear()
	sprite_paths.clear()
	art_paths.clear()
	model_paths.clear()
	art_crops.clear()
	subtypes.clear()
	terms.clear()
	portraits.clear()
	art_frames.clear()
	_assist_pics.clear()
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		error = "cards.json is not valid JSON (line %d)" % json.get_error_line()
		return
	var doc: Dictionary = json.data
	version = JsonUtil.as_int(doc.get("version", 0))
	catalog = CardCatalog.from_doc(doc)
	if FileAccess.file_exists(PLACEHOLDER_FX):
		catalog.apply_fx_overrides(JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string(PLACEHOLDER_FX))))
	# The described tags, edited in the web app; the first tag rule no longer reads them (GDD 10, 2026-11-16).
	var traits_path: String = data_dir().path_join("traits.json")
	if FileAccess.file_exists(traits_path):
		var td: Variant = JSON.parse_string(FileAccess.get_file_as_string(traits_path))
		catalog.set_traits(JsonUtil.as_array(JsonUtil.as_dict(td).get("traits", [])))
	# Sets: cards per Draft pack (web app, Card editor › Sets).
	var sets_path: String = data_dir().path_join("sets/sets.json")
	if FileAccess.file_exists(sets_path):
		catalog.set_sets(JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string(sets_path))))
	var cards: Array = JsonUtil.as_array(doc.get("cards", []))
	card_count = 0
	for c: Variant in cards:
		if not c is Dictionary:
			continue
		var card: Dictionary = c
		if JsonUtil.as_bool(card.get("deleted", false)):
			continue
		card_count += 1
		var image: String = str(card.get("image", ""))
		if not image.is_empty():
			thumbs[str(card.get("id", ""))] = data_dir().path_join("thumbs/%s.jpg" % image.get_file().get_basename())
		var art: String = str(card.get("art", ""))
		if not art.is_empty():
			art_paths[str(card.get("id", ""))] = data_dir().path_join(art)
			art_crops[str(card.get("id", ""))] = JsonUtil.as_dict(card.get("artCrop", {}))
		if not str(card.get("subtype", "")).is_empty():
			subtypes[str(card.get("id", ""))] = str(card.get("subtype", ""))
		var model: String = str(card.get("model", ""))
		if not model.is_empty():
			model_paths[str(card.get("id", ""))] = data_dir().path_join(model)
		var sprite: String = str(card.get("sprite", ""))
		if not sprite.is_empty():
			sprite_paths[str(card.get("id", ""))] = data_dir().path_join(sprite)
		if str(card.get("type", "")) == "Hero":
			heroes.append(HeroDef.from_card(card, data_dir()))
	heroes.sort_custom(func(a: HeroDef, b: HeroDef) -> bool: return a.id < b.id)
	var portraits_path: String = data_dir().path_join("portraits.json")
	if FileAccess.file_exists(portraits_path):
		var faces: Dictionary = JsonUtil.as_dict(JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string(portraits_path))).get("cards", {}))
		for id: String in faces:
			var f: Dictionary = JsonUtil.as_dict(faces[id])
			if _face(f).z > 0.0:
				var places: Dictionary[StringName, Vector3] = {&"": _face(f)}
				for place: StringName in HeroSlice.PLACES:
					var own: Vector3 = _face(JsonUtil.as_dict(f.get(String(place), {})))
					if own.z > 0.0:
						places[place] = own
				portraits[id] = places
			var on_art: Vector3 = _face(JsonUtil.as_dict(f.get("pic", {})))
			if on_art.z > 0.0:
				art_frames[id] = on_art
	var terms_path: String = data_dir().path_join("terms.json")
	if FileAccess.file_exists(terms_path):
		for t: Variant in JsonUtil.as_array(JsonUtil.as_dict(JSON.parse_string(FileAccess.get_file_as_string(terms_path))).get("terms", [])):
			var term: Dictionary = JsonUtil.as_dict(t)
			if not str(term.get("name", "")).strip_edges().is_empty():
				terms.append(term)


## The card's own art (not the rendered card), or null.
func art_of(card_id: String) -> Texture2D:
	return texture(art_paths[card_id]) if art_paths.has(card_id) else null


## The rule terms a card uses (Marko 2026-11-21): its subtype, then each term its text names (whole words, any
## case, longest first so "hide inside" is not also "hide"), each once: [{name, text}].
func terms_of(card_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var card: CardDef = catalog.get_card(card_id)
	if card == null:
		return out
	var sub: String = str(subtypes.get(card_id, "")).to_lower()
	var words: Array[Dictionary] = []
	for t: Dictionary in terms:
		if JsonUtil.as_bool(t.get("subtype", false)):
			if not sub.is_empty() and str(t["name"]).to_lower() == sub:
				out.append(t)
		else:
			words.append(t)
	words.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["name"]).length() > str(b["name"]).length())
	var text: String = " %s " % card.text.to_lower()
	for t: Dictionary in words:
		var rx := RegEx.create_from_string("(?<![\\p{L}\\p{N}])%s(?![\\p{L}\\p{N}])" % _rx_escape(str(t["name"]).to_lower()))
		var m: RegExMatch = rx.search(text)
		if m != null:
			out.append(t)
			text = text.substr(0, m.get_start()) + " ".repeat(m.get_end() - m.get_start()) + text.substr(m.get_end())
	return out


static func _rx_escape(s: String) -> String:
	var out: String = ""
	for ch: String in s:
		out += ("\\" + ch) if ".*+?^${}()|[]\\/".contains(ch) else ch
	return out


func is_ok() -> bool:
	return error.is_empty()


func sprite(hero: HeroDef) -> Texture2D:
	return texture(hero.sprite_path)


## A companion's 3D model, read from its .glb (a new scene each call), or null when it has none or it does not load.
func model_of(card_id: String) -> Node3D:
	var path: String = model_paths.get(card_id, "")
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var doc := GLTFDocument.new()
	var gs := GLTFState.new()
	if doc.append_from_file(path, gs) != OK:
		push_warning("CardDb: cannot read the model " + path)
		return null
	return doc.generate_scene(gs) as Node3D


## The standee of a hero or an evolution card, or null when it has none.
func sprite_of(card_id: String) -> Texture2D:
	return texture(sprite_paths[card_id]) if sprite_paths.has(card_id) else null


## The logo on a hero's ball: its own (Marko 2026-11-07), else its set's, else null (a star then).
func hero_emblem(hero: HeroDef) -> Texture2D:
	if hero == null:
		return null
	var own: Texture2D = texture(hero.emblem_path) if not hero.emblem_path.is_empty() else null
	return own if own != null else emblem(hero.set_code)


func emblem(set_code: String) -> Texture2D:
	return texture(data_dir().path_join("branding/emblem-%s.png" % set_code))


## The card's large image (data/large/, about 2000 px wide), or null.
func large(card_id: String) -> Texture2D:
	if not thumbs.has(card_id):
		return null
	return _framed(card_id, texture(thumbs[card_id].replace("/thumbs/", "/large/")))


## The card's small image, or null.
func thumb(card_id: String) -> Texture2D:
	return _framed(card_id, texture(thumbs[card_id])) if thumbs.has(card_id) else null


static func _face(f: Dictionary) -> Vector3:
	return Vector3(JsonUtil.as_float(f.get("x", 0.0)), JsonUtil.as_float(f.get("y", 0.0)), JsonUtil.as_float(f.get("h", 0.0)))


## What the Assists box shows of an Assist, cut out of its art, small: by its frame there, or without one by start_pic.
## Null without the art's file, or with only a frame on the card from before (then the box cuts the card). The art is read once, and only the cut is kept.
func assist_pic(card_id: String) -> Texture2D:
	if _assist_pics.has(card_id):
		return _assist_pics[card_id]
	var out: Texture2D = null
	if (art_frames.has(card_id) or not portraits.has(card_id)) and art_paths.has(card_id) and FileAccess.file_exists(art_paths[card_id]):
		var img: Image = Image.load_from_file(art_paths[card_id])
		if img != null and not img.is_empty():
			var px := Vector2(img.get_size())
			var frame: Vector3 = art_frames[card_id] if art_frames.has(card_id) else start_pic(px)
			var part: Rect2 = HeroSlice.cut_of(px, ASSIST_ASPECT, frame, Rect2(0, 0, 1, 1))
			img = img.get_region(Rect2i(part))
			if img.get_width() > ASSIST_PIC_PX.x:
				img.resize(ASSIST_PIC_PX.x, ASSIST_PIC_PX.y, Image.INTERPOLATE_TRILINEAR)
			img.generate_mipmaps()
			out = ImageTexture.create_from_image(img)
	_assist_pics[card_id] = out
	return out


## The part of an art nobody framed: as wide as it goes, near its top where the faces are, never squeezed (Marko
## 2026-12-27). The same rule as startPic in js/portraits.js: change both.
static func start_pic(px: Vector2) -> Vector3:
	var h: float = minf(1.0, px.x / ASSIST_ASPECT / px.y)
	return Vector3(0.5, (1.0 - h) * 0.15 + h * 0.5, h)


## The picture carries the frames of its hero's portrait (HeroSlice.portrait_region).
func _framed(card_id: String, tex: Texture2D) -> Texture2D:
	if tex != null and portraits.has(card_id):
		tex.set_meta(&"portrait", portraits[card_id])
	return tex


## The hex token in the middle of a core card, cut out with the white card around it made
## transparent (Marko 2026-11-02: no white squares in the setup tray); cached.
func core_token(card_id: String) -> Texture2D:
	if _tokens.has(card_id):
		return _tokens[card_id]
	var tex: Texture2D = thumb(card_id)
	if tex == null:
		return null
	var src: Image = tex.get_image()
	if src == null:
		return null
	var sz := Vector2(src.get_width(), src.get_height())
	var img: Image = src.get_region(Rect2i(Vector2i(CORE_HEX.position * sz), Vector2i(CORE_HEX.size * sz)))
	img.convert(Image.FORMAT_RGBA8)
	var w: int = img.get_width()
	var h: int = img.get_height()
	# White reached in a straight line from any edge goes; the token's white letters stay.
	for y: int in h:
		var x: int = 0
		while x < w and _whitish(img.get_pixel(x, y)):
			img.set_pixel(x, y, Color(0, 0, 0, 0))
			x += 1
		x = w - 1
		while x >= 0 and _whitish(img.get_pixel(x, y)):
			img.set_pixel(x, y, Color(0, 0, 0, 0))
			x -= 1
	for x: int in w:
		var y: int = 0
		while y < h and _whitish(img.get_pixel(x, y)):
			img.set_pixel(x, y, Color(0, 0, 0, 0))
			y += 1
		y = h - 1
		while y >= 0 and _whitish(img.get_pixel(x, y)):
			img.set_pixel(x, y, Color(0, 0, 0, 0))
			y -= 1
	var out: Texture2D = ImageTexture.create_from_image(img)
	_tokens[card_id] = out
	return out


static func _whitish(c: Color) -> bool:
	return c.a == 0.0 or (c.r > 0.78 and c.g > 0.78 and c.b > 0.78)


## A core's face-down back, by family (data/cores/<Family> Cardback.png), or null.
## A hidden core's back by its family; `card` null and `placeholder` "?Power" (an online guest's view of
## the other side's face-down core) gives that family's back.
func core_back(card: CardDef, placeholder: String = "") -> Texture2D:
	var family: String = card.core_family() if card != null else placeholder.trim_prefix(NetProtocol.PLACEHOLDER_CARD)
	return texture(data_dir().path_join("cores/%s Cardback.png" % family)) if not family.is_empty() else null


## Where the hex sits on a core image: a 1500 × 2100 page with the token (white rim included)
## right in the middle, measured off the pixels.
const CORE_HEX := Rect2(370.0 / 1500.0, 618.0 / 2100.0, 744.0 / 1500.0, 862.0 / 2100.0)


## A set's Draft pack picture (data/sets/<code>/pack.png), else the default pack, or null.
func pack_image(set_code: String) -> Texture2D:
	var tex: Texture2D = texture(data_dir().path_join("sets/%s/pack.png" % set_code)) if not set_code.is_empty() else null
	return tex if tex != null else texture(data_dir().path_join("sets/default/pack.png"))


## What sits behind the pack while a Draft runs (data/sets/<code>/draft-bg.png, else the default one), or null.
func draft_background(set_code: String) -> Texture2D:
	var tex: Texture2D = texture(data_dir().path_join("sets/%s/draft-bg.png" % set_code)) if not set_code.is_empty() else null
	return tex if tex != null else texture(data_dir().path_join("sets/default/draft-bg.png"))


func logo() -> Texture2D:
	return texture(data_dir().path_join("branding/evil-boce-logo.png"))


## The logo's grab animation (MenuLogo): its layers, cut from the logo Marko chose on 2026-11-11 (ZF2).
const LOGO_ANIM_DIR: String = "branding/logo-anim"
const LOGO_ANIM_FILES: Array[String] = ["base_clean.png", "body.png", "finger0.png", "finger1.png", "finger2.png",
	"finger3.png", "eyes.png"]


## The folder of the logo animation's layers, "" when any of them is missing (the menu keeps the still logo).
func logo_anim_dir() -> String:
	var dir: String = data_dir().path_join(LOGO_ANIM_DIR)
	for f: String in LOGO_ANIM_FILES:
		if not FileAccess.file_exists(dir.path_join(f)):
			return ""
	return dir


## The logo without the monster, as the animation starts from (the splash shows it); null without the layers.
func logo_clean() -> Texture2D:
	var dir: String = logo_anim_dir()
	return texture(dir.path_join("base_clean.png")) if not dir.is_empty() else null


## Loads an image file from disk once; null if it is missing.
func texture(abs_path: String) -> Texture2D:
	if abs_path.is_empty():
		return null
	if _textures.has(abs_path):
		return _textures[abs_path]
	var tex: Texture2D = null
	if FileAccess.file_exists(abs_path):
		var img: Image = Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	_textures[abs_path] = tex
	return tex
