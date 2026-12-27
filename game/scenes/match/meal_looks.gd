class_name MealLooks
extends RefCounted
## The meals a cook puts on the table, as real food on a real plate (Marko 2026-12-26, pick J1): meat on a bone, a
## spicy curry with a chilli standing in its rice, and a pudding with a cherry. Built from plain meshes, no pictures.

const SCALE: float = 1.22
const NAMES: Dictionary[String, String] = {CoreState.MEAT: "MEAT", CoreState.CURRY: "SPICY CURRY", CoreState.DESSERT: "DESSERT"}
const GIVES: Dictionary[String, String] = {CoreState.MEAT: "Heals 2 HP", CoreState.CURRY: "+1000 Power this turn", CoreState.DESSERT: "Its player draws 1 card"}
const CRUMBS: Dictionary[String, Array] = {
	CoreState.MEAT: [Color("a4481c"), Color("c4642a"), Color("fff6df")],
	CoreState.CURRY: [Color("d8420f"), Color("fffaf0"), Color("f0a02a")],
	CoreState.DESSERT: [Color("ffd75e"), Color("7a3410"), Color("ffffff")],
}
const PORCELAIN := Color("f6f3ec")
const BLUE := Color("2f6fd6")

static var _mats: Dictionary[String, StandardMaterial3D] = {}


## A whole meal: the plate and, as its child "Food", what is on it.
static func meal(kind: String) -> Node3D:
	var n := Node3D.new()
	n.scale = Vector3.ONE * SCALE
	const R: float = 0.62
	_add(n, _cylinder(R, R * 0.62, 0.09), PORCELAIN, Vector3(0, 0.05, 0), 0.25)
	_add(n, _ring(R - 0.09, R), PORCELAIN, Vector3(0, 0.10, 0), 0.25).scale = Vector3(1, 0.6, 1)
	_add(n, _ring(R - 0.035, R + 0.01), BLUE, Vector3(0, 0.115, 0), 0.3).scale = Vector3(1, 0.5, 1)
	var f: Node3D = food(kind)
	f.position.y = 0.12
	n.add_child(f)
	return n


static func food(kind: String) -> Node3D:
	var f := Node3D.new()
	f.name = "Food"
	match kind:
		CoreState.MEAT:
			f.rotation_degrees.y = 28.0
			_add(f, _ball(0.27), Color("a4481c"), Vector3(0, 0.24, 0), 0.35).scale = Vector3(1.25, 0.95, 0.98)
			_add(f, _ball(0.2), Color("c4642a"), Vector3(-0.02, 0.33, 0.06), 0.3).scale = Vector3(1.2, 0.75, 0.9)
			_add(f, _cylinder(0.06, 0.06, 1.12), Color("fff6df"), Vector3(0, 0.24, 0)).rotation_degrees.z = 90.0
			for x: float in [-0.57, 0.57]:
				for z: float in [-0.06, 0.06]:
					_add(f, _ball(0.092), Color("fff6df"), Vector3(x, 0.25, z))
		CoreState.CURRY:
			_add(f, _cylinder(0.46, 0.4, 0.05), Color("d8420f"), Vector3(0, 0.03, 0), 0.18)
			_add(f, _ball(0.27), Color("fffaf0"), Vector3(-0.15, 0.08, -0.05), 0.8)
			for p: Vector3 in [Vector3(0.2, 0.09, 0.14), Vector3(0.28, 0.09, -0.12), Vector3(0.08, 0.09, 0.28)]:
				_add(f, _ball(0.075), Color("f0a02a"), p)
			var chilli := Node3D.new()
			chilli.position = Vector3(-0.13, 0.34, -0.03)
			chilli.rotation_degrees.z = -24.0
			f.add_child(chilli)
			_add(chilli, _cylinder(0.075, 0.012, 0.42), Color("ef1c12"), Vector3(0, 0.16, 0), 0.2)
			_add(chilli, _ball(0.08), Color("ef1c12"), Vector3(0, 0.37, 0), 0.2).scale = Vector3(1, 0.7, 1)
			_add(chilli, _cylinder(0.02, 0.03, 0.12), Color("2f9a3a"), Vector3(0, 0.46, 0))
		CoreState.DESSERT:
			_add(f, _cylinder(0.24, 0.35, 0.36), Color("ffd75e"), Vector3(0, 0.18, 0), 0.25)
			_add(f, _cylinder(0.25, 0.27, 0.07), Color("7a3410"), Vector3(0, 0.37, 0), 0.12)
			_add(f, _ball(0.15), Color.WHITE, Vector3(0, 0.43, 0), 0.7).scale = Vector3(1.1, 0.8, 1.1)
			_add(f, _ball(0.1), Color("e8103c"), Vector3(0, 0.58, 0), 0.12)
			_add(f, _cylinder(0.012, 0.012, 0.16), Color("3f7d2a"), Vector3(0.03, 0.7, 0)).rotation_degrees.z = -18.0
	return f


## One crumb of it.
static func crumb(kind: String, i: int, r: float) -> MeshInstance3D:
	var list: Array = CRUMBS.get(kind, [Color.WHITE])
	var c: Color = list[i % list.size()]
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 8
	m.rings = 4
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _mat(c, 0.55)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _add(to: Node3D, mesh: Mesh, color: Color, at: Vector3, rough: float = 0.55) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(color, rough)
	mi.position = at
	to.add_child(mi)
	return mi


static func _mat(color: Color, rough: float) -> StandardMaterial3D:
	var key: String = "%s|%.2f" % [color.to_html(), rough]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		_mats[key] = m
	return _mats[key]


static func _cylinder(top: float, bottom: float, height: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = 32
	return m


static func _ball(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 24
	m.rings = 12
	return m


static func _ring(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 40
	m.ring_segments = 12
	return m
