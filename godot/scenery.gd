extends Node3D
# Latar tempat main: angkasa (kosong), ruang tamu, aula turnamen, atau taman. Semua dari bentuk dasar.
# Dinding dan hiasannya satu muka: dari luar tembus pandang, jadi kamera tidak pernah terhalang.

const Table := preload("res://table.gd")
const NAMES := [["Angkasa", "Space"], ["Ruang tamu", "Living room"], ["Turnamen", "Tournament"], ["Taman", "Garden"]]
const SKIES := [[], [Color("5a3b2e"), Color("1d120e")], [Color("2a1730"), Color("0b0710")], [Color("5aa9e6"), Color("cfeeff")]]
const FLOOR := Table.FLOOR
const WALL := 22.0

var current := -1
var _rng := RandomNumberGenerator.new()


func build(index: int) -> void:
	index = clampi(index, 0, NAMES.size() - 1)
	if index == current:
		return
	current = index
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_rng.seed = 11
	match index:
		1:
			_living_room()
		2:
			_tournament()
		3:
			_garden()
	for node in get_children(): # dinding: digabung per dinding supaya tetap tembus dari luar
		if not node is MeshInstance3D:
			Table.bake(node)
	Table.bake(self)


func _part(mesh: Mesh, color: Color, at: Vector3, turn := Vector3.ZERO, parent: Node3D = self, glow := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var m := Table._material(color, 0.85)
	if glow:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	node.material_override = m
	node.position = at
	node.rotation = turn
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


static func _quad(w: float, h: float) -> QuadMesh:
	var m := QuadMesh.new()
	m.size = Vector2(w, h)
	return m


func _floor(color: Color, size: float) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	_part(plane, color, Vector3(0, FLOOR, 0))


# empat dinding menghadap ke dalam; hiasan ditempel sebagai anak dinding
func _walls(color: Color, trim: Color) -> Array:
	var walls := []
	for i in 4:
		var wall := Node3D.new()
		wall.rotation.y = i * PI / 2
		add_child(wall)
		_part(_quad(WALL * 2, 17), color, Vector3(0, FLOOR + 8.5, -WALL), Vector3.ZERO, wall)
		_part(_quad(WALL * 2, 1.2), trim, Vector3(0, FLOOR + 0.6, -WALL + 0.05), Vector3.ZERO, wall)
		walls.append(wall)
	return walls


func _frame(wall: Node3D, at: Vector3, w: float, h: float, inner: Color, border: Color, glow := false) -> void:
	_part(_quad(w + 0.6, h + 0.6), border, at + Vector3(0, 0, 0.06), Vector3.ZERO, wall)
	_part(_quad(w, h), inner, at + Vector3(0, 0, 0.1), Vector3.ZERO, wall, glow)


func _plant(at: Vector3, scale_to: float) -> void:
	_part(Table._tube(0.9 * scale_to, 0.6 * scale_to, 1.6 * scale_to), Color("a4522d"), at + Vector3(0, 0.8, 0) * scale_to)
	for i in 6:
		var off := Vector3(_rng.randf_range(-0.7, 0.7), _rng.randf_range(2.0, 3.6), _rng.randf_range(-0.7, 0.7))
		_part(Table._ball(_rng.randf_range(0.7, 1.1) * scale_to), Color("2f7d3b").lightened(_rng.randf() * 0.2), at + off * scale_to)


func _living_room() -> void:
	var floor_node := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(WALL * 2, WALL * 2)
	floor_node.mesh = plane
	floor_node.material_override = Table._material(Color("3f4a5a"), 0.9)
	floor_node.position.y = FLOOR
	add_child(floor_node)
	_part(Table._tube(12.0, 12.0, 0.06), Color("1b2745"), Vector3(0, FLOOR + 0.04, 0))
	_part(Table._tube(9.5, 9.5, 0.06), Color("2c3b63"), Vector3(0, FLOOR + 0.08, 0))
	for i in range(-5, 6): # garis ubin
		_part(Table._box(Vector3(WALL * 2, 0.02, 0.08)), Color("2c3442"), Vector3(0, FLOOR + 0.01, i * 4.0))
		_part(Table._box(Vector3(0.08, 0.02, WALL * 2)), Color("2c3442"), Vector3(i * 4.0, FLOOR + 0.01, 0))
	var walls := _walls(Color("b98d6a"), Color("5a3820"))
	for i in [0, 2]: # jendela malam
		for x in [-9.0, 9.0]:
			_frame(walls[i], Vector3(x, -0.5, -WALL), 7.0, 6.0, Color("24427a"), Color("f2e6d0"), true)
			_part(_quad(0.3, 6.0), Color("f2e6d0"), Vector3(x, -0.5, -WALL + 0.15), Vector3.ZERO, walls[i])
			_part(Table._ball(0.7), Color("fff3b0"), Vector3(x + 1.8, 1.2, -WALL + 0.2), Vector3.ZERO, walls[i], true).scale.z = 0.05
	for i in [1, 3]: # lukisan
		for k in 3:
			_frame(walls[i], Vector3((k - 1) * 9.0, -0.3 + (k % 2) * 0.8, -WALL), 5.0, 3.8,
				[Color("3d7a6a"), Color("c46a3c"), Color("5b4b8a")][k], Color("d9a84a"))
	for x in [-18.0, 18.0]:
		_plant(Vector3(x, FLOOR, -18.0), 1.3)
		_part(Table._tube(0.15, 0.15, 8.0), Color("3a2a1c"), Vector3(x, FLOOR + 4.0, 18.0))
		_part(Table._tube(1.0, 2.0, 1.8), Color("ffd98a"), Vector3(x, FLOOR + 8.4, 18.0), Vector3.ZERO, self, true)


func _person(at: Vector3, color: Color) -> void:
	var body := CapsuleMesh.new()
	body.radius = 1.0
	body.height = 3.6
	_part(body, color, at + Vector3(0, 1.8, 0))
	_part(Table._ball(0.8), Color("c8956c").darkened(_rng.randf() * 0.3), at + Vector3(0, 4.3, 0))


func _tournament() -> void:
	_floor(Color("4a1522"), WALL * 2)
	_part(Table._tube(13.0, 13.0, 0.06), Color("701f33"), Vector3(0, FLOOR + 0.04, 0))
	var walls := _walls(Color("241a3a"), Color("c99a3f"))
	for wall: Node3D in walls:
		_part(_quad(22, 3.4), Color("7c1d3a"), Vector3(0, 2.2, -WALL + 0.08), Vector3.ZERO, wall)
		var text := Label3D.new()
		text.text = "TURNAMEN CATUR MASTER"
		text.font_size = 96
		text.pixel_size = 0.016
		text.outline_size = 24
		text.modulate = Color("ffd67a")
		text.double_sided = false
		text.position = Vector3(0, 2.2, -WALL + 0.2)
		wall.add_child(text)
		for x in [-16.0, 16.0]:
			_part(_quad(3.0, 9.0), Color("123a6b"), Vector3(x, -0.5, -WALL + 0.08), Vector3.ZERO, wall)
	# penonton di balik tali pembatas
	var shirts := [Color("3b5bdb"), Color("c2255c"), Color("2b8a3e"), Color("e67700"), Color("5f3dc4"), Color("495057")]
	for i in 28:
		var a := TAU * i / 28.0 + 0.08
		_person(Vector3(cos(a), 0, sin(a)) * (17.5 + _rng.randf() * 1.5) + Vector3(0, FLOOR, 0), shirts[i % shirts.size()])
	for i in 16:
		var a := TAU * i / 16.0
		var at := Vector3(cos(a), 0, sin(a)) * 14.5
		_part(Table._tube(0.12, 0.3, 3.0), Color("d9a84a"), at + Vector3(0, FLOOR + 1.5, 0))
		var b := TAU * (i + 1) / 16.0
		var next := Vector3(cos(b), 0, sin(b)) * 14.5
		_part(Table._box(Vector3(at.distance_to(next), 0.22, 0.22)), Color("a61e2d"), (at + next) / 2 + Vector3(0, FLOOR + 2.7, 0), Vector3(0, -atan2(next.z - at.z, next.x - at.x), 0))


func _tree(at: Vector3, size: float) -> void:
	_part(Table._tube(0.45 * size, 0.7 * size, 4.0 * size), Color("6b4423"), at + Vector3(0, 2.0 * size, 0))
	for i in 5:
		var off := Vector3(_rng.randf_range(-1.6, 1.6), _rng.randf_range(4.2, 6.6), _rng.randf_range(-1.6, 1.6))
		_part(Table._ball(_rng.randf_range(1.5, 2.3) * size), Color("37923c").lightened(_rng.randf() * 0.18), at + off * size)


func _garden() -> void:
	_floor(Color("3f7a30"), 90.0)
	_part(Table._tube(11.0, 11.0, 0.06), Color("7d6c4e"), Vector3(0, FLOOR + 0.04, 0))
	for i in 11:
		var a := TAU * i / 11.0 + 0.2
		_tree(Vector3(cos(a), 0, sin(a)) * _rng.randf_range(19.0, 24.0) + Vector3(0, FLOOR, 0), _rng.randf_range(0.8, 1.15))
	for i in 46:
		var a := _rng.randf() * TAU
		var at := Vector3(cos(a), 0, sin(a)) * _rng.randf_range(12.5, 17.0) + Vector3(0, FLOOR, 0)
		if i < 12:
			_part(Table._ball(_rng.randf_range(0.6, 1.1)), Color("2f7d3b"), at + Vector3(0, 0.4, 0))
		else:
			_part(Table._tube(0.05, 0.05, 0.9), Color("3d7a2e"), at + Vector3(0, 0.45, 0))
			_part(Table._ball(0.28), [Color("ff6b6b"), Color("ffd43b"), Color("f783ac"), Color.WHITE][i % 4], at + Vector3(0, 1.0, 0))
	for i in 40:
		var a := TAU * i / 40.0
		var at := Vector3(cos(a), 0, sin(a)) * 27.0
		_part(Table._box(Vector3(0.5, 2.6, 0.25)), Color("f1e3c6"), at + Vector3(0, FLOOR + 1.3, 0), Vector3(0, -a + PI / 2, 0))
	for i in 7: # awan jauh di bawah garis pandang atas
		var a := TAU * i / 7.0
		var at := Vector3(cos(a) * 38.0, 9.0 + _rng.randf() * 4.0, sin(a) * 38.0)
		for k in 3:
			_part(Table._ball(1.8 - k * 0.3), Color.WHITE, at + Vector3(k * 2.0 - 2.0, k % 2, 0), Vector3.ZERO, self, true)
