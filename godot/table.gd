extends Node3D
# Suasana meja: meja, kursi, dan dua pemain yang duduk berhadapan (model di models/, lihat LISENSI.txt).
# Bidak yang baru jalan ikut tangan: diraih, diangkat, diletakkan. Lengan tidak pernah memanjang.
# Pemain di sisi kamera hanya ditampilkan lengannya supaya papan tidak tertutup.

const CHARS := ["pria", "wanita", "petani", "petualang", "wanita2"]
const CHAR_NAMES := [["Eksekutif", "Executive"], ["Santai", "Casual"], ["Petani", "Farmer"], ["Petualang", "Adventurer"], ["Anggun", "Elegant"]]
const MOVE_TIME := 1.3 # langkah tangan terdekat; makin jauh makin lama supaya tidak menyentak
const NEAR_BACK := 3.6 # pemain di sisi kamera mundur sejauh ini supaya papan tidak tertutup
const GRAB := 0.34 # bagian waktu saat bidak mulai terangkat
const DROP := 0.68 # bidak diletakkan
const SEAT := 7.0
const SIZE := 8.2
const HIP := -2.2 # tinggi pinggang saat duduk
const HIP_REST := 0.92 # tinggi pinggang model asli (titik asalnya di kaki)
const SINK := [0.0, 0.62, 0.0, 0.0, 0.52] # model berpinggang tinggi diturunkan sampai menempel dudukan
const RISE := 2.4 # bidak jauh: setengah berdiri setinggi ini
const STRETCH := 0.22 # sisa jarak yang boleh ditambahkan ke lengan
const FLOOR := -6.6
const FINGER_CURL := {"Index": 1.0, "Middle": 0.85, "Ring": 0.6, "Pinky": 0.5, "Thumb": 0.5}

signal touched(what: String) # "lift", "placed"

var board # board.gd
var _players: Array = [null, null] # [putih, hitam]
var _tags: Array = []
var _backs: Array = [] # sandaran kursi, disembunyikan bila membelakangi kamera
var _chairs: Array = []
var _move := [-1, -1]
var _carrier := -1 # pemain yang sedang membawa bidak


class Player:
	var sign := 1.0 # +1 duduk di sisi +z (putih)
	var type := 0
	var model: Node3D
	var bones: Skeleton3D
	var arms: Array = [] # [kiri, kanan], tiap lengan kamus indeks tulang
	var grip := [0.12, 0.12]
	var t := MOVE_TIME # waktu dalam pekerjaan tangan
	var jobs: Array = [] # {from, to, square, height, time}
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


# Gabungkan anak MeshInstance3D yang diam jadi satu gambar per bahan (web jauh lebih ringan).
static func bake(root: Node3D) -> void:
	var groups := {}
	for node in root.get_children():
		if not node is MeshInstance3D:
			continue
		var m: StandardMaterial3D = node.material_override
		var key = m if m.albedo_texture != null else [m.albedo_color, m.roughness, m.metallic, m.shading_mode, node.cast_shadow]
		if not groups.has(key):
			groups[key] = [SurfaceTool.new(), m, node.cast_shadow]
		groups[key][0].append_from(node.mesh, 0, node.transform)
		root.remove_child(node)
		node.queue_free()
	for group in groups.values():
		var merged := MeshInstance3D.new()
		merged.mesh = group[0].commit()
		merged.material_override = group[1]
		merged.cast_shadow = group[2]
		root.add_child(merged)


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
	for layer in [[-0.8, 0.34, 14.6, 11.8, warm], [-1.04, 0.16, 14.2, 11.4, dark]]:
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
		_add(_box(Vector3(0.3, 0.8, 9.0)), dark, Vector3(x, -1.5, 0))
	for z in [-5.0, 5.0]:
		_add(_box(Vector3(12.2, 0.8, 0.3)), dark, Vector3(0, -1.5, z))
	var leg := -1.12 - FLOOR # kaki meja tirus
	for x in [-6.4, 6.4]:
		for z in [-5.15, 5.15]:
			_add(_tube(0.48, 0.24, leg), dark, Vector3(x, FLOOR + leg / 2, z))
			_add(_ball(0.55), gold, Vector3(x, -1.7, z))
			_add(_tube(0.3, 0.36, 0.3), gold, Vector3(x, FLOOR + 0.15, z))
	for side in [1.0, -1.0]:
		_chair(side, dark, gold)
	bake(self)


func _chair(side: float, frame: Material, gold: Material) -> void:
	var chair := Node3D.new()
	add_child(chair)
	_chairs.append(chair)
	var rest := Node3D.new()
	chair.add_child(rest)
	_backs.append(rest)
	var cushion := _material(Color("9b1c31"), 0.85)
	var seat := HIP - 0.75
	var back := (SEAT + 1.55) * side
	_add(_box(Vector3(4.4, 0.35, 3.2)), frame, Vector3(0, seat - 0.3, (SEAT + 0.2) * side), Vector3.ZERO, chair)
	_add(_box(Vector3(3.9, 0.45, 2.7)), cushion, Vector3(0, seat, (SEAT + 0.2) * side), Vector3.ZERO, chair)
	var front_leg := seat - 0.4 - FLOOR
	for x in [-1.9, 1.9]:
		_add(_tube(0.24, 0.15, front_leg), frame, Vector3(x, FLOOR + front_leg / 2, (SEAT - 1.1) * side), Vector3.ZERO, chair)
		var low := seat - FLOOR # kaki belakang sampai dudukan
		_add(_tube(0.22, 0.18, low), frame, Vector3(x, FLOOR + low / 2, back), Vector3.ZERO, chair)
		_add(_tube(0.22, 0.22, 3.0 - seat), frame, Vector3(x, (3.0 + seat) / 2, back), Vector3.ZERO, rest)
		_add(_ball(0.34), gold, Vector3(x, 3.2, back), Vector3.ZERO, rest)
	_add(_tube(0.28, 0.28, 3.8), frame, Vector3(0, 2.6, back), Vector3(0, 0, PI / 2), rest)
	_add(_tube(0.16, 0.16, 3.8), frame, Vector3(0, -1.6, back), Vector3(0, 0, PI / 2), rest)
	for x in [-1.0, 0.0, 1.0]:
		_add(_box(Vector3(0.5, 4.1, 0.18)), frame, Vector3(x, 0.5, back), Vector3.ZERO, rest)
	_add(_tube(0.5, 0.5, 0.22), gold, Vector3(0, 0.5, back - 0.12 * side), Vector3(PI / 2, 0, 0), rest)
	bake(chair)
	bake(rest)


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
		node.custom_aabb = AABB(Vector3(-50, -50, -50), Vector3(100, 100, 100)) # pose jauh tidak membuatnya hilang
	for letter in ["L", "R"]:
		p.arms.append(_arm_info(p.bones, letter))
	return p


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
	var grow := bones.get_bone_pose_scale(arm.upper).x
	var a: float = arm.a * grow
	var b: float = arm.b * grow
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
func _sit(p: Player, front: Vector3, drop: float) -> void:
	var bones := p.bones
	var into := bones.global_transform.affine_inverse()
	var root := bones.find_bone("Root")
	for letter in ["L", "R"]:
		var upper := bones.find_bone("UpperLeg." + letter)
		var lower := bones.find_bone("LowerLeg." + letter)
		var foot := bones.find_bone("Foot." + letter)
		var hip: Vector3 = bones.global_transform * bones.get_bone_global_pose(upper).origin
		var spread: float = signf((hip - p.model.position).dot(front.cross(Vector3.UP))) * 0.35
		# drop > 0: pinggang turun, paha naik; < 0: pinggang naik, paha turun. Telapak tetap di lantai.
		var femur := bones.get_bone_global_rest(upper).origin.distance_to(bones.get_bone_global_rest(lower).origin) * bones.global_basis.get_scale().x
		var tilt := clampf(drop / femur - 0.06, -0.85, 0.7)
		var thigh := (front + front.cross(Vector3.UP) * spread * 0.4).normalized() * sqrt(1.0 - tilt * tilt) + Vector3.UP * tilt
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


# lama sampai bidak mendarat
static func move_time(from: int, to: int) -> float:
	@warning_ignore("integer_division")
	return MOVE_TIME + 0.13 * Vector2(to % 8 - from % 8, to / 8 - from / 8).length()


static func landing(from: int, to: int) -> float:
	return move_time(from, to) * DROP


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
			mover.jobs = [{"from": board._center(now[0]), "to": board._center(now[1]),
				"square": now[1], "height": board.HEIGHT[absi(board.pieces[now[1]])], "time": move_time(now[0], now[1])}]
	for i in 2:
		var p: Player = _players[i]
		if p.jobs.is_empty():
			continue
		var job: Dictionary = p.jobs[0]
		var before: float = p.t / job.time
		p.t = minf(job.time, p.t + delta)
		var f: float = p.t / job.time
		if i != _carrier:
			continue
		board.anim_time = smoothstep(GRAB, DROP, f)
		if before < GRAB and f >= GRAB:
			touched.emit("lift")
		if before < DROP and f >= DROP:
			touched.emit("placed")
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
	# nama: di meja untuk pemain dekat, melayang di atas kepala untuk yang di seberang
	var tag: Label3D = _tags[i]
	tag.position = Vector3(-3.1 * p.sign, -0.5, (SEAT - 1.5) * p.sign) if near else Vector3(0, 4.5, SEAT * p.sign)
	tag.rotation = Vector3(-PI / 2, 0.0 if p.sign > 0 else PI, 0)
	tag.billboard = BaseMaterial3D.BILLBOARD_DISABLED if near else BaseMaterial3D.BILLBOARD_ENABLED

	var front := Vector3(0, 0, -p.sign)
	var right := front.cross(Vector3.UP) # kanan pemain
	var bones := p.bones
	bones.reset_bone_poses()
	# garis waktu pekerjaan: s = 0 di posisi diam, 1 di bidak
	var f := 1.0
	var reaching := -1
	var tip := Vector3.ZERO # titik yang dijepit jari
	var s := 0.0
	if not p.jobs.is_empty():
		var job: Dictionary = p.jobs[0]
		f = p.t / job.time
		if f < 1.0:
			s = smoothstep(0.0, GRAB, f) * (1.0 - smoothstep(DROP, 1.0, f))
			reaching = 1 if (job.from as Vector3).dot(right) >= 0 else 0
			var held: Vector3 = job.from
			if f >= DROP:
				held = job.to
			elif f > GRAB:
				held = board.piece_position(job.square)
			tip = held + Vector3(0, job.height * 0.8, 0)

	# pemain di sisi kamera duduk agak mundur, menarik kursinya saat meraih
	var seat := SEAT + (NEAR_BACK * (1.0 - s) if near else 0.0)
	_chairs[i].position.z = (seat - SEAT) * p.sign

	# seberapa jauh bidak di luar jangkauan duduk: 0 dekat, 1 harus setengah berdiri
	var far := 0.0
	if reaching >= 0:
		far = smoothstep(2.5, 8.0, Vector2(tip.x, tip.z - seat * p.sign).length()) * s
	var drop: float = SINK[p.type] - far * RISE
	var base := Vector3(0, HIP - HIP_REST * SIZE - drop + sin(seconds * 1.7 + i * 2.1) * 0.03, (seat - far * 1.6) * p.sign)
	p.model.position = base
	_sit(p, front, drop)

	var lean := 0.16 + s * 0.3 + far * 0.75
	_turn(bones, bones.find_bone("Abdomen"), right, -lean * 0.45)
	_turn(bones, bones.find_bone("Chest"), right, -lean * 0.55)

	var rests: Array = []
	for k in 2:
		var side := right * (1.0 if k == 1 else -1.0)
		rests.append(Vector3(0, -0.28 + far * 0.45 + sin(seconds * 2.0 + k * 1.3 + i) * 0.015, (SEAT - 1.9) * p.sign) + side * 1.45)

	# kepala melirik bidak
	var head := bones.find_bone("Head")
	var look := tip if reaching >= 0 else focus
	_turn(bones, head, Vector3.UP, clampf(atan2(look.dot(-right), SEAT), -0.5, 0.5) + sin(seconds * 0.45 + i * 3) * 0.04)
	_turn(bones, head, right, -0.1 - s * 0.15 + far * 0.8 + sin(seconds * 0.6 + i) * 0.02) # badan condong, kepala tetap tegak

	for k in 2:
		var arm: Dictionary = p.arms[k]
		var side := right * (1.0 if k == 1 else -1.0)
		var pole := side + Vector3(0, lerpf(-0.45, 0.5, s if k == reaching else 0.0), 0) - front * 0.25 # siku tidak menembus meja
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
			_reach_more(p, arm, wrist)
			_solve(bones, arm, wrist, pole)
			_orient_hand(bones, arm, fingers, -side)
			_curl(bones, arm, p.grip[k])
			var pinch := Vector3.ZERO
			for bone in arm.tips:
				pinch += bones.global_transform * bones.get_bone_global_pose(bone).origin / 2.0
			p.miss = pinch.distance_to(tip)
			if pass_number < 2:
				wrist += (tip - pinch) * s


# masih kurang sampai: geser badan ke samping (tidak pernah maju ke meja), sisanya lengan sedikit lebih panjang
func _reach_more(p: Player, arm: Dictionary, wrist: Vector3) -> void:
	var bones := p.bones
	bones.set_bone_pose_scale(arm.upper, Vector3.ONE)
	var shoulder: Vector3 = bones.global_transform * bones.get_bone_global_pose(arm.upper).origin
	var reach: float = (arm.a + arm.b) * bones.global_basis.get_scale().x * 0.97
	var short := wrist - shoulder
	if short.length() <= reach:
		return
	var side := signf(short.x) * minf(absf(short.x), minf(1.6, short.length() - reach))
	p.model.position.x += side
	short.x -= side
	bones.set_bone_pose_scale(arm.upper, Vector3.ONE * clampf(short.length() / reach, 1.0, 1.0 + STRETCH))
