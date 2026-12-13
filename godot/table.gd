extends Node3D
# Suasana meja: meja, kursi, dan dua pemain yang duduk berhadapan (model di models/, lihat LISENSI.txt).
# Bidak yang baru jalan ikut tangan: diraih, diangkat, diletakkan. Lengan tidak pernah memanjang.
# Pemain di sisi kamera hanya ditampilkan lengannya supaya papan tidak tertutup.

const CHARS := ["pria", "wanita", "petani", "petualang", "wanita2"]
const CHAR_NAMES := [["Eksekutif", "Executive"], ["Santai", "Casual"], ["Petani", "Farmer"], ["Petualang", "Adventurer"], ["Anggun", "Elegant"]]
const MOVE_TIME := 1.3 # satu langkah tangan: meraih, membawa, kembali
const GRAB := 0.34 # bagian waktu saat bidak mulai terangkat
const DROP := 0.68 # bidak diletakkan
const SEAT := 7.2
const SIZE := 8.2
const HIP := -2.2 # tinggi pinggang saat duduk
const HIP_REST := 0.92 # tinggi pinggang model asli (titik asalnya di kaki)
const FLOOR := -6.6
const ARM_BONES := ["UpperArm", "LowerArm", "Wrist", "Index", "Middle", "Ring", "Pinky", "Thumb"]
const FINGER_CURL := {"Index": 1.0, "Middle": 0.85, "Ring": 0.6, "Pinky": 0.5, "Thumb": 0.5}

var board # board.gd
var _players: Array = [null, null] # [putih, hitam]
var _tags: Array = []
var _backs: Array = [] # sandaran kursi, disembunyikan bila membelakangi kamera
var _move := [-1, -1]
var _carrier := -1 # pemain yang sedang membawa bidak


class Player:
	var sign := 1.0 # +1 duduk di sisi +z (putih)
	var type := 0
	var model: Node3D
	var bones: Skeleton3D
	var arms: Array = [] # [kiri, kanan], tiap lengan kamus indeks tulang
	var parts: Array = [] # [MeshInstance3D, mesh utuh, mesh lengan saja]
	var grip := [0.12, 0.12]
	var t := MOVE_TIME # waktu gerakan tangan
	var from := -1
	var to := -1
	var height := 1.0
	var miss := 0.0 # jarak titik jepit ke bidak saat dipegang (untuk tes)


func _ready() -> void:
	_furniture()
	for i in 2:
		var tag := Label3D.new()
		tag.font_size = 72
		tag.pixel_size = 0.008
		tag.outline_size = 20
		tag.modulate = Color("ffd67a")
		add_child(tag)
		_tags.append(tag)
	set_players(0, 1)


# karakter tiap kursi; model hanya dimuat ulang bila berubah
func set_players(white: int, black: int) -> void:
	for i in 2:
		var type := clampi(white if i == 0 else black, 0, CHARS.size() - 1)
		if _players[i] != null:
			if _players[i].type == type:
				continue
			_players[i].model.queue_free()
		_players[i] = _player(1.0 if i == 0 else -1.0, type)


func players() -> Array:
	return _players


# nama di meja, depan masing-masing pemain
func set_names(white: String, black: String) -> void:
	_tags[0].text = white
	_tags[1].text = black


# tinggi kepala pemain (untuk balon pesan)
func head_point(white: bool) -> Vector3:
	return Vector3(0, 5.0, SEAT * (1 if white else -1))


# ---------- perabot ----------

static func _material(color: Color, roughness := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metal
	return m


# serat kayu dari derau yang diregangkan
static func wood(color: Color, roughness := 0.45) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.03
	var ramp := Gradient.new()
	ramp.set_color(0, color.darkened(0.3))
	ramp.set_color(1, color.lightened(0.14))
	var texture := NoiseTexture2D.new()
	texture.noise = noise
	texture.color_ramp = ramp
	texture.seamless = true
	var m := _material(Color.WHITE, roughness)
	m.albedo_texture = texture
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.55, 0.55, 0.045)
	return m


func _add(mesh: Mesh, material: Material, at: Vector3, turn := Vector3.ZERO, parent: Node3D = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.rotation = turn
	parent.add_child(node)
	return node


static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func _tube(top: float, bottom: float, height: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = 16
	return m


static func _ball(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2
	m.radial_segments = 16
	m.rings = 8
	return m


func _furniture() -> void:
	var dark := wood(Color("4e2a14"), 0.35)
	var warm := wood(Color("7a4a22"), 0.4)
	var gold := _material(Color("d9a84a"), 0.3, 0.85)
	var felt := _material(Color("14573f"), 0.95)
	# daun meja bersudut bulat: dua balok bersilang dan empat silinder di sudut
	for layer in [[-0.8, 0.34, 14.6, 12.6, warm], [-1.04, 0.16, 14.2, 12.2, dark]]:
		var y: float = layer[0]
		var thick: float = layer[1]
		var w: float = layer[2]
		var d: float = layer[3]
		_add(_box(Vector3(w - 1.6, thick, d)), layer[4], Vector3(0, y, 0))
		_add(_box(Vector3(w, thick, d - 1.6)), layer[4], Vector3(0, y, 0))
		for x in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				_add(_tube(0.8, 0.8, thick), layer[4], Vector3(x * (w / 2 - 0.8), y, z * (d / 2 - 0.8)))
	_add(_box(Vector3(11.0, 0.03, 10.6)), felt, Vector3(0, -0.622, 0))
	for x in [-5.58, 5.58]:
		_add(_box(Vector3(0.14, 0.06, 10.9)), gold, Vector3(x, -0.61, 0))
	for z in [-5.38, 5.38]:
		_add(_box(Vector3(11.3, 0.06, 0.14)), gold, Vector3(0, -0.61, z))
	for x in [-6.3, 6.3]: # rangka bawah
		_add(_box(Vector3(0.3, 0.8, 9.6)), dark, Vector3(x, -1.5, 0))
	for z in [-5.3, 5.3]:
		_add(_box(Vector3(12.2, 0.8, 0.3)), dark, Vector3(0, -1.5, z))
	var leg := -1.12 - FLOOR # kaki meja tirus
	for x in [-6.4, 6.4]:
		for z in [-5.4, 5.4]:
			_add(_tube(0.48, 0.24, leg), dark, Vector3(x, FLOOR + leg / 2, z))
			_add(_ball(0.55), gold, Vector3(x, -1.7, z))
			_add(_tube(0.3, 0.36, 0.3), gold, Vector3(x, FLOOR + 0.15, z))
	for side in [1.0, -1.0]:
		_chair(side, dark, gold)


func _chair(side: float, frame: Material, gold: Material) -> void:
	var cushion := _material(Color("9b1c31"), 0.85)
	var seat := HIP - 0.75
	var back := (SEAT + 1.55) * side
	_add(_box(Vector3(4.4, 0.35, 3.2)), frame, Vector3(0, seat - 0.3, (SEAT + 0.2) * side))
	_add(_box(Vector3(3.9, 0.45, 2.7)), cushion, Vector3(0, seat, (SEAT + 0.2) * side))
	var front_leg := seat - 0.4 - FLOOR
	var rest := Node3D.new()
	add_child(rest)
	_backs.append(rest)
	for x in [-1.9, 1.9]:
		_add(_tube(0.24, 0.15, front_leg), frame, Vector3(x, FLOOR + front_leg / 2, (SEAT - 1.1) * side))
		var low := seat - FLOOR # kaki belakang sampai dudukan
		_add(_tube(0.22, 0.18, low), frame, Vector3(x, FLOOR + low / 2, back))
		_add(_tube(0.22, 0.22, 3.0 - seat), frame, Vector3(x, (3.0 + seat) / 2, back), Vector3.ZERO, rest)
		_add(_ball(0.34), gold, Vector3(x, 3.2, back), Vector3.ZERO, rest)
	_add(_tube(0.28, 0.28, 3.8), frame, Vector3(0, 2.6, back), Vector3(0, 0, PI / 2), rest)
	_add(_tube(0.16, 0.16, 3.8), frame, Vector3(0, -1.6, back), Vector3(0, 0, PI / 2), rest)
	for x in [-1.0, 0.0, 1.0]:
		_add(_box(Vector3(0.5, 4.1, 0.18)), frame, Vector3(x, 0.5, back), Vector3.ZERO, rest)
	_add(_tube(0.5, 0.5, 0.22), gold, Vector3(0, 0.5, back - 0.12 * side), Vector3(PI / 2, 0, 0), rest)


# ---------- pemain ----------

func _player(side: float, type: int) -> Player:
	var p := Player.new()
	p.sign = side
	p.type = type
	p.model = (load("res://models/%s.glb" % CHARS[type]) as PackedScene).instantiate()
	p.model.scale = Vector3.ONE * SIZE
	p.model.rotation.y = PI if side > 0 else 0.0 # depan model = +z
	p.model.position = Vector3(0, HIP - HIP_REST * SIZE, SEAT * side)
	add_child(p.model)
	p.bones = p.model.find_children("*", "Skeleton3D", true, false)[0]
	for node: MeshInstance3D in p.model.find_children("*", "MeshInstance3D", true, false):
		if node.skin:
			node.custom_aabb = AABB(Vector3(-50, -50, -50), Vector3(100, 100, 100)) # pose jauh tidak membuatnya hilang
			p.parts.append([node, node.mesh, _arms_only(node, p.bones)])
	for letter in ["L", "R"]:
		p.arms.append(_arm_info(p.bones, letter))
	return p


# salinan mesh berisi segitiga lengan dan tangan saja
static func _arms_only(node: MeshInstance3D, bones: Skeleton3D) -> ArrayMesh:
	var arm := {}
	for i in node.skin.get_bind_count():
		var bone := String(node.skin.get_bind_name(i))
		if bone == "":
			bone = bones.get_bone_name(node.skin.get_bind_bone(i))
		arm[i] = ARM_BONES.any(func(prefix): return bone.begins_with(prefix))
	var out := ArrayMesh.new()
	var source: ArrayMesh = node.mesh
	for s in source.get_surface_count():
		var data := source.surface_get_arrays(s)
		var ids: PackedInt32Array = data[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
		var count: int = data[Mesh.ARRAY_VERTEX].size()
		var per := ids.size() / maxi(1, count)
		var keep := PackedByteArray()
		for v in count:
			var share := 0.0
			for k in per:
				if arm.get(ids[v * per + k], false):
					share += weights[v * per + k]
			keep.append(1 if share > 0.5 else 0)
		var index: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var left := PackedInt32Array()
		for t in range(0, index.size(), 3):
			if keep[index[t]] and keep[index[t + 1]] and keep[index[t + 2]]:
				left.append_array(index.slice(t, t + 3))
		if left.is_empty():
			continue
		data[Mesh.ARRAY_INDEX] = left
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], {}, source.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		var skin: BaseMaterial3D = source.surface_get_material(s).duplicate()
		skin.cull_mode = BaseMaterial3D.CULL_DISABLED # ujung potongan di bahu tidak tampak bolong
		out.surface_set_material(out.get_surface_count() - 1, skin)
	return out


static func _arm_info(bones: Skeleton3D, letter: String) -> Dictionary:
	var at := func(bone: String) -> int: return bones.find_bone(bone + "." + letter)
	var rest := func(bone: String) -> Vector3: return bones.get_bone_global_rest(at.call(bone)).origin
	var forward: Vector3 = (rest.call("Middle2") - rest.call("Wrist")).normalized() # pangkal semua jari satu titik
	var across: Vector3 = (rest.call("Index2") - rest.call("Pinky2")).normalized()
	var palm := forward.cross(across).normalized()
	if palm.dot(rest.call("Thumb2") - rest.call("Wrist")) < 0:
		palm = -palm
	var fingers := []
	for finger: String in FINGER_CURL:
		for i in range(1, 4):
			var bone: int = at.call(finger + str(i))
			if bone < 0:
				continue
			var axis := bones.get_bone_global_rest(bone).basis.orthonormalized().inverse() * forward.cross(palm).normalized()
			fingers.append([bone, axis.normalized(), bones.get_bone_rest(bone).basis.get_rotation_quaternion(), FINGER_CURL[finger]])
	return {"upper": at.call("UpperArm"), "lower": at.call("LowerArm"), "wrist": at.call("Wrist"), "middle": at.call("Middle2"),
		"index": at.call("Index2"), "pinky": at.call("Pinky2"), "fingers": fingers,
		"tips": [at.call("Index3"), at.call("Thumb3")],
		"a": rest.call("UpperArm").distance_to(rest.call("LowerArm")), "b": rest.call("LowerArm").distance_to(rest.call("Wrist")),
		"hand": rest.call("Wrist").distance_to(rest.call("Middle2")) * 1.7}


# ---------- pose ----------

# putar tulang (rotasi global di ruang kerangka)
static func _set_global(bones: Skeleton3D, bone: int, basis: Basis) -> void:
	var parent := bones.get_bone_parent(bone)
	var above := Basis() if parent < 0 else bones.get_bone_global_pose(parent).basis.orthonormalized()
	bones.set_bone_pose_rotation(bone, (above.inverse() * basis.orthonormalized()).get_rotation_quaternion())


static func _turn(bones: Skeleton3D, bone: int, world_axis: Vector3, angle: float) -> void:
	var axis := (bones.global_basis.orthonormalized().inverse() * world_axis).normalized()
	_set_global(bones, bone, Basis(axis, angle) * bones.get_bone_global_pose(bone).basis.orthonormalized())


# arahkan tulang sehingga sendi anaknya menuju titik tertentu
static func _aim(bones: Skeleton3D, bone: int, child: int, target: Vector3) -> void:
	var from := bones.get_bone_global_pose(bone)
	var now := (bones.get_bone_global_pose(child).origin - from.origin).normalized()
	var want := (target - from.origin).normalized()
	_set_global(bones, bone, Basis(Quaternion(now, want)) * from.basis.orthonormalized())


# IK dua tulang: pergelangan ke titik tujuan (ruang dunia), siku menekuk ke arah "pole"
static func _solve(bones: Skeleton3D, arm: Dictionary, target: Vector3, pole: Vector3) -> void:
	var into := bones.global_transform.affine_inverse()
	var shoulder: Vector3 = bones.get_bone_global_pose(arm.upper).origin
	var to: Vector3 = into * target - shoulder
	var a: float = arm.a
	var b: float = arm.b
	var d := clampf(to.length(), absf(a - b) * 1.02, (a + b) * 0.995)
	var dir := to.normalized()
	var side := (into.basis * pole).slide(dir).normalized()
	var bend := acos(clampf((a * a + d * d - b * b) / (2 * a * d), -1, 1))
	_aim(bones, arm.upper, arm.lower, shoulder + (dir * cos(bend) + side * sin(bend)) * a)
	_aim(bones, arm.lower, arm.wrist, shoulder + dir * d)


# telapak menghadap meja, jari ke arah "forward", ibu jari ke dalam
static func _orient_hand(bones: Skeleton3D, arm: Dictionary, forward: Vector3, inward: Vector3) -> void:
	var into := bones.global_basis.orthonormalized().inverse()
	var wrist := bones.get_bone_global_pose(arm.wrist)
	var f := (bones.get_bone_global_pose(arm.middle).origin - wrist.origin).normalized()
	var s := (bones.get_bone_global_pose(arm.index).origin - bones.get_bone_global_pose(arm.pinky).origin).slide(f).normalized()
	var f2 := (into * forward).normalized()
	var s2 := (into * inward).slide(f2).normalized()
	_set_global(bones, arm.wrist, Basis(f2, s2, f2.cross(s2)) * Basis(f, s, f.cross(s)).inverse() * wrist.basis.orthonormalized())


static func _curl(bones: Skeleton3D, arm: Dictionary, amount: float) -> void:
	for finger in arm.fingers:
		bones.set_bone_pose_rotation(finger[0], finger[2] * Quaternion(finger[1], amount * finger[3]))


# duduk: paha ke depan, betis turun, telapak kaki di lantai
func _sit(p: Player, front: Vector3) -> void:
	var bones := p.bones
	var into := bones.global_transform.affine_inverse()
	var root := bones.find_bone("Root")
	for letter in ["L", "R"]:
		var upper := bones.find_bone("UpperLeg." + letter)
		var lower := bones.find_bone("LowerLeg." + letter)
		var foot := bones.find_bone("Foot." + letter)
		var hip: Vector3 = bones.global_transform * bones.get_bone_global_pose(upper).origin
		var spread: float = signf((hip - p.model.position).dot(front.cross(Vector3.UP))) * 0.35
		var thigh := (front + front.cross(Vector3.UP) * spread * 0.4 - Vector3.UP * 0.06).normalized()
		_aim(bones, upper, lower, into * (hip + thigh * 6.0))
		var rest := bones.get_bone_global_rest(lower)
		var shin := bones.get_bone_global_rest(foot).origin - rest.origin
		var length := shin.length() * bones.global_basis.get_scale().x
		var knee: Vector3 = bones.global_transform * bones.get_bone_global_pose(lower).origin
		var down := (Vector3.DOWN + front * 0.12).normalized()
		var basis := bones.get_bone_global_pose(lower).basis.orthonormalized()
		var now := (basis * (rest.basis.orthonormalized().inverse() * shin)).normalized()
		_set_global(bones, lower, Basis(Quaternion(now, (into.basis * down).normalized())) * basis)
		bones.set_bone_pose_position(foot, bones.get_bone_global_pose(root).affine_inverse() * (into * (knee + down * length)))


func carrying() -> bool:
	return _carrier >= 0


# dipanggil papan tiap bingkai: mulai gerakan baru dan jalankan bidak seirama tangan
func step(delta: float) -> void:
	var now := [board.last_from, board.last_to]
	if now != _move:
		_move = now
		_carrier = -1
		if board.anim_time < 1 and now[1] >= 0 and board.pieces[now[1]] != 0:
			_carrier = 0 if board.pieces[now[1]] > 0 else 1
			var mover: Player = _players[_carrier]
			mover.t = 0.0
			mover.from = now[0]
			mover.to = now[1]
			mover.height = board.HEIGHT[absi(board.pieces[now[1]])]
	for p: Player in _players:
		p.t = minf(MOVE_TIME, p.t + delta)
	if _carrier >= 0:
		var f: float = _players[_carrier].t / MOVE_TIME
		board.anim_time = smoothstep(GRAB, DROP, f)
		if f >= DROP:
			_carrier = -1


func _process(delta: float) -> void:
	var seconds := Time.get_ticks_msec() / 1000.0
	var focus := Vector3.ZERO
	if board.last_to >= 0:
		focus = board.piece_position(board.last_to)
	if board.selected >= 0:
		focus = board._center(board.selected)
	var camera := get_viewport().get_camera_3d()
	for i in 2:
		_pose(_players[i], i, delta, seconds, focus, camera)


func _pose(p: Player, i: int, delta: float, seconds: float, focus: Vector3, camera: Camera3D) -> void:
	var near: bool = not board.menu and camera != null and camera.global_position.z * p.sign > absf(camera.global_position.x) * 0.6 and camera.global_position.z * p.sign > 4
	_backs[i].visible = not near
	for part in p.parts:
		part[0].mesh = part[2] if near else part[1]
		part[0].visible = part[0].mesh.get_surface_count() > 0
	# nama: di meja untuk pemain dekat, melayang di atas kepala untuk yang di seberang
	var tag: Label3D = _tags[i]
	tag.position = Vector3(0, -0.5, (SEAT - 1.4) * p.sign) if near else Vector3(0, 5.3, SEAT * p.sign)
	tag.rotation = Vector3(-PI / 2, 0.0 if p.sign > 0 else PI, 0)
	tag.billboard = BaseMaterial3D.BILLBOARD_DISABLED if near else BaseMaterial3D.BILLBOARD_ENABLED

	var front := Vector3(0, 0, -p.sign)
	var right := front.cross(Vector3.UP) # kanan pemain
	var bones := p.bones
	bones.reset_bone_poses()
	var base := Vector3(0, HIP - HIP_REST * SIZE + sin(seconds * 1.7 + i * 2.1) * 0.03, SEAT * p.sign)
	p.model.position = base
	_sit(p, front)

	# garis waktu gerakan: s = 0 di posisi diam, 1 di bidak
	var f := p.t / MOVE_TIME
	var s := smoothstep(0.0, GRAB, f) * (1.0 - smoothstep(DROP, 1.0, f))
	var reaching := -1
	var tip := Vector3.ZERO # titik yang dijepit jari
	if f < 1.0 and p.from >= 0:
		reaching = 1 if board._center(p.from).dot(right) >= 0 else 0
		var held: Vector3 = board._center(p.from)
		if f >= DROP:
			held = board._center(p.to)
		elif f > GRAB:
			held = board.piece_position(p.to)
		tip = held + Vector3(0, p.height * 0.8, 0)

	var lean := 0.16 + s * 0.5
	_turn(bones, bones.find_bone("Abdomen"), right, -lean * 0.45)
	_turn(bones, bones.find_bone("Chest"), right, -lean * 0.55)

	var rests: Array = []
	for k in 2:
		var side := right * (1.0 if k == 1 else -1.0)
		rests.append(Vector3(0, -0.28 + sin(seconds * 2.0 + k * 1.3 + i) * 0.015, (SEAT - 1.9) * p.sign) + side * 1.45)

	# kepala melirik bidak
	var head := bones.find_bone("Head")
	var look := tip if reaching >= 0 else focus
	_turn(bones, head, Vector3.UP, clampf(atan2(look.dot(-right), SEAT), -0.5, 0.5) + sin(seconds * 0.45 + i * 3) * 0.04)
	_turn(bones, head, right, -0.1 - s * 0.15 + sin(seconds * 0.6 + i) * 0.02)

	for k in 2:
		var arm: Dictionary = p.arms[k]
		var side := right * (1.0 if k == 1 else -1.0)
		var pole := side + Vector3(0, -0.45, 0) - front * 0.25
		var rest: Vector3 = rests[k]
		var fingers := (front * 0.9 - side * 0.45 + Vector3(0, -0.12, 0)).normalized()
		var curl := 0.12
		if k == reaching:
			var point := (front * 0.55 + Vector3.DOWN).normalized() # jari datang dari atas
			fingers = fingers.slerp(point, s)
			curl = 0.62 if f > GRAB - 0.06 and f < DROP + 0.04 else lerpf(0.12, -0.05, s)
		p.grip[k] = lerpf(p.grip[k], curl, minf(1.0, delta * 16))
		if k != reaching:
			_solve(bones, arm, rest, pole)
			_orient_hand(bones, arm, fingers, -side)
			_curl(bones, arm, p.grip[k])
			continue
		var scale_now: float = bones.global_basis.get_scale().x
		var wrist: Vector3 = rest.lerp(tip - fingers * arm.hand * scale_now, s)
		wrist.y += sin(PI * s) * 1.5 # melengkung di atas bidak lain
		# dua putaran: putaran kedua mengoreksi selisih titik jepit yang sebenarnya
		for pass_number in 3:
			p.model.position = base
			_lean_to(p, arm, wrist)
			_solve(bones, arm, wrist, pole)
			_orient_hand(bones, arm, fingers, -side)
			_curl(bones, arm, p.grip[k])
			var pinch := Vector3.ZERO
			for bone in arm.tips:
				pinch += bones.global_transform * bones.get_bone_global_pose(bone).origin / 2.0
			p.miss = pinch.distance_to(tip)
			if pass_number < 2:
				wrist += (tip - pinch) * s


# lengan tidak sampai: sisanya dengan memajukan badan
func _lean_to(p: Player, arm: Dictionary, wrist: Vector3) -> void:
	var bones := p.bones
	var shoulder: Vector3 = bones.global_transform * bones.get_bone_global_pose(arm.upper).origin
	var reach: float = (arm.a + arm.b) * bones.global_basis.get_scale().x * 0.95
	var short := wrist - shoulder
	var flat := Vector3(short.x, 0, short.z)
	var over := flat.length() - sqrt(maxf(0.0, reach * reach - short.y * short.y))
	if over > 0:
		p.model.position += flat.normalized() * over
