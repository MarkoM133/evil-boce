class_name MatchStatusArc
extends Control
## What lasts on a hero as an arc of small icons right over its head (Marko 2026-12-01, picked through mockups as
## L1, "S2, only on hover or selection"; docs/private/mockups/assist-look/odabrano.md): shown for the hero under the
## mouse and the heroes chosen (picked in the Start phase, activated). The match hands over, every frame, where each
## head is on the screen and what lasts on it (MatchHud.lasting_effects); over a closed ball the arc rings the CO2
## Radar's eye when there is one. Drawn on the HUD, so the icons keep their size at any zoom.

const ICON: float = 22.0
const GAP: float = 4.0
## [anchor (screen), [[label, colour, foe, key], ...], ring (true: round an eye at the anchor)]
var arcs: Array = []
static var _icons: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func show_arcs(list: Array) -> void:
	arcs = list
	queue_redraw()


func _draw() -> void:
	for a: Array in arcs:
		var at: Vector2 = a[0]
		var items: Array = a[1]
		var ring: bool = a[2]
		var n: int = items.size()
		if n == 0:
			continue
		# A tight arc right over the head, its ends a little over it and the middle highest; the icons just clear
		# of each other. Round an eye it opens wider so the eye stays in its middle.
		var span: float = minf(150.0, 45.0 * (n - 1)) + (50.0 if ring else 0.0)
		var step: float = deg_to_rad(span / float(maxi(n - 1, 1)))
		var rad: float = maxf(ICON * (1.6 if ring else 1.2), (ICON + GAP) / (2.0 * sin(step * 0.5)) if n > 1 else 0.0)
		var centre: Vector2 = at if ring else at + Vector2(0, rad * cos(deg_to_rad(span * 0.5)) - ICON * 0.6)
		for i: int in n:
			var t: float = 0.5 if n == 1 else float(i) / float(n - 1)
			var ang: float = deg_to_rad(-90.0 - span * 0.5 + span * t)
			var p: Vector2 = centre + Vector2(cos(ang), sin(ang)) * rad
			var it: Array = items[i]
			var col: Color = it[1]
			draw_texture_rect(_icon(str(it[3]), col), Rect2(p - Vector2(ICON, ICON) * 0.5, Vector2(ICON, ICON)), false)


## The icon of an effect: a dark disc with a ring and a sign in the effect's colour (from the mockups).
static func _icon(key: String, col: Color) -> Texture2D:
	var id: String = key + col.to_html(false)
	if _icons.has(id):
		return _icons[id]
	var c: String = "#" + col.to_html(false)
	var sign: String
	match key:
		"infected":
			sign = '<circle r="5" fill="%s"/><circle cx="-5.5" cy="-4" r="2.2" fill="%s"/><circle cx="5.5" cy="4" r="2.2" fill="%s"/>' % [c, c, c]
		"no_roll":
			sign = '<circle r="6.5" fill="none" stroke="%s" stroke-width="2.4"/><line x1="-4.6" y1="4.6" x2="4.6" y2="-4.6" stroke="%s" stroke-width="2.4"/>' % [c, c]
		"stun":
			sign = '<path d="M-6 0L-1 -6L0 -1L6 -3L1 6L0 1Z" fill="%s"/>' % c
		"half_speed":
			sign = '<text y="5" text-anchor="middle" font-family="sans-serif" font-weight="bold" font-size="13" fill="%s">½</text>' % c
		"swapped":
			sign = '<path d="M-6 -3h10l-3 -3M6 3h-10l3 3" fill="none" stroke="%s" stroke-width="2"/>' % c
		"undead":
			sign = '<path d="M0 6L-6 0A3.4 3.4 0 0 1 0 -4A3.4 3.4 0 0 1 6 0Z" fill="none" stroke="%s" stroke-width="2"/>' % c
		"immune_kb":
			sign = '<path d="M0 -7L6 -4V1C6 4 3 6 0 7C-3 6 -6 4 -6 1V-4Z" fill="none" stroke="%s" stroke-width="2"/>' % c
		"no_battle":
			sign = '<path d="M-5 -5L5 5M5 -5L-5 5" stroke="%s" stroke-width="2.4"/>' % c
		"no_energy":
			sign = '<path d="M1 -7L-4 1H0L-1 7L4 -1H0Z" fill="%s"/><line x1="-6" y1="6" x2="6" y2="-6" stroke="%s" stroke-width="1.6"/>' % [c, c]
		"half_hp":
			# A heart, its left half filled (Galdandy, pick H1).
			sign = '<path d="M0 7L-6.5 0.5A3.8 3.8 0 0 1 0 -4A3.8 3.8 0 0 1 6.5 0.5Z" fill="none" stroke="%s" stroke-width="1.8"/><path d="M0 7L-6.5 0.5A3.8 3.8 0 0 1 0 -4Z" fill="%s"/>' % [c, c]
		"asleep":
			sign = '<path d="M-5 -5H1L-5 2H1M2 1H6L2 6H6" fill="none" stroke="%s" stroke-width="2"/>' % c
		"marked":
			sign = '<circle r="5.5" fill="none" stroke="%s" stroke-width="1.8"/><circle r="1.8" fill="%s"/><path d="M0 -8V-4M0 4V8M-8 0H-4M4 0H8" stroke="%s" stroke-width="1.8"/>' % [c, c, c]
		"last_stand":
			sign = '<circle cx="-1" cy="1.5" r="4.6" fill="%s"/><path d="M2.4 -2L5 -5M5 -7.5V-5H7.5" fill="none" stroke="%s" stroke-width="1.8"/>' % [c, c]
		"grudge":
			sign = '<path d="M-6 6L5 -5M-6 -5L5 6M5 -5V-1.5M5 -5H1.5M-6 -5V-1.5M-6 -5H-2.5" fill="none" stroke="%s" stroke-width="2"/>' % c
		"held":
			sign = '<circle r="5.5" fill="none" stroke="%s" stroke-width="1.8"/><path d="M-9 -4L9 5M-8 6L8 -6M0 -9V9" stroke="%s" stroke-width="1.5"/>' % [c, c]
		"jewel":
			sign = '<path d="M-6 -2L-3 -6H3L6 -2L0 7ZM-6 -2H6M-3 -6L0 -2L3 -6M0 -2V7" fill="none" stroke="%s" stroke-width="1.6" stroke-linejoin="round"/>' % c
		"hidden":
			sign = '<path d="M-7 6L6 -7M7 5L-5 -6M-8 0L8 2" stroke="%s" stroke-width="1.8"/>' % c
		"taxed":
			sign = '<path d="M1 -7L-4 1H0L-1 7L4 -1H0Z" fill="%s"/>' % c
		"no_cards":
			sign = '<rect x="-4" y="-6" width="8" height="12" rx="1" fill="none" stroke="%s" stroke-width="1.8"/><path d="M-6 6L6 -6" stroke="%s" stroke-width="1.8"/>' % [c, c]
		"no_dmg":
			sign = '<path d="M0 -7L6 -4V1C6 4 3 6 0 7C-3 6 -6 4 -6 1V-4Z" fill="%s"/>' % c
		"doomed":
			sign = '<text y="5" text-anchor="middle" font-family="sans-serif" font-weight="bold" font-size="14" fill="%s">!</text>' % c
		_:
			sign = '<text y="4.5" text-anchor="middle" font-family="sans-serif" font-weight="bold" font-size="11" fill="%s">%s</text>' % [c, key.substr(0, 1).to_upper()]
	var svg: String = '<svg xmlns="http://www.w3.org/2000/svg" width="44" height="44" viewBox="-11 -11 22 22">' + \
		'<circle r="10" fill="#141414" stroke="%s" stroke-width="2"/>%s</svg>' % [c, sign]
	var img := Image.new()
	img.load_svg_from_string(svg, 1.0)
	var tex := ImageTexture.create_from_image(img)
	_icons[id] = tex
	return tex
