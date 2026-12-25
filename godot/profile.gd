extends Node
# Profil pemain: nama, avatar atau foto, daerah, dan pencapaian. Disimpan di HP, salinannya di server (friends.gd).

const PHOTO := "user://foto-profil.png"
const WILAYAH := "https://wilayah.id/api/"
const PERMISSION := "android.permission.ACCESS_COARSE_LOCATION"
# [statistik, target, ikon, judul, title, keterangan, description]
const ACHIEVEMENTS := [
	["main", 1, "play", "Langkah Pertama", "First Step", "Selesaikan 1 permainan", "Finish 1 game"],
	["menang", 1, "star", "Kemenangan Perdana", "First Win", "Menang lawan komputer atau mabar", "Beat the computer or an online rival"],
	["menang", 25, "crown", "Kolektor Piala", "Trophy Collector", "Menang 25 kali", "Win 25 games"],
	["makan", 50, "swords", "Pemburu", "Hunter", "Makan 50 bidak lawan", "Capture 50 pieces"],
	["rokade", 1, "box", "Raja Aman", "Safe King", "Lakukan rokade", "Castle once"],
	["promosi", 1, "rocket", "Naik Pangkat", "Promoted", "Promosikan pion", "Promote a pawn"],
	["kilat", 1, "sparkle", "Skakmat Kilat", "Lightning Mate", "Skakmat dalam 25 langkah", "Checkmate within 25 moves"],
	["sulit", 1, "robot", "Penakluk Mesin", "Machine Slayer", "Kalahkan komputer Sulit ke atas", "Beat Hard or higher"],
	["gm", 1, "trophy", "Grandmaster", "Grandmaster", "Kalahkan komputer Grandmaster", "Beat the Grandmaster level"],
	["online", 5, "online", "Petarung Online", "Challenger", "Selesaikan 5 mabar", "Finish 5 online games"],
	["menang_online", 1, "flag", "Bintang Arena", "Arena Star", "Menang mabar", "Win an online game"],
	["nonton", 1, "users", "Penonton Setia", "Spectator", "Tonton mabar orang lain", "Watch someone's game"],
]

var game # main.gd
var _chip: HBoxContainer


# ---------- pencapaian ----------

func stat(key: String) -> int:
	return int(game.pref("stat", {}).get(key, 0))


func add(key: String) -> void:
	var stats: Dictionary = game.pref("stat", {}).duplicate()
	stats[key] = int(stats.get(key, 0)) + 1
	game.set_pref("stat", stats)
	for a in ACHIEVEMENTS:
		if a[0] == key and a[1] == stats[key]:
			game.hint(UI.s("Pencapaian baru: ", "Achievement unlocked: ") + UI.s(a[3], a[4]))


func _done_count() -> int:
	return ACHIEVEMENTS.filter(func(a): return stat(a[0]) >= a[1]).size()


func achievements() -> void:
	var p := GamePopup.new(UI.s("Pencapaian", "Achievements"), "trophy", UI.AMBER)
	for a in ACHIEVEMENTS:
		var have := mini(stat(a[0]), a[1])
		UI.section(p.body, a[2], UI.s(a[3], a[4]), UI.AMBER if have >= a[1] else UI.GREY,
			"%s  (%d/%d)" % [UI.s(a[5], a[6]), have, a[1]])
	p.button(UI.s("Kembali", "Back"), UI.GREY, open)
	game.show_popup(p)


# ---------- tampilan ----------

# Avatar 0-11 keping bidak, 12-17 lambang; -1 foto sendiri.
func _avatar(parent: Node, index: int, size: float) -> Control:
	if index < 0 and FileAccess.file_exists(PHOTO):
		var photo := TextureRect.new()
		photo.texture = ImageTexture.create_from_image(Image.load_from_file(PHOTO))
		photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		photo.custom_minimum_size = Vector2(size, size)
		photo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		photo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(photo)
		return photo
	index = maxi(index, 0)
	if index < 12:
		var coin := Widgets.Coin.new(index % 6 + 1, index < 6, size)
		coin.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		parent.add_child(coin)
		return coin
	var icons := ["crown", "star", "swords", "trophy", "rocket", "sparkle"]
	var colors := [UI.RED, UI.SKY, UI.GREEN, UI.PURPLE, UI.PINK, UI.TEAL]
	return UI.badge(parent, icons[index - 12], colors[index - 12], size)


func chip(parent: Node) -> void:
	var p := UI.panel(parent, UI.box(Color("140c2e", 0.7), 24, Color("ffd67a", 0.5), 1, 6))
	_chip = UI.row(p, 10)
	_fill_chip()
	UI.pressable(p, open)
	game.tiles.append(p)


func _fill_chip() -> void:
	if not is_instance_valid(_chip):
		return
	for child in _chip.get_children():
		child.free()
	_avatar(_chip, game.pref("avatar", 1), 44)
	var words := UI.column(_chip, 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	var nick: String = game.pref("nama", "")
	UI.label(words, nick if nick != "" else UI.s("Pemain", "Player"), 15, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
	var place := _place()
	UI.label(words, place if place != "" else UI.s("Ketuk untuk atur profil", "Tap to set up your profile"), 11, Color(1, 1, 1, 0.75), false, HORIZONTAL_ALIGNMENT_LEFT)
	var score := UI.label(_chip, "%d/%d  " % [_done_count(), ACHIEVEMENTS.size()], 13, UI.GOLD, true, HORIZONTAL_ALIGNMENT_RIGHT)
	score.size_flags_horizontal = Control.SIZE_SHRINK_END
	score.autowrap_mode = TextServer.AUTOWRAP_OFF


func _country() -> String:
	var code := str(game.pref("negara", "ID"))
	return code if code.length() == 2 else "ID" # versi lama bisa menyimpan "<null>"


func _place() -> String:
	var parts: Array = [game.pref("kota", ""), game.pref("provinsi", "")].filter(func(t): return t != "")
	if not parts.is_empty() or game.pref("negara", null) != null:
		parts.append(TranslationServer.get_country_name(_country()))
	return ", ".join(PackedStringArray(parts))


func _choose(key: String, value) -> void:
	game.set_pref(key, value)
	_fill_chip()


func open(instant := false) -> void:
	var p := GamePopup.new(UI.s("Profil Saya", "My Profile"), "users", UI.PURPLE)
	p.instant = instant

	# kartu nama: foto besar, nama, ID, angka-angka
	var head := UI.panel(p.body, UI.box(Color(1, 1, 1, 0.12), 20, Color("ffd67a", 0.6), 2, 14))
	var top := UI.column(head, 10)
	_avatar(top, game.pref("avatar", 1), 104)
	var nick: LineEdit = game.online._field(UI.s("Nama pemain", "Player name"), str(game.pref("nama", "")), 16)
	nick.alignment = HORIZONTAL_ALIGNMENT_CENTER
	nick.text_changed.connect(func(text): _choose("nama", text.strip_edges()))
	top.add_child(nick)
	var id: String = game.pref("id_teman", "")
	if id != "":
		UI.label(top, "ID  " + id, 14, UI.GOLD, true)
	var numbers := UI.row(top, 8)
	_number(numbers, str(stat("main")), UI.s("Main", "Games"))
	_number(numbers, str(stat("menang")), UI.s("Menang", "Wins"))
	_number(numbers, "%d/%d" % [_done_count(), ACHIEVEMENTS.size()], UI.s("Lencana", "Badges"))

	var faces := UI.section(p.body, "sparkle", "Avatar", UI.PINK)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	faces.add_child(grid)
	for i in 18:
		var cell := UI.panel(grid, UI.box(Color(1, 1, 1, 0.3) if game.pref("avatar", 1) == i else Color.TRANSPARENT, 14, UI.GOLD, 2 if game.pref("avatar", 1) == i else 0, 3))
		cell.custom_minimum_size = Vector2(44, 44)
		_avatar(cell, i, 38)
		var pick := UI.pressable(cell, func():
			_choose("avatar", i)
			open(true))
		pick.mouse_filter = Control.MOUSE_FILTER_PASS
	var photos := UI.row(faces, 8)
	_row_button(photos, UI.s("Upload foto", "Upload photo"), UI.SKY, _choose_photo)
	if game.pref("avatar", 1) == -1:
		_row_button(photos, UI.s("Putar foto", "Rotate"), UI.GREY, _rotate_photo)

	var area := UI.section(p.body, "globe", UI.s("Daerah", "Region"), UI.TEAL)
	_row_button(_line(area, UI.s("Negara", "Country")), TranslationServer.get_country_name(_country()), UI.GREY, _pick_country)
	if _country() == "ID":
		var province: String = game.pref("provinsi", "")
		var city: String = game.pref("kota", "")
		_row_button(_line(area, UI.s("Provinsi", "Province")), province if province != "" else UI.s("Pilih…", "Choose…"), UI.GREY, _pick_province)
		_row_button(_line(area, UI.s("Kab/Kota", "City")), city if city != "" else UI.s("Pilih…", "Choose…"), UI.GREY, _pick_city)
	else:
		for key in ["provinsi", "kota"]:
			var field: LineEdit = game.online._field("…", game.pref(key, ""), 40)
			field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			field.text_changed.connect(func(text): _choose(key, text.strip_edges()))
			_line(area, UI.s("Provinsi", "Province") if key == "provinsi" else UI.s("Kota", "City")).add_child(field)
	_row_button(area, UI.s("Gunakan lokasi saat ini", "Use my current location"), UI.ORANGE, _locate)

	_row_button(p.body, UI.s("Pencapaian", "Achievements"), UI.AMBER, achievements)
	_row_button(p.body, UI.s("Akun: cadangkan & pulihkan", "Account: back up & restore"), UI.TEAL, game.account.open)
	p.button(UI.s("Selesai", "Done"), UI.GREEN, func():
		game.friends.sync()
		game.account.sync())
	game.show_popup(p)


func _number(parent: Node, value: String, title: String) -> void:
	var cell := UI.panel(parent, UI.box(Color(0, 0, 0, 0.28), 14, Color.TRANSPARENT, 0, 8))
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := UI.column(cell, 0)
	UI.label(v, value, 20, UI.GOLD, true)
	UI.label(v, title, 11, Color(1, 1, 1, 0.75))


# baris "judul: isian" dengan lebar judul yang sama
func _line(parent: Node, title: String) -> HBoxContainer:
	var row := UI.row(parent, 8)
	var label := UI.label(row, title, 13, UI.TEXT, false, HORIZONTAL_ALIGNMENT_LEFT)
	label.custom_minimum_size.x = 72
	label.size_flags_horizontal = Control.SIZE_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	return row


func _row_button(parent: Node, text: String, color: Color, action: Callable) -> void:
	var b := UI.button(parent, text, color, action)
	b.add_theme_font_size_override("font_size", 14)
	b.clip_text = true
	b.mouse_filter = Control.MOUSE_FILTER_PASS # geser daftar tetap jalan di atas tombol


# ---------- daerah ----------

# items: [[kode, nama]]
func _pick(title: String, items: Array, chosen: Callable) -> void:
	var p := GamePopup.new(title, "globe", UI.TEAL)
	var search: LineEdit = game.online._field(UI.s("Cari…", "Search…"), "", 30)
	p.body.add_child(search)
	var buttons: Array = []
	for item in items:
		var b := UI.button(p.body, item[1], UI.GREY, func():
			p.close()
			chosen.call(item[0], item[1])
			_fill_chip()
			open(true))
		b.add_theme_font_size_override("font_size", 14)
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		buttons.append(b)
	search.text_changed.connect(func(text):
		for b in buttons:
			b.visible = text == "" or b.text.containsn(text))
	p.button(UI.s("Kembali", "Back"), UI.GREY, open)
	game.show_popup(p)


func _pick_country() -> void:
	var items: Array = []
	for code in TranslationServer.get_all_countries():
		items.append([code, TranslationServer.get_country_name(code)])
	items.sort_custom(func(a, b): return a[1] < b[1])
	items.push_front(["ID", TranslationServer.get_country_name("ID")])
	_pick(UI.s("Pilih Negara", "Choose Country"), items, func(code, _name):
		if code != _country():
			for key in ["provinsi", "kota", "kode_provinsi"]:
				game.set_pref(key, null)
		game.set_pref("negara", code))


func _pick_province() -> void:
	_fetch("provinces.json", func(items):
		_pick(UI.s("Pilih Provinsi", "Choose Province"), items, func(code, name):
			game.set_pref("negara", "ID")
			game.set_pref("kode_provinsi", code)
			game.set_pref("provinsi", name)
			game.set_pref("kota", null)))


func _pick_city() -> void:
	var code: String = game.pref("kode_provinsi", "")
	if code == "":
		_pick_province()
		return
	_fetch("regencies/%s.json" % code.uri_encode(), func(items):
		_pick(UI.s("Pilih Kabupaten/Kota", "Choose Regency/City"), items, func(_code, name): game.set_pref("kota", name)))


func _fetch(path: String, done: Callable) -> void:
	game.hint(UI.s("Memuat daftar wilayah…", "Loading regions…"))
	var http := HTTPRequest.new()
	http.timeout = 20
	add_child(http)
	http.request_completed.connect(func(result, status, _headers, body):
		http.queue_free()
		var reply = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and status == 200 else null
		var items: Array = []
		if reply is Dictionary and reply.get("data") is Array:
			for r in reply.data:
				if r is Dictionary:
					items.append([str(r.get("code", "")), str(r.get("name", ""))])
		if items.is_empty():
			game.hint(UI.s("Daftar wilayah gagal dimuat. Periksa internet.", "Could not load regions. Check your internet."))
		else:
			done.call(items))
	http.request(WILAYAH + path)


# Lokasi terakhir yang diketahui Android, lalu diterjemahkan jadi nama daerah oleh Geocoder Android.
func _locate() -> void:
	if OS.has_feature("web"):
		_web_locate()
		return
	if not Engine.has_singleton("AndroidRuntime"):
		game.hint(UI.s("Lokasi hanya bisa dipakai di HP.", "Location only works on a phone."))
		return
	if not OS.get_granted_permissions().has(PERMISSION) and not OS.request_permission(PERMISSION):
		var answer = await get_tree().on_request_permissions_result
		if not answer[1]:
			game.hint(UI.s("Izin lokasi ditolak.", "Location permission denied."))
			return
	var activity = Engine.get_singleton("AndroidRuntime").getActivity()
	var manager = activity.getSystemService("location")
	game.hint(UI.s("Mencari lokasi…", "Finding your location…"))
	# nama sumber ditulis langsung: isi List Java tidak berubah jadi String Godot
	var best = null
	for source in ["fused", "network", "gps", "passive"]:
		var found = manager.getLastKnownLocation(source)
		if found != null and (best == null or found.getTime() > best.getTime()):
			best = found
	print("lokasi: tersimpan=", best != null)
	if best != null:
		_name_place(activity, best)
		return
	# belum ada lokasi tersimpan: minta yang baru (Android 11+)
	var answered := [false]
	var receive := func(location):
		if answered[0]:
			return
		answered[0] = true
		print("lokasi: baru=", location != null)
		if location == null:
			_no_location()
		else:
			_name_place.call_deferred(activity, location)
	manager.getCurrentLocation("network", null, activity.getMainExecutor(), JavaClassWrapper.create_sam_callback("java.util.function.Consumer", receive))
	await get_tree().create_timer(15.0).timeout
	if not answered[0]:
		answered[0] = true
		_no_location()


func _no_location() -> void:
	game.hint.call_deferred(UI.s("Lokasi belum ada. Pastikan lokasi nyala, lalu coba lagi.", "No location yet. Make sure location is on, then retry."))


# Geocoder Android; sebagian HP hanya mengembalikan alamat kosong, maka cadangannya OpenStreetMap.
func _name_place(activity, location) -> void:
	var geocoder = JavaClassWrapper.wrap("android.location.Geocoder").Geocoder(activity)
	var list = geocoder.getFromLocation(location.getLatitude(), location.getLongitude(), 1)
	if list != null and list.size() > 0:
		var address = list.get(0)
		var city := _text(address.getSubAdminArea())
		if city == "":
			city = _text(address.getLocality())
		if _set_place(_text(address.getCountryCode()), _text(address.getAdminArea()), city):
			return
	print("lokasi: geocoder kosong, pakai openstreetmap")
	_ask_osm(location.getLatitude(), location.getLongitude())


static func _text(value) -> String:
	var text := "" if value == null else str(value)
	return "" if text == "<null>" or text == "null" else text


# koordinat dibulatkan (ketelitian sekitar 1 km) sebelum dikirim
func _ask_osm(latitude: float, longitude: float) -> void:
	var http := HTTPRequest.new()
	http.timeout = 20
	add_child(http)
	http.request_completed.connect(func(result, status, _headers, body):
		http.queue_free()
		var reply = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and status == 200 else null
		if not (reply is Dictionary and reply.get("address") is Dictionary and _set_osm(reply.address)):
			game.hint(UI.s("Nama daerah tidak ditemukan. Periksa internet.", "Could not name this place. Check your internet.")))
	http.request("https://nominatim.openstreetmap.org/reverse?format=jsonv2&zoom=10&addressdetails=1&accept-language=id&lat=%.2f&lon=%.2f" % [latitude, longitude], [] if OS.has_feature("web") else ["User-Agent: CaturMaster"])


func _set_osm(address: Dictionary) -> bool:
	var pick := func(keys: Array) -> String:
		for key in keys:
			if address.has(key):
				return str(address[key])
		return ""
	var city: String = pick.call(["county", "city", "town", "municipality", "village"])
	var province: String = pick.call(["state", "region", "province"])
	if province == "": # mis. Jakarta: kotanya sekaligus provinsinya
		province = city
	return _set_place(str(address.get("country_code", "")).to_upper(), province, city)


func _set_place(country: String, province: String, city: String) -> bool:
	if country.length() != 2 or (province == "" and city == ""):
		return false
	game.set_pref("negara", country)
	game.set_pref("provinsi", province)
	game.set_pref("kota", city)
	game.set_pref("kode_provinsi", null)
	_fill_chip()
	open(true)
	game.hint(UI.s("Lokasi terisi: ", "Location set: ") + _place())
	return true


# ---------- foto ----------

func _choose_photo() -> void:
	if OS.has_feature("web"):
		_web_photo()
		return
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		game.hint(UI.s("Pemilih foto tidak tersedia.", "No photo picker available."))
		return
	DisplayServer.file_dialog_show(UI.s("Pilih foto", "Choose a photo"), "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
		PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp;Images;image/*"]),
		func(ok: bool, paths: PackedStringArray, _filter: int):
			if ok and not paths.is_empty():
				use_photo.call_deferred(paths[0]))


# pemilih berkas milik browser; hasilnya dititipkan di window.caturFoto
func _web_photo() -> void:
	JavaScriptBridge.eval("window.caturFoto='';const i=document.createElement('input');i.type='file';i.accept='image/*';i.onchange=()=>{const r=new FileReader();r.onload=()=>window.caturFoto=r.result.split(',')[1];r.readAsDataURL(i.files[0]);};i.click();", true)
	for attempt in 240: # tunggu paling lama 2 menit
		await get_tree().create_timer(0.5).timeout
		var data := str(JavaScriptBridge.eval("window.caturFoto", true))
		if data != "":
			var file := FileAccess.open("user://pilih.bin", FileAccess.WRITE)
			file.store_buffer(Marshalls.base64_to_raw(data))
			file.close()
			use_photo("user://pilih.bin")
			return


func _web_locate() -> void:
	game.hint(UI.s("Mencari lokasi…", "Finding your location…"))
	JavaScriptBridge.eval("window.caturLokasi='';navigator.geolocation.getCurrentPosition(p=>window.caturLokasi=p.coords.latitude+','+p.coords.longitude,()=>window.caturLokasi='gagal',{timeout:15000});", true)
	for attempt in 40:
		await get_tree().create_timer(0.5).timeout
		var at := str(JavaScriptBridge.eval("window.caturLokasi", true))
		if at == "gagal":
			break
		if at != "":
			_ask_osm(float(at.get_slice(",", 0)), float(at.get_slice(",", 1)))
			return
	_no_location()


# dipotong persegi, diperkecil 256, dibuat bundar
func use_photo(path: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(path)
	var image := Image.new()
	var error := ERR_FILE_UNRECOGNIZED
	if bytes.size() > 12 and bytes.size() < 30_000_000:
		if bytes[0] == 0x89:
			error = image.load_png_from_buffer(bytes)
		elif bytes[0] == 0xFF:
			error = image.load_jpg_from_buffer(bytes)
		elif bytes.slice(8, 12).get_string_from_ascii() == "WEBP":
			error = image.load_webp_from_buffer(bytes)
	if error != OK:
		game.hint(UI.s("Foto tidak bisa dibuka. Pakai JPG atau PNG.", "Cannot open that photo. Use JPG or PNG."))
		return
	var side := mini(image.get_width(), image.get_height())
	image = image.get_region(Rect2i((image.get_width() - side) / 2, (image.get_height() - side) / 2, side, side))
	image.resize(256, 256, Image.INTERPOLATE_LANCZOS)
	image.convert(Image.FORMAT_RGBA8)
	for y in 256:
		for x in 256:
			var edge := Vector2(x - 127.5, y - 127.5).length()
			if edge > 127:
				image.set_pixel(x, y, Color.TRANSPARENT)
			elif edge > 119:
				image.set_pixel(x, y, UI.GOLD)
	image.save_png(PHOTO)
	game.set_pref("foto_kirim", true)
	_choose("avatar", -1)
	open(true)


func _rotate_photo() -> void:
	var image := Image.load_from_file(PHOTO)
	image.rotate_90(CLOCKWISE)
	image.save_png(PHOTO)
	game.set_pref("foto_kirim", true)
	_fill_chip()
	open(true)
