extends Node3D
# Suasana meja: meja kayu dan dua pemain yang duduk berhadapan (model di models/, lihat LISENSI.txt).
# Tulang diputar di sendinya, jadi lengan tidak pernah memanjang: untuk petak jauh badan ikut maju.
# Pemain di sisi kamera hanya ditampilkan lengannya supaya papan tidak tertutup.

const REACH := 1.6 # lama satu gerakan tangan, detik
const SEAT := 7.2
const SIZE := 8.2 # tinggi model asli kira-kira 1,8 satuan
const HIP := -2.2 # tinggi pinggang saat duduk
const HIP_REST := 0.92 # tinggi pinggang model asli (titik asalnya di kaki)
const ARM_BONES := ["LowerArm", "Wrist", "Index", "Middle", "Ring", "Pinky", "Thumb"]

var board # board.gd
var _players: Array = [] # [putih, hitam]
var _move := [-1, -1]
var _reach := REACH


class Player:
	var sign := 1.0 # +1 duduk di sisi +z (putih)
	var model: Node3D
	var bones: Skeleton3D
	var arms: Array = [] # [kiri, kanan], tiap lengan kamus indeks tulang
	var parts: Array = [] # [MeshInstance3D, mesh utuh, mesh lengan saja]
	var grip := [0.15, 0.15]
	var lean := 0.0
	var tag := Label3D.new()


func _ready() -> void:
	var wood := _material(Color("6b3f22"), 0.6)
	_mesh(_box(Vector3(14.5, 0.35, 12.4)), wood, Vector3(0, -0.8, 0))
	_mesh(_box(Vector3(15.0, 0.18, 12.9)), _material(Color("4a2a17"), 0.5), Vector3(0, -1.03, 0))
	for x in [-6.6, 6.6]:
		for z in [-5.6, 5.6]:
			_mesh(_box(Vector3(.6, 6, .6)), wood, Vector3(x, -4, z))
	for side in [1.0, -1.0]:
		_mesh(_box(Vector3(4.6, 6.0, .45)), _material(Color("3b2113"), 0.6), Vector3(0, -1.2, (SEAT + 1.3) * side)) # sandaran kursi
	_players = [_player(1.0, preload("res://models/pria.glb")), _player(-1.0, preload("res://models/wanita.glb"))]


static func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m


static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _mesh(mesh: Mesh, material: Material, at: Vector3) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	add_child(node)


func _player(side: float, scene: PackedScene) -> Player:
	var p := Player.new()
	p.sign = side
	p.model = scene.instantiate()
	p.model.scale = Vector3.ONE * SIZE
	p.model.rotation.y = PI if side > 0 else 0.0 # depan model = +z
	add_child(p.model)
	p.bones = p.model.find_children("*", "Skeleton3D", true, false)[0]
	for node: MeshInstance3D in p.model.find_children("*", "MeshInstance3D", true, false):
		var label := String(node.name).to_lower()
		if "feet" in label or "foot" in label:
			node.visible = false # selalu di bawah meja
		elif node.skin:
			node.custom_aabb = AABB(Vector3(-50, -50, -50), Vector3(100, 100, 100)) # pose jauh tidak membuatnya hilang
			p.parts.append([node, node.mesh, _arms_only(node, p.bones)])
	for letter in ["L", "R"]:
		p.arms.append(_arm_info(p.bones, letter))
	p.tag.font_size = 72
	p.tag.pixel_size = 0.008
	p.tag.outline_size = 20
	p.tag.modulate = Color("ffd67a")
	add_child(p.tag)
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
		skin.cull_mode = BaseMaterial3D.CULL_DISABLED # ujung potongan di siku tidak tampak bolong
		out.surface_set_material(out.get_surface_count() - 1, skin)
	return out


static func _arm_info(bones: Skeleton3D, letter: String) -> Dictionary:
	var at := func(bone: String) -> int: return bones.find_bone(bone + "." + letter)
	var rest := func(bone: String) -> Vector3: return bones.get_bone_global_rest(at.call(bone)).origin
	var forward: Vector3 = (rest.call("Middle2") - rest.call("Wrist")).normalized()
	var across: Vector3 = (rest.call("Index2") - rest.call("Pinky2")).normalized()
	var palm := forward.cross(across).normalized()
	if palm.dot(rest.call("Thumb2") - rest.call("Wrist")) < 0:
		palm = -palm
	var fingers := []
	for finger in ["Index", "Middle", "Ring", "Pinky", "Thumb"]:
		for i in range(1, 4):
			var bone: int = at.call(finger + str(i))
			if bone < 0:
				continue
			var axis := bones.get_bone_global_rest(bone).basis.orthonormalized().inverse() * forward.cross(palm).normalized()
			fingers.append([bone, axis.normalized(), bones.get_bone_rest(bone).basis.get_rotation_quaternion(), 0.45 if finger == "Thumb" else 1.0])
	return {"upper": at.call("UpperArm"), "lower": at.call("LowerArm"), "wrist": at.call("Wrist"), "middle": at.call("Middle2"),
		"index": at.call("Index2"), "pinky": at.call("Pinky2"), "fingers": fingers,
		"a": rest.call("UpperArm").distance_to(rest.call("LowerArm")), "b": rest.call("LowerArm").distance_to(rest.call("Wrist"))}


# nama di meja, depan masing-masing pemain
func set_names(white: String, black: String) -> void:
	_players[0].tag.text = white
	_players[1].tag.text = black


# tinggi kepala pemain (untuk balon pesan)
func head_point(white: bool) -> Vector3:
	return Vector3(0, 5.0, SEAT * (1 if white else -1))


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


func _process(delta: float) -> void:
	var seconds := Time.get_ticks_msec() / 1000.0
	var now := [board.last_from, board.last_to]
	if now != _move:
		_move = now
		_reach = 0.0 if board.anim_time < 1 else REACH # hanya untuk langkah yang dianimasikan
	_reach = minf(REACH, _reach + delta)
	var mover := -1
	var focus := Vector3.ZERO
	if now[1] >= 0 and board.pieces[now[1]] != 0:
		mover = 0 if board.pieces[now[1]] > 0 else 1
		focus = board._center(now[1])
	if board.selected >= 0:
		focus = board._center(board.selected)
	var camera := get_viewport().get_camera_3d()
	for i in 2:
		_pose(_players[i], i, delta, seconds, focus, now, mover == i and _reach < REACH and now[0] >= 0, camera)


func _pose(p: Player, i: int, delta: float, seconds: float, focus: Vector3, now: Array, moving: bool, camera: Camera3D) -> void:
	var near := camera != null and camera.global_position.z * p.sign > absf(camera.global_position.x) * 0.6 and camera.global_position.z * p.sign > 4
	for part in p.parts:
		part[0].mesh = part[2] if near else part[1]
		part[0].visible = part[0].mesh.get_surface_count() > 0
	# nama: di meja untuk pemain dekat, melayang di atas kepala untuk yang di seberang
	p.tag.position = Vector3(0, -0.55, (SEAT - 1.3) * p.sign) if near else Vector3(0, 5.3, SEAT * p.sign)
	p.tag.rotation = Vector3(-PI / 2, 0.0 if p.sign > 0 else PI, 0)
	p.tag.billboard = BaseMaterial3D.BILLBOARD_DISABLED if near else BaseMaterial3D.BILLBOARD_ENABLED

	var front := Vector3(0, 0, -p.sign)
	var right := front.cross(Vector3.UP) # kanan pemain
	var bones := p.bones
	bones.reset_bone_poses()

	# tujuan tangan yang sedang melangkah
	var reaching := -1
	var goal := Vector3.ZERO
	var out := 0.0 # seberapa jauh tangan sudah meninggalkan posisi diam
	var pinch := 0.15
	if moving:
		var from: Vector3 = board._center(now[0])
		var to: Vector3 = board._center(now[1])
		reaching = 1 if (from - p.model.position).dot(right) >= 0 else 0
		var t := _reach / REACH
		out = smoothstep(0.0, 0.3, t) - smoothstep(0.7, 1.0, t)
		var carry := smoothstep(0.3, 0.7, t)
		goal = from.lerp(to, carry) + Vector3(0, 1.9 + sin(PI * carry) * 1.0, 0) - front * 0.9
		pinch = 0.75 if t > 0.25 and t < 0.72 else 0.15

	# badan maju hanya sejauh yang tidak bisa dicapai lengan
	var base := Vector3(0, HIP - HIP_REST * SIZE + sin(seconds * 1.7 + i * 2.1) * 0.04, SEAT * p.sign)
	p.model.position = base
	p.lean = lerpf(p.lean, 0.18 + out * 0.35, minf(1.0, delta * 10))
	_turn(bones, bones.find_bone("Abdomen"), right, -p.lean * 0.5)
	_turn(bones, bones.find_bone("Chest"), right, -p.lean * 0.5)
	if reaching >= 0:
		var arm: Dictionary = p.arms[reaching]
		var shoulder: Vector3 = bones.global_transform * bones.get_bone_global_pose(arm.upper).origin
		var length: float = (arm.a + arm.b) * bones.global_basis.get_scale().x * 0.94
		var short := goal - shoulder
		var over := maxf(0.0, short.length() - length)
		if over > 0:
			var shift := short.normalized() * over
			p.model.position = base + Vector3(shift.x, maxf(shift.y, 0.0), shift.z) * clampf(out * 1.2, 0.0, 1.0)

	# kepala melirik petak terakhir
	var head := bones.find_bone("Head")
	_turn(bones, head, Vector3.UP, clampf(atan2(focus.dot(-right), SEAT), -0.5, 0.5) + sin(seconds * 0.45 + i * 3) * 0.05)
	_turn(bones, head, right, -0.12 + sin(seconds * 0.6 + i) * 0.03)

	for k in 2:
		var arm: Dictionary = p.arms[k]
		var side := right * (1.0 if k == 1 else -1.0)
		var target := Vector3(0, -0.3 + sin(seconds * 2.0 + k * 1.3 + i) * 0.02, (SEAT - 1.7) * p.sign) + side * 1.5
		var point := (front * 0.9 - side * 0.45 + Vector3(0, -0.1, 0)).normalized()
		var curl := 0.15
		if k == reaching:
			target = target.lerp(goal, out)
			point = point.lerp((front + Vector3(0, -0.75, 0)).normalized(), out).normalized()
			curl = pinch
		p.grip[k] = lerpf(p.grip[k], curl, minf(1.0, delta * 14))
		_solve(bones, arm, target, side + Vector3(0, -0.35, 0) - front * 0.2)
		_orient_hand(bones, arm, point, -side)
		_curl(bones, arm, p.grip[k])
