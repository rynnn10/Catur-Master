extends Node3D
# Papan catur 3D: geser untuk memutar kamera, cubit/roda untuk zoom, ketuk untuk memilih.

signal square_tapped(square: int)

# petak terang, petak gelap, bingkai, latar atas, latar bawah
const THEMES := [
	["eed9b6", "8e5a3b", "4a2a17", "4c2a8a", "0d0a1f"],
	["f2e8d0", "5e8a52", "2f4528", "1f6b45", "04160d"],
	["dce6ee", "4f7391", "22394d", "1678a8", "030b1a"],
	["c9ccd6", "3b3f52", "14151d", "0e4f6e", "04050a"],
	["f6dfe6", "9c4466", "4a1830", "a8326a", "16040e"],
	["fff1c1", "c0632b", "5a2308", "e8762c", "2b0a12"],
	["d7f7f2", "138c86", "06403f", "0fa3b1", "021b26"],
	["e9d8ff", "5b2a9e", "1d0b3f", "ff2e93", "0b0322"],
]
const HEIGHT := [0.0, 0.82, 1.05, 1.2, 0.9, 1.4, 1.56]
const SIDES := 32
const ANIM := 0.42
const WHITE_PIECE := Color("e9d3a6")
const BLACK_PIECE := Color("2e2a52")

var theme_index := 0
var menu := true
var yaw := 0.0
var pitch := 44.0
var zoom := 1.0

# keadaan yang digambar
var pieces := PackedInt32Array()
var selected := -1
var targets: Array = []
var last_from := -1
var last_to := -1
var check := -1
var anim_from := -1
var anim_to := -1
var anim_taken := 0
var taken_square := -1
var rook_from := -1
var rook_to := -1
var anim_time := 1.0 # 0..1

var table: Node3D
var scenery: Node3D
var menu_yaw := 0.0 # putaran halaman utama: berjalan sendiri, bisa digeser
var menu_pitch := 34.0
var menu_zoom := 1.0
var _touched := -10.0 # kapan halaman utama terakhir digeser, detik
var ghost_time := 1.0 # perjalanan bidak termakan ke samping papan, diatur tangan
var dead: Array = [] # bidak termakan, urut waktu
var _graves: Array = []
var _camera := Camera3D.new()
var _sky: ShaderMaterial
var _shown: Array = [] # warna yang sedang tampil, mengejar warna tema
var _spin := 1.0
var _squares: Array = []
var _frame_material: StandardMaterial3D
var _meshes: Array = [null]
var _nodes: Array = [] # 64 MeshInstance3D bidak
var _marks: Array = []
var _materials := {}
var _ghost := MeshInstance3D.new()
var _bits: Array = []
var _cube := BoxMesh.new()
var _ring: ArrayMesh
var _dot: ArrayMesh
var _press := Vector2.ZERO
var _last := Vector2.ZERO
var _dragging := false
var _down := false
var _fingers := {}
var _span := 0.0


static func theme_name(i: int) -> String:
	return UI.s(["Galaksi", "Hutan", "Samudra", "Malam", "Mawar", "Senja", "Pirus", "Neon"][i],
		["Galaxy", "Forest", "Ocean", "Midnight", "Rose", "Sunset", "Teal", "Neon"][i])


func _ready() -> void:
	pieces.resize(64)
	_backdrop()
	_camera.fov = 36
	add_child(_camera)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60
	sun.light_energy = 0.8
	add_child(sun)
	sun.look_at_from_position(Vector3(0.35, 1.0, 0.25) * 10, Vector3.ZERO)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.3
	fill.light_color = Color(0.75, 0.8, 1.0)
	add_child(fill)
	fill.look_at_from_position(Vector3(-0.7, 0.35, -0.5) * 10, Vector3.ZERO)

	for c in THEMES[theme_index]:
		_shown.append(Color(c))
	_frame_material = _material(Color.WHITE, 0.7, false)
	_box(Vector3(9.2, 0.49, 9.2), Vector3(0, -0.375, 0), _frame_material)
	for i in 64:
		var m := _material(Color.WHITE, 0.55, false)
		_box(Vector3(1, 0.12, 1), _center(i) + Vector3(0, -0.06, 0), m)
		_squares.append(m)
	for i in 4:
		_box(Vector3(.34, .16, .34), Vector3(-4.3 if i % 2 == 0 else 4.3, -0.05, -4.3 if i < 2 else 4.3), _material(Color("e0b04a"), 0.3, true))
	for type in range(1, 7):
		_meshes.append(_piece_mesh(type))
	for i in 64:
		var node := MeshInstance3D.new()
		node.visible = false
		add_child(node)
		_nodes.append(node)
	add_child(_ghost)
	table = preload("res://table.gd").new()
	table.board = self
	add_child(table)
	scenery = preload("res://scenery.gd").new()
	add_child(scenery)
	_ring = _disc(.38, .49)
	_dot = _disc(0, .17)


func _backdrop() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.background_canvas_max_layer = -1
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.85, 1.0)
	env.ambient_light_energy = 0.32
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
uniform vec3 top : source_color;
uniform vec3 bottom : source_color;
uniform float stars = 1.0;
void fragment() {
	vec2 v = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	vec3 c = mix(bottom, top, smoothstep(-1.0, 1.1, v.y));
	c += top * 0.55 * exp(-3.0 * length(v - vec2(0.6 * sin(TIME * 0.23), 0.55 + 0.15 * cos(TIME * 0.31))));
	c += top.brg * 0.35 * exp(-3.5 * length(v - vec2(0.7 * cos(TIME * 0.17), -0.5)));
	vec2 g = floor(v * vec2(38.0, 76.0));
	float h = fract(sin(dot(g, vec2(12.9898, 78.233))) * 43758.5453);
	if (h > 0.992) c += vec3(0.6) * (0.5 + 0.5 * sin(TIME * 2.0 + h * 900.0)) * smoothstep(0.45, 0.05, length(fract(v * vec2(38.0, 76.0)) - 0.5)) * stars;
	COLOR = vec4(c, 1.0);
}
"""
	_sky = ShaderMaterial.new()
	_sky.shader = shader
	rect.material = _sky
	layer.add_child(rect)


static func _center(i: int) -> Vector3:
	@warning_ignore("integer_division")
	return Vector3(i % 8 - 3.5, 0, i / 8 - 3.5)


func _material(color: Color, roughness: float, rim: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	if rim:
		m.rim_enabled = true
		m.rim = 0.35
	return m


func _piece_material(white: bool) -> StandardMaterial3D:
	var key := "w" if white else "b"
	if not _materials.has(key):
		var m := _material(WHITE_PIECE if white else BLACK_PIECE, 0.28, true)
		m.metallic = 0.15
		_materials[key] = m
	return _materials[key]


func _box(size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	add_child(node)


# ---------- model bidak dari kode (tanpa berkas 3D) ----------

class Builder:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()

	# urutan titik disesuaikan dengan normalnya (Godot: muka depan searah jarum jam)
	func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
		if (b - a).cross(c - a).dot(na + nb + nc) > 0:
			points.append_array(PackedVector3Array([a, c, b]))
			normals.append_array(PackedVector3Array([na, nc, nb]))
		else:
			points.append_array(PackedVector3Array([a, b, c]))
			normals.append_array(PackedVector3Array([na, nb, nc]))

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
		tri(a, b, c, n, n, n)
		tri(a, c, d, n, n, n)

	func mesh() -> ArrayMesh:
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = points
		data[Mesh.ARRAY_NORMAL] = normals
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		return out

	# benda putar dari profil (jari-jari, tinggi); sudut tajam tetap tajam
	func lathe(ox: float, oz: float, p: Array) -> void:
		@warning_ignore("integer_division")
		var n := p.size() / 2 - 1
		var edge: Array = []
		for i in n:
			var d := Vector2(p[2 * i + 2] - p[2 * i], p[2 * i + 3] - p[2 * i + 1])
			edge.append(Vector2(0, 1) if d.length() == 0 else Vector2(d.y, -d.x).normalized())
		for i in n:
			var a := _smooth(edge, i, i - 1)
			var b := _smooth(edge, i, i + 1)
			for s in SIDES:
				var t0 := TAU * s / SIDES
				var t1 := TAU * (s + 1) / SIDES
				var v00 := _at(ox, oz, p[2 * i], p[2 * i + 1], t0)
				var v10 := _at(ox, oz, p[2 * i + 2], p[2 * i + 3], t0)
				var v11 := _at(ox, oz, p[2 * i + 2], p[2 * i + 3], t1)
				var v01 := _at(ox, oz, p[2 * i], p[2 * i + 1], t1)
				tri(v00, v10, v11, _around(a, t0), _around(b, t0), _around(b, t1))
				tri(v00, v11, v01, _around(a, t0), _around(b, t1), _around(a, t1))

	static func _smooth(edge: Array, i: int, j: int) -> Vector2:
		var a: Vector2 = edge[i]
		if j < 0 or j >= edge.size() or a.dot(edge[j]) < 0.75:
			return a
		return (a + edge[j]).normalized()

	static func _at(ox: float, oz: float, r: float, y: float, t: float) -> Vector3:
		return Vector3(ox + r * cos(t), y, oz + r * sin(t))

	static func _around(n: Vector2, t: float) -> Vector3:
		return Vector3(n.x * cos(t), n.y, n.x * sin(t))

	func ball(ox: float, y: float, oz: float, r: float) -> void:
		var p: Array = []
		for i in 9:
			var a := -PI / 2 + PI * i / 8
			p.append_array([r * cos(a), y + r * sin(a)])
		lathe(ox, oz, p)

	func add_box(x0: float, y0: float, z0: float, x1: float, y1: float, z1: float) -> void:
		var a := Vector3(x0, y0, z0)
		var b := Vector3(x1, y0, z0)
		var c := Vector3(x1, y0, z1)
		var d := Vector3(x0, y0, z1)
		var e := Vector3(x0, y1, z0)
		var f := Vector3(x1, y1, z0)
		var g := Vector3(x1, y1, z1)
		var h := Vector3(x0, y1, z1)
		quad(e, f, g, h, Vector3.UP)
		quad(a, b, c, d, Vector3.DOWN)
		quad(d, c, g, h, Vector3.BACK)
		quad(a, b, f, e, Vector3.FORWARD)
		quad(b, c, g, f, Vector3.RIGHT)
		quad(a, d, h, e, Vector3.LEFT)

	# siluet samping (maju, tinggi) diberi ketebalan; dipakai untuk kepala kuda. Maju = -z.
	func extrude(half: float, p: Array) -> void:
		var flat := PackedVector2Array()
		for i in range(0, p.size(), 2):
			flat.append(Vector2(p[i], p[i + 1]))
		var n := flat.size()
		var area := 0.0
		for i in n:
			area += flat[i].cross(flat[(i + 1) % n])
		var side := 1.0 if area > 0 else -1.0
		for i in n:
			var u := flat[i]
			var v := flat[(i + 1) % n]
			var d := (v - u).normalized()
			quad(Vector3(-half, u.y, -u.x), Vector3(half, u.y, -u.x), Vector3(half, v.y, -v.x), Vector3(-half, v.y, -v.x),
				Vector3(0, -side * d.x, -side * d.y))
		var idx := Geometry2D.triangulate_polygon(flat)
		for i in range(0, idx.size(), 3):
			for s in [-1.0, 1.0]:
				var normal := Vector3(s, 0, 0)
				var v: Array = []
				for k in 3:
					var q := flat[idx[i + k]]
					v.append(Vector3(s * half, q.y, -q.x))
				tri(v[0], v[1], v[2], normal, normal, normal)


# 1 pion, 2 kuda, 3 gajah, 4 benteng, 5 menteri, 6 raja
static func _piece_mesh(type: int) -> ArrayMesh:
	var m := Builder.new()
	var base := 0.31 if type == Chess.P else 0.38
	m.lathe(0, 0, [0, 0, base, 0, base + .015, .05, base - .01, .09, base - .07, .11, base - .07, .14, base - .1, .17, 0, .17])
	match type:
		Chess.P:
			m.lathe(0, 0, [.21, .16, .15, .27, .1, .44, .09, .5, .18, .52, .18, .56, .08, .59, 0, .59])
			m.ball(0, .69, 0, .14)
		Chess.R:
			m.lathe(0, 0, [.27, .16, .21, .3, .19, .6, .28, .66, .29, .78, .2, .78, .2, .72, 0, .72])
			for i in 4:
				var x: float = [.235, -.235, 0.0, 0.0][i]
				var z: float = [0.0, 0.0, .235, -.235][i]
				var w := .055 if i < 2 else .1
				var d := .1 if i < 2 else .055
				m.add_box(x - w, .77, z - d, x + w, .9, z + d)
		Chess.B:
			m.lathe(0, 0, [.24, .16, .14, .3, .09, .56, .1, .62, .21, .66, .21, .7, .1, .73, .17, .84, .17, .94, .11, 1.05, .03, 1.12, 0, 1.12])
			m.ball(0, 1.16, 0, .055)
		Chess.Q:
			m.lathe(0, 0, [.28, .16, .17, .32, .1, .74, .11, .82, .24, .87, .24, .91, .12, .95, .14, 1.05, .24, 1.22, .19, 1.2, .1, 1.22, 0, 1.28])
			for i in 8:
				m.ball(cos(i * PI / 4) * .22, 1.24, sin(i * PI / 4) * .22, .045)
			m.ball(0, 1.33, 0, .07)
		Chess.K:
			m.lathe(0, 0, [.29, .16, .18, .32, .12, .76, .13, .86, .25, .91, .25, .95, .13, .99, .17, 1.1, .23, 1.24, .21, 1.28, .08, 1.31, 0, 1.31])
			m.add_box(-.045, 1.28, -.045, .045, 1.57, .045)
			m.add_box(-.13, 1.39, -.044, .13, 1.48, .044)
		_: # kuda
			m.lathe(0, 0, [.28, .16, .23, .24, .24, .28, 0, .3])
			m.extrude(.12, [-.21, .27, .2, .27, .19, .42, .08, .6, .1, .66, .27, .6, .36, .66, .35, .76, .17, .91, .1, .96, .08, 1.08, 0, .97, -.13, .93, -.23, .78, -.27, .6, -.25, .42])
			m.extrude(.045, [-.24, .38, -.15, .5, -.15, .9, -.05, 1.0, -.2, .94, -.3, .76, -.32, .55])
			m.ball(.12, .83, -.1, .028)
			m.ball(-.12, .83, -.1, .028)
	return m.mesh()


static func _disc(inner: float, outer: float) -> ArrayMesh:
	var m := Builder.new()
	m.lathe(0, 0, [outer, 0, inner, 0])
	return m.mesh()


# ---------- keadaan ----------

func reset_camera(black_side: bool) -> void:
	yaw = 180.0 if black_side else 0.0
	pitch = 44.0
	zoom = 1.0


func top_view() -> void:
	pitch = 88.0


# Ganti tema dengan papan berputar sekali.
func apply_theme(index: int) -> void:
	theme_index = index
	_spin = 0.0
	celebrate(-1, 40)


func celebrate(square: int, amount: int) -> void:
	var from := Vector3.ZERO if square < 0 else _center(square)
	for i in amount:
		var a := randf() * TAU
		var speed := 0.5 + randf() * (4.0 if square < 0 else 2.0)
		var node := MeshInstance3D.new()
		node.mesh = _cube
		var m := _material(Color(randf() * 0.6 + 0.4, randf() * 0.8 + 0.2, randf()), 0.5, false)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		node.material_override = m
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.position = from + Vector3(0, 0.6, 0)
		node.scale = Vector3.ONE * 0.13
		add_child(node)
		_bits.append({"node": node, "v": Vector3(cos(a) * speed, 2 + randf() * (7.0 if square < 0 else 3.0), sin(a) * speed), "age": 0.0})


# Dipanggil setelah mengubah pieces/targets.
func refresh() -> void:
	for i in 64:
		var p := pieces[i]
		var node: MeshInstance3D = _nodes[i]
		node.visible = p != 0
		if p != 0:
			node.mesh = _meshes[absi(p)]
			node.material_override = _piece_material(p > 0)
	for mark in _marks:
		mark.queue_free()
	_marks.clear()
	for target in targets:
		var mark := MeshInstance3D.new()
		var takes: bool = pieces[target] != 0
		mark.mesh = _ring if takes else _dot
		var m := _material(Color("ff3b30", 0.85) if takes else Color("22e06b", 0.85), 0.5, false)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mark.material_override = m
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.position = _center(target) + Vector3(0, 0.02, 0)
		add_child(mark)
		_marks.append(mark)


func set_scenery(index: int) -> void:
	scenery.build(index)
	_sky.set_shader_parameter("stars", 1.0 if scenery.current == 0 else 0.0)


func _process(delta: float) -> void:
	var seconds := Time.get_ticks_msec() / 1000.0
	table.step(delta)
	var goal: Array = THEMES[theme_index % THEMES.size()]
	for i in goal.size():
		_shown[i] = _shown[i].lerp(Color(goal[i]), minf(1.0, delta * 6))
	var sky: Array = scenery.SKIES[maxi(0, scenery.current)]
	_sky.set_shader_parameter("top", _shown[3] if sky.is_empty() else sky[0])
	_sky.set_shader_parameter("bottom", _shown[4] if sky.is_empty() else sky[1])
	_frame_material.albedo_color = _shown[2]
	for i in 64:
		@warning_ignore("integer_division")
		var color: Color = _shown[(i / 8 + i % 8) % 2]
		if i == last_from or i == last_to:
			color = color.lerp(Color("4f8cff"), 0.45)
		if i == selected:
			color = color.lerp(Color("ffd21f"), 0.75)
		if i == check:
			color = color.lerp(Color("ff2222"), 0.55 + 0.35 * sin(seconds * 9))
		_squares[i].albedo_color = color
	_update_camera(delta, seconds)
	if not table.carrying(): # selagi dipegang, tangan yang menentukan
		anim_time = minf(1.0, anim_time + delta / ANIM)
	var ease_t := anim_time * anim_time * (3 - 2 * anim_time)
	for i in 64:
		if pieces[i] != 0:
			_nodes[i].transform = _piece_transform(i, ease_t, seconds)
	var pulse := 1 + 0.1 * sin(seconds * 6)
	for mark in _marks:
		mark.scale = Vector3(pulse, 1, pulse)
	if not table.carrying():
		ghost_time = minf(1.0, ghost_time + delta / ANIM)
	var flying := anim_taken != 0 and ghost_time < 1
	_ghost.visible = flying
	if flying:
		_ghost.mesh = _meshes[absi(anim_taken)]
		_ghost.material_override = _piece_material(anim_taken > 0)
		_ghost.transform = Transform3D(Basis(), ghost_position())
	_show_graves(flying)
	for i in range(_bits.size() - 1, -1, -1):
		var bit: Dictionary = _bits[i]
		bit.age += delta
		var node: MeshInstance3D = bit.node
		if bit.age > 1.8:
			node.queue_free()
			_bits.remove_at(i)
			continue
		bit.v.y -= 9 * delta
		node.position += bit.v * delta
		node.rotation = Vector3(bit.age * 10 + i, bit.age * 10, 0)
		node.scale = Vector3.ONE * 0.13 * (1 - bit.age / 1.8)


func _update_camera(delta: float, seconds: float) -> void:
	var view := get_viewport().get_visible_rect().size
	var tangent := tan(deg_to_rad(18))
	# jarak disesuaikan agar seluruh papan muat di layar potret
	var distance := maxf(5.1 / (tangent * view.x / view.y), 5.6 / tangent) * (1.5 * menu_zoom if menu else zoom)
	if menu and seconds - _touched > 3.0:
		menu_yaw = fposmod(menu_yaw + delta * 9, 360.0)
	# di menu papan digeser naik menjauhi tombol; saat main turun sedikit supaya lawan di seberang terlihat
	var away := Vector3(sin(deg_to_rad(yaw)), 0, cos(deg_to_rad(yaw))) * -1.6
	var look := Vector3(0, -4.4 * menu_zoom, 0) if menu else away + Vector3(0, 0.6, 0)
	var lift := 0.0 if menu else 1.0
	_spin = minf(1.0, _spin + delta / 0.9)
	var a := deg_to_rad((menu_yaw if menu else yaw) + 360 * _spin * _spin * (3 - 2 * _spin))
	var b := deg_to_rad(menu_pitch if menu else pitch)
	_camera.position = Vector3(cos(b) * sin(a), sin(b), cos(b) * cos(a)) * distance * (1.0 + 0.08 * lift)
	_camera.look_at(look)


# tempat bidak termakan ke-n: hitam di kanan putih, putih di kiri
func grave_position(n: int) -> Vector3:
	var value: int = dead[n]
	var same := 0
	for i in n:
		if signi(dead[i]) == signi(value):
			same += 1
	var side := 1.0 if value < 0 else -1.0
	return Vector3(4.85 * side, -0.6, same * 0.52 - 3.9)


func ghost_position() -> Vector3:
	var from := _center(maxi(0, taken_square))
	var to := grave_position(dead.size() - 1) if not dead.is_empty() else from
	var at := from.lerp(to, ghost_time)
	at.y += sin(PI * ghost_time) * 1.6
	return at


func _show_graves(flying: bool) -> void:
	while _graves.size() < dead.size():
		var node := MeshInstance3D.new()
		node.scale = Vector3.ONE * 0.7
		add_child(node)
		_graves.append(node)
	for i in _graves.size():
		var node: MeshInstance3D = _graves[i]
		node.visible = i < dead.size() and not (flying and i == dead.size() - 1)
		if node.visible:
			node.mesh = _meshes[absi(dead[i])]
			node.material_override = _piece_material(dead[i] > 0)
			node.position = grave_position(i)


# letak bidak di petak itu, termasuk saat sedang dibawa
func piece_position(i: int, ease_t := -1.0) -> Vector3:
	if ease_t < 0:
		ease_t = anim_time * anim_time * (3 - 2 * anim_time)
	var at := _center(i)
	if ease_t < 1 and (i == anim_to or i == rook_to):
		var from := _center(anim_from if i == anim_to else rook_from)
		at = from.lerp(at, ease_t)
		at.y = sin(PI * ease_t) * (1.7 if i == rook_to or absi(pieces[i]) == Chess.N else 1.1)
	return at


func _piece_transform(i: int, ease_t: float, seconds: float) -> Transform3D:
	var at := piece_position(i, ease_t)
	var type := absi(pieces[i])
	if i == selected and not (ease_t < 1 and i == anim_to):
		at.y = 0.28 + 0.07 * sin(seconds * 5)
	var angle := PI if pieces[i] < 0 else 0.0
	if type == Chess.N: # profil selalu menghadap kiri layar, dari sudut kamera mana pun
		angle = atan2(_camera.position.x, _camera.position.z) + PI / 2
	return Transform3D(Basis(Vector3.UP, angle), at)


# ---------- sentuhan ----------

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_fingers[event.index] = event.position
		else:
			_fingers.erase(event.index)
		_span = 0.0
	elif event is InputEventScreenDrag:
		_fingers[event.index] = event.position
		if _fingers.size() == 2:
			var p: Array = _fingers.values()
			var span: float = p[0].distance_to(p[1])
			if _span > 0 and span > 0:
				_zoom_by(_span / span)
			_span = span
			_dragging = true


func _zoom_by(factor: float) -> void:
	if menu:
		menu_zoom = clampf(menu_zoom * factor, 0.6, 1.4)
		_touched = Time.get_ticks_msec() / 1000.0
	else:
		zoom = clampf(zoom * factor, 0.65, 1.6)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(0.95 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.05)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press = event.position
				_last = event.position
				_dragging = false
				_down = true
			elif _down:
				_down = false
				if not _dragging and not menu:
					var hit := pick(event.position)
					if hit >= 0:
						square_tapped.emit(hit)
	elif event is InputEventMouseMotion and _down:
		if event.position.distance_to(_press) > 12:
			_dragging = true
		if _dragging and _fingers.size() < 2:
			if menu:
				menu_yaw -= (event.position.x - _last.x) * 0.35
				menu_pitch = clampf(menu_pitch + (event.position.y - _last.y) * 0.18, 14, 70)
				_touched = Time.get_ticks_msec() / 1000.0
			else:
				yaw -= (event.position.x - _last.x) * 0.25
				pitch = clampf(pitch + (event.position.y - _last.y) * 0.18, 22, 88)
		_last = event.position


# Sinar dari titik sentuh: kena badan bidak lebih dulu, kalau tidak, bidang papan.
func pick(at: Vector2) -> int:
	var origin := _camera.project_ray_origin(at)
	var dir := _camera.project_ray_normal(at)
	var best := -1
	var best_t := INF
	for i in 64:
		if pieces[i] == 0:
			continue
		var c := origin - _center(i)
		var a := dir.x * dir.x + dir.z * dir.z
		var b := 2 * (c.x * dir.x + c.z * dir.z)
		var disc := b * b - 4 * a * (c.x * c.x + c.z * c.z - 0.33 * 0.33)
		if disc < 0 or a == 0:
			continue
		var t := (-b - sqrt(disc)) / (2 * a)
		var h := origin.y + t * dir.y
		if t > 0 and t < best_t and h >= 0 and h <= HEIGHT[absi(pieces[i])]:
			best_t = t
			best = i
	if best >= 0:
		return best
	if dir.y >= 0:
		return -1
	var t := -origin.y / dir.y
	var col := floori(origin.x + t * dir.x + 4)
	var line := floori(origin.z + t * dir.z + 4)
	return line * 8 + col if col >= 0 and col < 8 and line >= 0 and line < 8 else -1
