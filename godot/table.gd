extends Node3D
# Suasana meja: meja kayu dan dua pemain yang duduk berhadapan, dibentuk dari bentuk dasar.
# Tangan pemain bergerak saat bidaknya jalan, kepalanya melirik petak terakhir.
# Pemain di sisi kamera hanya tampak lengannya supaya papan tidak tertutup.

const REACH := 1.1 # lama satu gerakan tangan, detik
const SEAT := 7.0

var board # board.gd
var _players: Array = [] # [putih, hitam]
var _move := [-1, -1]
var _reach := REACH


class Player:
	var sign := 1.0 # +1 duduk di sisi +z (putih)
	var body := Node3D.new() # disembunyikan bila membelakangi kamera
	var head := Node3D.new()
	var arms: Array = [] # [bahu, lengan atas, lengan bawah, telapak, posisi diam]
	var tag := Label3D.new()


func _ready() -> void:
	var wood := _material(Color("6b3f22"), 0.6)
	_mesh(self, _box(Vector3(14.5, 0.35, 12.4)), wood, Vector3(0, -0.8, 0))
	_mesh(self, _box(Vector3(15.0, 0.18, 12.9)), _material(Color("4a2a17"), 0.5), Vector3(0, -1.03, 0))
	for x in [-6.6, 6.6]:
		for z in [-5.6, 5.6]:
			_mesh(self, _box(Vector3(.6, 6, .6)), wood, Vector3(x, -4, z))
	_players = [_player(1.0, Color("f0e2c0"), Color("c8874f"), Color("3a2314"), false),
		_player(-1.0, Color("5b3fb0"), Color("e3ac7c"), Color("17121f"), true)]


static func _material(color: Color, roughness := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m


static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func _ball(radius: float, height := 2.0) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * height
	m.radial_segments = 20
	m.rings = 10
	return m


static func _tube(radius: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = 1
	m.radial_segments = 10
	return m


func _mesh(parent: Node, mesh: Mesh, material: Material, at := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node


func _player(side: float, shirt: Color, skin: Color, hair: Color, long_hair: bool) -> Player:
	var p := Player.new()
	p.sign = side
	add_child(p.body)
	var cloth := _material(shirt)
	var flesh := _material(skin)
	var back := SEAT * side
	_mesh(p.body, _box(Vector3(3.8, 5.4, .45)), _material(Color("3b2113")), Vector3(0, -0.9, back + 1.1 * side)) # sandaran kursi
	var torso := CapsuleMesh.new()
	torso.radius = 1.35
	torso.height = 4.2
	_mesh(p.body, torso, cloth, Vector3(0, -0.25, back)).scale.z = 0.7
	_mesh(p.body, _tube(.42), flesh, Vector3(0, 1.85, back)).scale.y = 0.7
	p.head.position = Vector3(0, 2.85, back)
	p.head.rotation.y = 0.0 if side < 0 else PI # wajah menghadap meja (+z lokal = depan)
	p.body.add_child(p.head)
	_mesh(p.head, _ball(1.0, 2.15), flesh)
	_mesh(p.head, _ball(1.08, 1.5), _material(hair, 0.9), Vector3(0, .38, -.14))
	if long_hair:
		_mesh(p.head, _ball(.55, 2.6), _material(hair, 0.9), Vector3(0, -.25, -.85))
	for x in [-0.34, 0.34]:
		_mesh(p.head, _ball(.17), _material(Color.WHITE, 0.3), Vector3(x, .02, .9))
		_mesh(p.head, _ball(.09), _material(Color("1a1208"), 0.2), Vector3(x, .02, 1.05))
		_mesh(p.head, _box(Vector3(.34, .07, .08)), _material(hair), Vector3(x, .28, .95))
	_mesh(p.head, _ball(.13), flesh, Vector3(0, -.17, 1.0))
	_mesh(p.head, _box(Vector3(.42, .09, .08)), _material(Color("8d3b33")), Vector3(0, -.45, .9))
	for x in [-1.0, 1.0]:
		var shoulder := Vector3(x * 1.45, 1.0, back - 0.2 * side)
		var rest := Vector3(x * (2.3 if absf(x) > 0 else 0.0), -0.38, (SEAT - 1.55) * side)
		var upper := _mesh(self, _tube(.34), cloth)
		var fore := _mesh(self, _tube(.26), flesh)
		var hand := _mesh(self, _ball(.36, 1.4), flesh)
		p.arms.append([shoulder, upper, fore, hand, rest])
	p.tag.position = Vector3(0, -0.55, (SEAT - 0.9) * side)
	p.tag.rotation.x = -PI / 2
	p.tag.rotation.y = 0.0 if side > 0 else PI
	p.tag.font_size = 72
	p.tag.pixel_size = 0.008
	p.tag.outline_size = 20
	p.tag.modulate = Color("ffd67a")
	add_child(p.tag)
	return p


# nama di meja, depan masing-masing pemain
func set_names(white: String, black: String) -> void:
	_players[0].tag.text = white
	_players[1].tag.text = black


# tinggi kepala pemain (untuk balon pesan)
func head_point(white: bool) -> Vector3:
	return Vector3(0, 4.2, SEAT * (1 if white else -1))


static func _stretch(node: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	node.transform = Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())) * Basis.from_scale(Vector3(1, d.length(), 1)), (a + b) / 2)


func _process(delta: float) -> void:
	var seconds := Time.get_ticks_msec() / 1000.0
	var now := [board.last_from, board.last_to]
	if now != _move:
		_move = now
		_reach = 0.0 if board.anim_time < 1 else REACH # hanya untuk langkah yang dianimasikan
	_reach = minf(REACH, _reach + delta)
	var mover: int = -1
	var focus := Vector3.ZERO
	if now[1] >= 0 and board.pieces[now[1]] != 0:
		mover = 0 if board.pieces[now[1]] > 0 else 1
		focus = board._center(now[1])
	if board.selected >= 0:
		focus = board._center(board.selected)
	var camera := get_viewport().get_camera_3d()
	for i in 2:
		var p: Player = _players[i]
		var near := camera != null and camera.global_position.z * p.sign > absf(camera.global_position.x) * 0.6 and camera.global_position.z * p.sign > 4
		p.body.visible = not near
		# nama: di meja untuk pemain dekat, melayang di atas kepala untuk yang di seberang
		p.tag.position = Vector3(0, -0.55, (SEAT - 0.9) * p.sign) if near else Vector3(0, 4.6, SEAT * p.sign)
		p.tag.billboard = BaseMaterial3D.BILLBOARD_DISABLED if near else BaseMaterial3D.BILLBOARD_ENABLED
		var breath := sin(seconds * 1.7 + i * 2.1) * 0.05
		p.body.position.y = breath
		# melirik petak terakhir
		var look := atan2(focus.x, SEAT) * -p.sign * 0.8
		var base := 0.0 if p.sign < 0 else PI
		p.head.rotation.y = lerp_angle(p.head.rotation.y, base - look, minf(1.0, delta * 4))
		p.head.rotation.x = 0.22 + sin(seconds * 0.6 + i) * 0.04
		for k in 2:
			var arm: Array = p.arms[k]
			var rest: Vector3 = arm[4]
			var hand := rest + Vector3(0, sin(seconds * 2.0 + k * 1.3 + i) * 0.03, 0)
			# tangan yang lebih dekat ke petak tujuan yang bergerak
			if i == mover and _reach < REACH and now[0] >= 0 and k == (1 if board._center(now[0]).x >= 0 else 0):
				var from: Vector3 = board._center(now[0]) + Vector3(0, 1.3, 0)
				var to: Vector3 = board._center(now[1]) + Vector3(0, 1.3, 0)
				var t := _reach / REACH
				if t < 0.25:
					hand = rest.lerp(from, smoothstep(0.0, 0.25, t))
				elif t < 0.55:
					hand = from.lerp(to, smoothstep(0.25, 0.55, t)) + Vector3(0, sin(PI * (t - 0.25) / 0.3) * 0.9, 0)
				else:
					hand = to.lerp(rest, smoothstep(0.55, 1.0, t))
			var shoulder: Vector3 = arm[0] + Vector3(0, breath, 0)
			var elbow := shoulder.lerp(hand, 0.5) + Vector3((-1.0 if k == 0 else 1.0) * 0.9, -0.35 + hand.y * 0.3, 0.2 * p.sign)
			_stretch(arm[1], shoulder, elbow)
			_stretch(arm[2], elbow, hand)
			arm[3].position = hand
