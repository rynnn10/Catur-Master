extends Node
# Alur permainan dan layar. Aturan ada di chess.gd, papan 3D di board.gd.

const REPETITION := 5
const PVP := 0
const CPU := 1
const ONLINE := 2
const Board := preload("res://board.gd")
const Sfx := preload("res://sfx.gd")
const Online := preload("res://online.gd")
const Update := preload("res://update.gd")
const Profile := preload("res://profile.gd")
const Friends := preload("res://friends.gd")
const Account := preload("res://account.gd")
const Setup := preload("res://setup.gd")
const Table := preload("res://table.gd")
const PAGE := Update.PAGE

var config := ConfigFile.new()
var config_path := "user://catur.cfg"
var stats: CanvasLayer
var sound: Node
var online: Node
var updater: Node
var profile: Node
var friends: Node
var account: Node
var setup: Node
var board: Node3D
var layer := CanvasLayer.new()
var root: Control
var menu: Control
var hud: Control
var popup: GamePopup
var continue_tile: Control
var tiles: Array = []
var status_panel: PanelContainer
var status: Label
var status_badge: Control
var captured: Widgets.Captured
var undo_button: Button
var chat_button: Button
var bubbles := [null, null] # balon pesan putih, hitam
var check_text: PanelContainer
var hint_panel: PanelContainer
var hint_label: Label
var hint_tween: Tween

# keadaan permainan: cukup daftar langkah, posisi dibangun ulang darinya
var moves: Array = []
var states: Array = []
var legal: Array = []
var over := false
var playing := false
var mode := PVP
var level := 2
var player := 1
var selected := -1
var generation := 0
var camera_step := 0
var online_color := 1
var opponent := ""
var watching := false # menonton mabar orang lain
var watchers: Array = [] # penonton room mabar: {n, c}
var play_bar: Control
var review_bar: Control
var result_button: Button
var watch_button: Button
var theme_button: Button
var room_look: Array = [0, 0] # [tema papan, tempat] milik room mabar
var tc := 0 # pilihan jam di Lan.CLOCKS; 0 = tanpa batas waktu
var clock := [0.0, 0.0] # sisa detik putih, hitam
var _finished := Callable() # memunculkan lagi popup hasil
var last_back := -10000
var threads: Array = []


func _fit_browser() -> void:
	var size := get_window().size
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP if size.x > size.y * 0.62 else Window.CONTENT_SCALE_ASPECT_EXPAND


func _ready() -> void:
	if OS.has_feature("web"):
		get_window().size_changed.connect(_fit_browser)
		_fit_browser()
	var seat := "" # "hp=1" dari SIMULASI-HP.bat: simpanan dan pemain terpisah
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("hp="):
			seat = arg.substr(3)
			config_path = "user://catur-hp%s.cfg" % seat
	get_window().title = "Catur Master" + (" - HP " + seat if seat else "")
	_load_prefs()
	if seat and pref("nama", "") == "":
		set_pref("nama", "HP " + seat)
	UI.english = pref("english", false)
	sound = Sfx.new()
	add_child(sound)
	sound.track(pref("lagu", 0))
	sound.levels(music_percent(), effect_percent())
	UI.click = sound.fx.bind("click")
	player = pref("color", 1)
	level = pref("tingkat", 2)
	board = Board.new()
	board.theme_index = pref("theme", 0) % Board.THEMES.size()
	board.square_tapped.connect(tap_square)
	add_child(board)
	board.table.touched.connect(_piece_sound)
	add_child(layer)
	online = Online.new()
	online.game = self
	add_child(online)
	updater = Update.new()
	updater.game = self
	add_child(updater)
	profile = Profile.new()
	profile.game = self
	add_child(profile)
	friends = Friends.new()
	friends.game = self
	setup = Setup.new()
	setup.game = self
	add_child(setup)
	add_child(friends)
	account = Account.new()
	account.game = self
	add_child(account)
	_build_ui()
	show_menu()
	_intro()
	_web_ready()
	stats = preload("res://stats.gd").new()
	stats.visible = pref("info", false)
	add_child(stats)
	stats.label.position.y = _safe_insets().x # di bawah poni layar
	if pref("seen", "") != Update.version(): # sekali setelah pasang/update
		set_pref("seen", Update.version())
		updater.history()
	updater.check()
	_sync_then_requests.call_deferred()


# data akun diambil dulu, supaya profil lama di perangkat ini tidak menimpa yang baru
func _sync_then_requests() -> void:
	if account.user() == "":
		friends.check_requests()
	else:
		account.sync(func(_error): friends.check_requests())


# web: tulisan "Menyiapkan grafis" dibuang sesudah shader selesai disiapkan, yaitu setelah frame pertama tergambar
func _web_ready() -> void:
	if not OS.has_feature("web"):
		return
	for i in 3:
		await get_tree().process_frame
	JavaScriptBridge.eval("document.getElementById('siap')?.remove()")


# animasi pembuka, lanjutan layar awal Android yang warnanya sama
func _intro() -> void:
	var top := CanvasLayer.new()
	top.layer = 5
	add_child(top)
	var intro := Widgets.Intro.new()
	intro.tree_exited.connect(top.queue_free)
	top.add_child(intro)


# ---------- simpanan ----------

func pref(key: String, fallback):
	return config.get_value("catur", key) if config.has_section_key("catur", key) else fallback


func set_pref(key: String, value) -> void:
	if value == null:
		if config.has_section_key("catur", key):
			config.erase_section_key("catur", key)
	else:
		config.set_value("catur", key, value)
	if account != null and not account.applying and key in Account.SYNCED:
		config.set_value("catur", "akun_t", int(Time.get_unix_time_from_system()))
	config.save(config_path)


func _load_prefs() -> void:
	config.load(config_path)
	if not config.has_section_key("catur", "diimpor"):
		_import_java_prefs()


# Pindahkan simpanan aplikasi versi lama (SharedPreferences) supaya skor dan permainan tidak hilang.
func _import_java_prefs() -> void:
	if not Engine.has_singleton("AndroidRuntime"):
		return
	# FileAccess Godot hanya boleh membaca files/, jadi berkasnya disalin dulu lewat Java.
	var JFile = JavaClassWrapper.wrap("java.io.File")
	var source = JFile.File(OS.get_user_data_dir().get_base_dir().path_join("shared_prefs/catur.xml"))
	if not source.exists():
		return
	var out = JavaClassWrapper.wrap("java.io.FileOutputStream").FileOutputStream(JFile.File(ProjectSettings.globalize_path("user://lama.xml")))
	JavaClassWrapper.wrap("java.nio.file.Files").copy(source.toPath(), out)
	out.close()
	var xml := XMLParser.new()
	if xml.open("user://lama.xml") != OK:
		return
	while xml.read() == OK:
		if xml.get_node_type() != XMLParser.NODE_ELEMENT or not xml.has_attribute("name"):
			continue
		var key := xml.get_named_attribute_value("name")
		match xml.get_node_name():
			"int":
				config.set_value("catur", key, int(xml.get_named_attribute_value("value")))
			"boolean":
				config.set_value("catur", key, xml.get_named_attribute_value("value") == "true")
			"string":
				var text := ""
				if not xml.is_empty() and xml.read() == OK and xml.get_node_type() == XMLParser.NODE_TEXT:
					text = xml.get_node_data().xml_unescape()
				config.set_value("catur", key, text)
	DirAccess.remove_absolute("user://lama.xml")
	set_pref("diimpor", true)
	print("simpanan versi lama dipindahkan: %d nilai" % config.get_section_keys("catur").size())


func player_id() -> String:
	var id: String = pref("pemain", "")
	if id == "":
		var hex := Crypto.new().generate_random_bytes(16).hex_encode()
		id = "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4), hex.substr(16, 4), hex.substr(20)]
		set_pref("pemain", id)
	return id


func share_text(text: String) -> void:
	updater.share_text(text)


# ---------- tampilan ----------

# Semua tampilan di atas papan; dibangun ulang saat bahasa diganti.
func _build_ui() -> void:
	if root:
		root.queue_free()
	tiles.clear()
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme := Theme.new()
	theme.default_font_size = 15
	root.theme = theme
	layer.add_child(root)
	menu = _build_menu()
	hud = _build_hud()

	check_text = UI.panel(_center_box(0.5), UI.box(Color("e11d48", 0.87), 100, Color.TRANSPARENT, 0, 16))
	UI.label(check_text, UI.s("SKAK!", "CHECK!"), 44, Color.WHITE, true).autowrap_mode = TextServer.AUTOWRAP_OFF
	check_text.visible = false
	hint_panel = UI.panel(_center_box(0.82), UI.box(Color("2b1b55", 0.95), 24, Color.TRANSPARENT, 0, 13))
	hint_panel.z_index = 5
	hint_label = UI.label(hint_panel, "", 15)
	hint_label.custom_minimum_size.x = 320
	hint_panel.visible = false


func _center_box(height: float) -> CenterContainer:
	var c := CenterContainer.new()
	c.anchor_right = 1
	c.anchor_top = height
	c.anchor_bottom = height
	c.offset_top = -50
	c.offset_bottom = 50
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.z_index = 5
	root.add_child(c)
	return c


func _margin(sides: int, top: int, bottom: int) -> VBoxContainer:
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inset := _safe_insets()
	m.add_theme_constant_override("margin_left", sides)
	m.add_theme_constant_override("margin_right", sides)
	m.add_theme_constant_override("margin_top", top + inset.x)
	m.add_theme_constant_override("margin_bottom", bottom + inset.y)
	root.add_child(m)
	return UI.column(m, 0)


# tinggi poni/bilah sistem (atas, bawah) dalam satuan tampilan
func _safe_insets() -> Vector2i:
	if OS.get_name() != "Android":
		return Vector2i.ZERO
	var screen := DisplayServer.screen_get_size()
	var safe := DisplayServer.get_display_safe_area()
	var scale := get_viewport().get_visible_rect().size.y / screen.y
	return Vector2i(int(safe.position.y * scale), int(maxi(0, screen.y - safe.end.y) * scale))


func _gap(parent: Node, height: float) -> void:
	var c := Control.new()
	c.custom_minimum_size.y = height
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if height == 0:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(c)


func _build_menu() -> Control:
	var l := _margin(14, 12, 10)
	profile.chip(l)
	_gap(l, 6)
	var title := Widgets.Title.new()
	title.material = UI.shine()
	l.add_child(title)
	tiles.append(title)
	var face := UI.box(Color("6d28d9", 0.95), 14, UI.GOLD, 2, 5)
	face.border_width_bottom = 6
	var ribbon := UI.panel(l, face)
	ribbon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var words := UI.row(ribbon, 8)
	words.add_child(Widgets.Coin.new(Chess.N, true, 24))
	var motto := UI.label(words, UI.s("Duel otak di papan 3D", "A battle of minds in 3D"), 14, Color.WHITE, true)
	motto.autowrap_mode = TextServer.AUTOWRAP_OFF
	words.add_child(Widgets.Coin.new(Chess.N, false, 24))
	tiles.append(ribbon)
	_gap(l, 0)

	continue_tile = _tile(l, "restart", UI.s("Lanjutkan", "Continue"), UI.s("Teruskan duel terakhir", "Resume your last duel"), UI.ORANGE, resume_game)
	_gap(l, 10)
	_hero(l, "online", UI.s("Mabar", "Play Together"), UI.s("Lewat internet", "Over the internet") if OS.has_feature("web") else UI.s("Lewat internet atau satu WiFi", "Internet or the same WiFi"), UI.SKY, func(): online.lobby())
	_gap(l, 10)
	var cards := UI.row(l, 8)
	_card(cards, "robot", UI.s("Komputer", "Computer"), UI.s("6 tingkat", "6 levels"), UI.PINK, choose_level)
	_card(cards, "users", UI.s("2 Pemain", "2 Players"), UI.s("Satu HP", "Same phone"), UI.BLUE, func(): setup.open(PVP))
	_card(cards, "trophy", UI.s("Skor", "Scores"), UI.s("Para juara", "Champions"), UI.AMBER, func(): online.leaderboard())
	_gap(l, 12)

	var dock := UI.panel(l, UI.box(Color("140c2e", 0.7), 28, Color("ffd67a", 0.4), 1, 8))
	var navs := UI.row(dock, 0)
	_nav(navs, "book", UI.s("Panduan", "Guide"), UI.TEAL, show_guide)
	_nav(navs, "palette", UI.s("Tema", "Themes"), UI.GREEN, show_themes)
	_nav(navs, "users", UI.s("Teman", "Friends"), UI.SKY, func(): friends.open())
	_nav(navs, "gear", UI.s("Setelan", "Settings"), UI.PURPLE, func(): show_settings())
	_nav(navs, "share", UI.s("Bagikan", "Share"), Color("c2410c"), func(): updater.share())
	if not OS.has_feature("play"): # aturan pembayaran Google Play
		_nav(navs, "heart", UI.s("Donasi", "Donate"), UI.PINK, func(): Donasi.popup(self))
	_gap(l, 6)
	UI.label(l, "© Riyan 2025  •  v" + Update.version(), 11, Color(1, 1, 1, 0.6))
	return l.get_parent()


func _tile(parent: Node, icon: String, title: String, sub: String, color: Color, action: Callable) -> Control:
	var p := UI.panel(parent, UI.box(color, 20, Color(1, 1, 1, 0.55), 2, 10))
	var h := UI.row(p, 9)
	UI.badge(h, icon, Color(0, 0, 0, 0.25), 46)
	var words := UI.column(h, 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.label(words, title, 15, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
	UI.label(words, sub, 11, Color(1, 1, 1, 0.9), false, HORIZONTAL_ALIGNMENT_LEFT)
	UI.pressable(p, action)
	tiles.append(p)
	return p


func _hero(parent: Node, icon: String, title: String, sub: String, color: Color, action: Callable) -> void:
	var p := UI.panel(parent, UI.box(color, 26, UI.GOLD, 2, 12))
	var h := UI.row(p, 14)
	var badge := UI.badge(h, icon, Color(0, 0, 0, 0.33), 60)
	badge.pivot_offset = Vector2(30, 30)
	var beat := badge.create_tween().set_loops()
	beat.tween_property(badge, "scale", Vector2(1.09, 1.09), 0.85)
	beat.tween_property(badge, "scale", Vector2.ONE, 0.85)
	var words := UI.column(h, 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	UI.label(words, title, 21, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
	UI.label(words, sub, 12, Color(1, 1, 1, 0.95), false, HORIZONTAL_ALIGNMENT_LEFT)
	var arrow := UI.badge(h, "play", UI.GOLD, 36)
	arrow.get_child(0).modulate = Color("3b2405")
	UI.pressable(p, action)
	tiles.append(p)


func _card(parent: Node, icon: String, title: String, sub: String, color: Color, action: Callable) -> void:
	var p := UI.panel(parent, UI.box(color.darkened(0.1), 22, Color(1, 1, 1, 0.47), 2, 8))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := UI.column(p, 4)
	UI.badge(v, icon, Color(0, 0, 0, 0.28), 50)
	UI.label(v, title, 14, Color.WHITE, true)
	UI.label(v, sub, 11, Color(1, 1, 1, 0.87))
	UI.pressable(p, action)
	tiles.append(p)


func _nav(parent: Node, icon: String, title: String, color: Color, action: Callable) -> void:
	var p := UI.panel(parent, StyleBoxEmpty.new())
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := UI.column(p, 4)
	UI.badge(v, icon, color, 46)
	UI.label(v, title, 11, Color("ede9fe"))
	UI.pressable(p, action)
	tiles.append(p)


func _build_hud() -> Control:
	var l := _margin(12, 14, 10)
	status_panel = UI.panel(l, UI.box(Color("b7791f", 0.93), 18, UI.GOLD, 2, 11))
	var h := UI.row(status_panel, 12)
	status_badge = UI.row(h, 0)
	status = UI.label(h, "", 18, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	watch_button = UI.button(h, "", UI.TEAL, watchers_popup)
	watch_button.icon = UI.icon("users")
	watch_button.expand_icon = true
	watch_button.add_theme_constant_override("icon_max_width", 20)
	watch_button.add_theme_font_size_override("font_size", 16)
	watch_button.custom_minimum_size = Vector2(70, 36)
	watch_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	watch_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	watch_button.visible = false
	_gap(l, 8)
	captured = Widgets.Captured.new()
	l.add_child(captured)
	_gap(l, 0)
	review_bar = UI.row(l, 8)
	result_button = _small(review_bar, UI.s("Hasil", "Result"), "flag", UI.GREEN, func():
		if _finished.is_valid():
			_finished.call())
	_small(review_bar, UI.s("Putar ulang", "Replay"), "play", UI.AMBER, func(): replay_popup())
	_small(review_bar, "Menu", "menu", UI.BLUE, show_game_menu)
	review_bar.visible = false
	var bar := UI.row(l, 8)
	play_bar = bar
	undo_button = _small(bar, UI.s("Urungkan", "Undo"), "undo", UI.ORANGE, undo)
	chat_button = _small(bar, UI.s("Pesan", "Chat"), "sparkle", UI.ORANGE, chat_popup)
	_small(bar, UI.s("Kamera", "Camera"), "camera", UI.PURPLE, next_camera)
	theme_button = _small(bar, UI.s("Tema", "Themes"), "palette", UI.GREEN, show_themes)
	_small(bar, "Menu", "menu", UI.BLUE, show_game_menu)
	return l.get_parent()


# tombol kecil dengan ikon di atas tulisan
func _small(parent: Node, text: String, icon: String, color: Color, action: Callable) -> Button:
	var b := UI.button(parent, text, color, action)
	b.icon = UI.icon(icon)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.add_theme_constant_override("icon_max_width", 26)
	b.add_theme_font_size_override("font_size", 11)
	b.custom_minimum_size.y = 66
	return b


func show_popup(next: GamePopup) -> void:
	dismiss()
	popup = next
	root.add_child(popup)


func dismiss() -> void:
	if is_instance_valid(popup):
		popup.close()
	popup = null


# pesan singkat di bawah layar
func hint(message: String) -> void:
	hint_label.text = message
	hint_panel.visible = true
	root.move_child(hint_panel.get_parent(), -1)
	if hint_tween:
		hint_tween.kill()
	hint_panel.modulate.a = 0
	hint_tween = hint_panel.create_tween()
	hint_tween.tween_property(hint_panel, "modulate:a", 1.0, 0.22)
	hint_tween.tween_interval(2.0)
	hint_tween.tween_callback(hint_panel.hide)


func show_menu(animate := true) -> void:
	if playing and mode != ONLINE and not over:
		save_game() # sisa waktu ikut tersimpan
	generation += 1
	dismiss()
	online.leave()
	playing = false
	board.menu = true
	board.table.set_names("", "")
	board.set_scenery(pref("suasana", 0))
	if board.theme_index != pref("theme", 0) % Board.THEMES.size():
		board.apply_theme(pref("theme", 0) % Board.THEMES.size())
	sound.ambience(0)
	board.table.set_players(setup.mine(), setup.rival())
	board.pieces = Chess.start().board
	board.selected = -1
	board.targets = []
	board.last_from = -1
	board.last_to = -1
	board.check = -1
	board.anim_time = 1
	board.anim_taken = 0
	board.dead = []
	board.ghost_time = 1.0
	board.refresh()
	menu.visible = true
	hud.visible = false
	check_text.visible = false
	continue_tile.visible = pref("moves", null) != null
	watching = false
	set_watchers([])
	sound.silence_clips()
	sound.music(true)
	if not animate:
		return
	await get_tree().process_frame
	for i in tiles.size():
		if is_instance_valid(tiles[i]):
			UI.pop_in(tiles[i], 0.05 + i * 0.06)


# ---------- pilihan lawan ----------

static func level_name(i: int) -> String:
	return UI.s(["Pemula", "Mudah", "Sedang", "Sulit", "Master", "Grandmaster"][i],
		["Beginner", "Easy", "Medium", "Hard", "Master", "Grandmaster"][i])


static func color_name(color: int) -> String:
	return UI.s("Putih", "White") if color == 1 else UI.s("Hitam", "Black")


func choose_level() -> void:
	var notes := [UI.s("Jalan sesukanya", "Plays at random"), UI.s("Masih sering lengah", "Often careless"),
		UI.s("Mulai berpikir", "Starts thinking"), UI.s("Jeli melihat peluang", "Spots chances"),
		UI.s("Tangguh, berpikir lebih lama", "Tough, thinks longer"), UI.s("Tidak mudah dijebak", "Hard to trap")]
	var colors := [UI.TEAL, UI.GREEN, UI.SKY, UI.ORANGE, UI.RED, UI.PURPLE]
	var icons := ["sparkle", "star", "flag", "swords", "trophy", "crown"]
	var p := GamePopup.new(UI.s("Lawan Komputer", "Versus Computer"), "robot", UI.PINK)
	var tile_count := tiles.size()
	for i in Chess.LEVELS:
		_tile(p.body, icons[i], level_name(i), notes[i], colors[i], func():
			level = i
			set_pref("tingkat", i)
			p.close()
			setup.open(CPU))
	tiles.resize(tile_count) # ubin popup tidak ikut animasi menu
	p.button(UI.s("Batal", "Cancel"), UI.GREY)
	show_popup(p)


func _set_side(color: int) -> void:
	player = color
	set_pref("color", color)


# permainan selesai: tombol bermain diganti, supaya tidak terlihat masih main
func _bars() -> void:
	play_bar.visible = not over
	review_bar.visible = over


# pratinjau 1-3 langkah terakhir di papan kecil; sesudah selesai hanya langkah penentu
func replay_popup(count := 1, instant := false) -> void:
	if moves.is_empty():
		return
	count = 1 if over else clampi(count, 1, mini(3, moves.size()))
	var first := moves.size() - count
	var flip := (online_color if mode == ONLINE else player) < 0
	var cell := func(sq: int) -> String:
		@warning_ignore("integer_division")
		var at := 63 - sq if flip else sq
		@warning_ignore("integer_division")
		return "%c%d" % [97 + at % 8, 8 - at / 8]
	var pieces := {}
	for sq in 64:
		if states[first].board[sq] != 0:
			pieces[cell.call(sq)] = states[first].board[sq]
	var steps: Array = []
	var lines: Array = []
	for i in range(first, moves.size()):
		var m: int = moves[i]
		var before: Chess = states[i]
		var from := Chess.from_of(m)
		var to := Chess.to_of(m)
		var taken := before.capture_square(m)
		var move: Array = [cell.call(from), cell.call(to), cell.call(taken) if taken >= 0 and taken != to else ""]
		if Chess.promo_of(m) != 0:
			move.append(Chess.promo_of(m))
		var step: Array = [move]
		if absi(before.board[from]) == Chess.K and absi(to - from) == 2:
			step.append([cell.call(from + 3 if to > from else from - 4), cell.call((from + to) >> 1)])
		steps.append(step)
		@warning_ignore("integer_division")
		lines.append("%s: %c%d %s %c%d" % [color_name(before.turn), 97 + from % 8, 8 - from / 8, UI.s("ke", "to"), 97 + to % 8, 8 - to / 8])
	var data := {"cols": 8, "rows": 8, "pieces": pieces, "steps": steps}
	var last: Chess = states.back()
	if over and last.result() == Chess.MATE:
		data["danger"] = cell.call(last.kings[0 if last.turn == 1 else 1])
		data["caption"] = UI.s("SKAKMAT!", "CHECKMATE!")
	var p := GamePopup.new(UI.s("Langkah Penentu", "Deciding Move") if over else UI.s("Putar Ulang", "Replay"), "book", UI.AMBER)
	p.instant = instant
	p.cancelable = not over
	if not over and moves.size() > 1:
		var choices: Array = []
		for i in mini(3, moves.size()):
			choices.append(UI.s("%d langkah", "%d moves") % (i + 1))
		_choices(p.body, "undo", UI.s("Langkah terakhir", "Last moves"), UI.ORANGE, choices, count - 1, 3, func(i): replay_popup(i + 1, true))
	p.body.add_child(Widgets.Demo.new(data))
	UI.label(p.body, "\n".join(PackedStringArray(lines)), 14, UI.TEXT)
	p.button(UI.s("Tutup", "Close"), UI.BLUE, func():
		if over and _finished.is_valid():
			_finished.call())
	show_popup(p)


func set_watchers(list: Array) -> void:
	if list.size() > watchers.size() and not watching:
		hint(UI.s("%s menonton permainanmu.", "%s is watching your game.") % str(list.back().get("n", "?")))
	watchers = list
	watch_button.visible = not list.is_empty()
	watch_button.text = str(list.size())


func watchers_popup() -> void:
	var p := GamePopup.new(UI.s("Penonton (%d)", "Watching (%d)") % watchers.size(), "users", UI.TEAL)
	for person in watchers:
		var code := str(person.get("c", ""))
		var me := watching and code != "" and code == str(pref("id_teman", ""))
		var box := UI.section(p.body, "", str(person.get("n", "?")) + (UI.s("  (kamu)", "  (you)") if me else ""), UI.TEAL)
		var photo := UI.row(box, 0)
		friends.face(photo, {}, 56)
		if code.length() != 8:
			continue
		# foto diambil dari server; tanpa internet avatar bawaan tetap tampil
		friends.sync("view", code, func(reply):
			var found = reply.get("profile")
			if found is Dictionary and is_instance_valid(photo):
				for child in photo.get_children():
					child.queue_free()
				friends.face(photo, found, 56))
		if not me:
			var b := UI.button(box, UI.s("Lihat profil", "View profile"), UI.SKY, func(): friends.visit(code))
			b.add_theme_font_size_override("font_size", 14)
			b.mouse_filter = Control.MOUSE_FILTER_PASS
	p.button(UI.s("Tutup", "Close"), UI.BLUE)
	show_popup(p)


func show_game_menu() -> void:
	var p := GamePopup.new(UI.s("Jeda Permainan", "Paused"), "menu", UI.BLUE).button(UI.s("Lanjut menonton", "Keep watching") if watching and mode == ONLINE else UI.s("Lanjut bermain", "Resume"), UI.GREEN)
	if not moves.is_empty():
		p.button(UI.s("Putar ulang langkah", "Replay moves"), UI.AMBER, func(): replay_popup())
	if mode != ONLINE:
		p.button(UI.s("Mulai ulang", "Restart"), UI.ORANGE, func(): new_game(mode))
		p.button(UI.s("Ganti warna", "Switch sides"), UI.PURPLE, swap_color)
	if mode == ONLINE and online.opponent_id.length() == 8 and not watching:
		p.button(UI.s("Profil lawan", "Opponent profile"), UI.SKY, func(): friends.visit(online.opponent_id))
	p.button(UI.s("Setelan", "Settings"), UI.PINK, func(): show_settings())
	p.button(UI.s("Cara bermain", "How to play"), UI.TEAL, show_guide)
	p.button(UI.s("Menyerah", "Resign") if mode == ONLINE and not over and not watching else UI.s("Menu utama", "Main menu"), UI.BLUE, leave_game)
	show_popup(p)


func leave_game() -> void:
	if mode != ONLINE or over or watching:
		show_menu()
		return
	show_popup(GamePopup.new(UI.s("Menyerah?", "Resign?"), "flag", UI.RED)
		.message(UI.s("Keluar sekarang dihitung kalah.", "Leaving now counts as a loss."))
		.button(UI.s("Lanjut bertarung", "Keep fighting"), UI.GREEN)
		.button(UI.s("Ya, menyerah", "Yes, resign"), UI.RED, show_menu))


func swap_color() -> void:
	var flip := func():
		_set_side(-player)
		new_game(mode)
	if moves.is_empty():
		flip.call()
		return
	show_popup(GamePopup.new(UI.s("Tukar Pasukan?", "Swap Armies?"), "swap", UI.PURPLE)
		.message(UI.s("Ganti warna akan memulai ulang permainan ini.", "Switching sides restarts this game."))
		.button(UI.s("Ya, tukar!", "Yes, swap!"), UI.PURPLE, flip)
		.button(UI.s("Batal", "Cancel"), UI.GREY))


# ---------- tema ----------

func theme_grid(parent: Node) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	parent.add_child(grid)
	var swatches: Array = []
	for i in Board.THEMES.size():
		var swatch := Widgets.Swatch.new(Board.THEMES[i], Board.theme_name(i))
		swatch.chosen = i == pref("theme", 0) % Board.THEMES.size()
		swatch.gui_input.connect(func(e):
			if e is InputEventMouseButton and not e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				sound.fx("promote")
				set_pref("theme", i)
				board.apply_theme(i)
				for other in swatches:
					other.chosen = other == swatch
				UI.pop_in(swatch))
		swatch.mouse_filter = Control.MOUSE_FILTER_PASS
		swatches.append(swatch)
		grid.add_child(swatch)


func show_themes() -> void:
	var p := GamePopup.new(UI.s("Pilih Tema", "Choose a Theme"), "palette", UI.GREEN)
	p.dim = 0.3 # papan di belakang tetap terlihat berganti warna
	theme_grid(p.body)
	setup.scenery(p.body, func(): _ambience())
	p.button(UI.s("Pakai tema ini", "Use this theme"), UI.GREEN)
	show_popup(p)


# ---------- setelan ----------

func music_percent() -> int:
	return pref("musik", 55 if pref("sound", true) else 0)


func effect_percent() -> int:
	return pref("efek", 100 if pref("sound", true) else 0)


static func _volume_label(text: String, percent: int) -> String:
	return text + "   " + (UI.s("mati", "off") if percent == 0 else "%d%%" % percent)


func _slider(parent: Node, icon: String, title: String, key: String, value: int, color: Color) -> void:
	var box := UI.section(parent, icon, _volume_label(title, value), color)
	var heading: Label = box.get_child(0).get_node("heading")
	var badge: PanelContainer = box.get_child(0).get_child(0)
	var picture: TextureRect = badge.get_child(0)
	var show_state := func(v: int): picture.texture = UI.icon(icon if v > 0 else icon + "_off")
	show_state.call(value)
	var bar := HSlider.new()
	bar.max_value = 100
	bar.value = value
	bar.custom_minimum_size.y = 34
	bar.value_changed.connect(func(v: float):
		heading.text = _volume_label(title, int(v))
		show_state.call(int(v))
		set_pref(key, int(v))
		sound.levels(music_percent(), effect_percent())
		sound.music(true)) # supaya perubahan langsung terdengar
	bar.drag_ended.connect(func(_changed):
		if key == "efek":
			sound.fx("promote"))
	box.add_child(bar)
	badge.mouse_filter = Control.MOUSE_FILTER_PASS
	UI.pressable(badge, func(): # ketuk ikon: mati / hidup lagi
		if bar.value > 0:
			set_pref(key + "_lalu", int(bar.value))
			bar.value = 0
		else:
			bar.value = pref(key + "_lalu", 70 if key == "musik" else 100)
		if key == "efek":
			sound.fx("promote"))


# deretan pilihan; yang aktif berwarna terang dan bertanda centang
func _choices(parent: Node, icon: String, title: String, color: Color, names: Array, current: int, per_row: int, chosen: Callable) -> void:
	var box := UI.section(parent, icon, title, color)
	var grid := GridContainer.new()
	grid.columns = per_row
	box.add_child(grid)
	var buttons: Array = []
	var mark := func(b: Button, on: bool):
		UI.style_button(b, color if on else UI.GREY)
	for i in names.size():
		var b := UI.button(grid, names[i], UI.GREY, func():
			for k in buttons.size():
				mark.call(buttons[k], k == i)
			chosen.call(i))
		b.add_theme_font_size_override("font_size", 13)
		buttons.append(b)
		mark.call(b, i == current)


func show_settings(instant := false) -> void:
	var p := GamePopup.new(UI.s("Setelan", "Settings"), "gear", UI.PURPLE)
	_choices(p.body, "globe", "Bahasa / Language", UI.SKY, ["Indonesia", "English"], 1 if UI.english else 0, 2, set_language)
	_choices(p.body, "music", UI.s("Lagu latar", "Background music"), UI.PINK,
		[UI.s("Klasik", "Classic"), UI.s("Tenang", "Calm"), "Arcade", "Zen", UI.s("Epik", "Epic")], pref("lagu", 0), 3, func(i):
			set_pref("lagu", i)
			sound.track(i)
			sound.music(true))
	_slider(p.body, "music", UI.s("Volume musik", "Music volume"), "musik", music_percent(), UI.PURPLE)
	_slider(p.body, "sound", UI.s("Efek suara", "Sound effects"), "efek", effect_percent(), UI.GREEN)
	var vibrate := CheckButton.new()
	vibrate.text = UI.s("Getar", "Vibration")
	vibrate.icon = UI.icon("vibrate")
	vibrate.expand_icon = true
	vibrate.add_theme_constant_override("icon_max_width", 26)
	vibrate.button_pressed = pref("getar", true)
	vibrate.toggled.connect(func(on):
		set_pref("getar", on)
		if on:
			buzz(60))
	p.body.add_child(vibrate)
	var info := CheckButton.new()
	info.text = UI.s("Info FPS, RAM, baterai, suhu", "FPS, RAM, battery, temperature")
	info.button_pressed = pref("info", false)
	info.toggled.connect(func(on):
		set_pref("info", on)
		stats.visible = on)
	p.body.add_child(info)
	UI.button(p.body, UI.s("Riwayat update", "Update history"), UI.SKY, func(): updater.history())
	p.button(UI.s("Selesai", "Done"), UI.GREEN)
	p.instant = instant
	show_popup(p)
	sound.music(true)


func set_language(index: int) -> void:
	if UI.english == (index == 1):
		return
	if playing and mode == ONLINE and not over:
		hint(UI.s("Ganti bahasa setelah mabar selesai.", "Change language after the online game."))
		return
	set_pref("english", index == 1)
	UI.english = index == 1
	# tampilan baru disusun tak terlihat di atas yang lama, lalu ditukar: tidak berkedip
	var old := root
	root = null
	popup = null
	_build_ui()
	var fresh := root
	fresh.modulate.a = 0
	if playing:
		open_game() # permainan lanjut dari daftar langkah
	else:
		show_menu(false)
	show_settings(true)
	for i in 2:
		await get_tree().process_frame
	if is_instance_valid(fresh):
		fresh.modulate.a = 1
	old.queue_free()


# ---------- panduan ----------

# contoh bergerak tiap bidak
const PIECE_DEMOS := {
	6: {"pieces": {"c3": 6}, "dots": ["b2", "b3", "b4", "c2", "c4", "d2", "d3", "d4"], "steps": [[["c3", "d4"]]]},
	5: {"pieces": {"b2": 5}, "dots": ["b3", "b4", "b5", "c2", "d2", "e2", "c3", "d4", "e5"], "steps": [[["b2", "e5"]], [["e5", "e1"]]]},
	4: {"pieces": {"b2": 4}, "dots": ["b3", "b4", "b5", "c2", "d2", "e2", "a2", "b1"], "steps": [[["b2", "b5"]], [["b5", "e5"]]]},
	3: {"pieces": {"b1": 3}, "dots": ["a2", "c2", "d3", "e4"], "steps": [[["b1", "e4"]], [["e4", "c2"]]]},
	2: {"pieces": {"c2": 2, "b3": 1, "c3": 1, "d3": 1}, "dots": ["a1", "a3", "b4", "d4", "e3", "e1"], "steps": [[["c2", "d4"]]]},
	1: {"pieces": {"b2": 1}, "dots": ["b3", "b4"], "steps": [[["b2", "b4"]], [["b4", "b5", "", 5]]]},
}


func _demo(parent: Node, data: Dictionary, note := "") -> void:
	if note != "":
		UI.label(parent, note, 13, Color.WHITE, false, HORIZONTAL_ALIGNMENT_LEFT)
	parent.add_child(Widgets.Demo.new(data))


func _piece_row(parent: Node, type: int, title: String, detail: String) -> void:
	var h := UI.row(parent, 10)
	h.add_child(Widgets.Coin.new(type, true, 42))
	var words := UI.column(h, 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.label(words, title, 15, Color.WHITE, true, HORIZONTAL_ALIGNMENT_LEFT)
	UI.label(words, detail, 13, Color("cfc8e8"), false, HORIZONTAL_ALIGNMENT_LEFT)
	_demo(parent, PIECE_DEMOS[type])


func show_guide() -> void:
	var p := GamePopup.new(UI.s("Cara Bermain", "How to Play"), "book", UI.TEAL)
	UI.section(p.body, "target", UI.s("Tujuan", "Goal"), UI.ORANGE, UI.s("Putih jalan dulu. Menang dengan SKAKMAT: raja lawan diserang dan tidak bisa lolos.",
		"White moves first. Win by CHECKMATE: the enemy king is attacked and cannot escape."))
	UI.section(p.body, "touch", UI.s("Kontrol", "Controls"), UI.SKY, UI.s("• Ketuk bidakmu, lalu titik hijau untuk jalan\n• Cincin merah berarti bisa dimakan\n• Geser untuk memutar papan, juga di halaman utama\n• Cubit untuk memperbesar\n• Tema: ganti tempat main",
		"• Tap your piece, then a green dot to move\n• A red ring means you can capture\n• Drag to rotate the board, on the home screen too\n• Pinch to zoom\n• Themes: change the venue"))
	var army := UI.section(p.body, "swords", UI.s("Pasukanmu", "Your army"), UI.GREEN)
	_piece_row(army, 6, UI.s("Raja", "King"), UI.s("1 kotak ke segala arah", "1 square any direction"))
	_piece_row(army, 5, UI.s("Menteri  •  9 poin", "Queen  •  9 pts"), UI.s("Lurus dan diagonal sejauh apa pun", "Straight and diagonal, any distance"))
	_piece_row(army, 4, UI.s("Benteng  •  5 poin", "Rook  •  5 pts"), UI.s("Lurus: maju, mundur, samping", "Straight lines"))
	_piece_row(army, 3, UI.s("Gajah  •  3 poin", "Bishop  •  3 pts"), UI.s("Diagonal saja", "Diagonals only"))
	_piece_row(army, 2, UI.s("Kuda  •  3 poin", "Knight  •  3 pts"), UI.s("Bentuk huruf L, bisa melompat", "L shape, can jump"))
	_piece_row(army, 1, UI.s("Pion  •  1 poin", "Pawn  •  1 pt"), UI.s("Maju 1 (2 dari awal), makan menyerong", "Forward 1 (2 from start), captures diagonally"))
	var eat := UI.section(p.body, "target", UI.s("Makan bidak", "Capturing"), UI.RED)
	_demo(eat, {"pieces": {"a2": 4, "d2": -2}, "dots": ["d2"], "steps": [[["a2", "d2"]]]},
		UI.s("Jalan ke petak lawan untuk memakannya.", "Move onto an enemy to capture it."))
	_demo(eat, {"pieces": {"b2": 1, "c3": -3}, "dots": ["c3"], "steps": [[["b2", "c3"]]]},
		UI.s("Pion makan menyerong, bukan lurus.", "Pawns capture diagonally, not straight."))
	var special := UI.section(p.body, "sparkle", UI.s("Jurus khusus", "Special moves"), UI.PURPLE)
	_demo(special, {"cols": 8, "rows": 3, "pieces": {"a1": 4, "e1": 6, "h1": 4}, "dots": ["g1"], "steps": [[["e1", "g1"], ["h1", "f1"]]]},
		UI.s("Rokade: raja geser 2 kotak ke arah benteng. Syarat: keduanya belum jalan, jalur kosong, raja tidak skak.",
			"Castling: king moves 2 toward a rook. Neither has moved, path empty, king not in check."))
	_demo(special, {"pieces": {"b3": 1, "c5": -1}, "steps": [[["c5", "c3"]], [["b3", "c4", "c3"]]]},
		UI.s("En passant: pion lawan yang baru maju 2 kotak ke sampingmu boleh dimakan menyerong, hanya giliran itu.",
			"En passant: a pawn that just advanced 2 beside yours can be captured diagonally, that turn only."))
	_demo(special, {"pieces": {"b4": 1}, "dots": ["b5"], "steps": [[["b4", "b5", "", 5]]], "caption": UI.s("PROMOSI!", "PROMOTION!")},
		UI.s("Promosi: pion di ujung papan berubah jadi bidak lain.", "Promotion: a pawn reaching the far side becomes another piece."))
	var king := UI.section(p.body, "crown", UI.s("Skak, skakmat, seri", "Check, mate, draw"), UI.AMBER)
	_demo(king, {"pieces": {"a5": -6, "d1": 4, "e1": 6}, "steps": [[["d1", "a1"]]], "danger": "a5", "caption": UI.s("SKAK!", "CHECK!")},
		UI.s("Skak: raja diserang dan wajib diselamatkan.", "Check: the king is attacked and must be saved."))
	_demo(king, {"pieces": {"b5": -6, "a4": -1, "b4": -1, "c4": -1, "e1": 4, "a1": 6}, "steps": [[["e1", "e5"]]], "danger": "b5", "caption": UI.s("SKAKMAT!", "CHECKMATE!")},
		UI.s("Skakmat: raja diserang dan tidak bisa lolos. Permainan selesai.", "Checkmate: no escape. The game is over."))
	_demo(king, {"pieces": {"a5": -6, "e3": 5, "d1": 6}, "steps": [[["e3", "b3"]]], "caption": UI.s("SERI: PAT", "STALEMATE")},
		UI.s("Pat: tidak diskak tetapi tidak punya langkah. Hasilnya seri.", "Stalemate: not in check but no legal move. A draw."))
	UI.section(p.body, "online", UI.s("Mabar & skor", "Online & score"), UI.BLUE, UI.s("• Buat room, lalu kirim kodenya ke teman\n• Satu WiFi: main tanpa internet, tanpa skor\n• Room penuh: bisa ikut menonton\n• Teman: kirim permintaan ke ID teman, berteman setelah diterima\n• Tombol Pesan: kirim emot dan ucapan ke lawan\n• Menang +30, seri +10, kalah +2\n• Menghilang 2 menit dianggap kalah",
		"• Create a room and send the code to a friend\n• Same WiFi: play without internet, no score\n• Room full: you can watch\n• Friends: send a request to an ID, friends once accepted\n• Chat button: send faces and messages\n• Win +30, draw +10, loss +2\n• Vanishing for 2 minutes forfeits"))
	UI.section(p.body, "handshake", UI.s("Seri", "Draws"), UI.GREY, UI.s("Pat, bidak tidak cukup, posisi terulang 3 kali, atau 50 langkah.", "Stalemate, insufficient material, threefold repetition, or 50 moves."))
	UI.section(p.body, "crown", UI.s("Tips juara", "Winning tips"), UI.PINK, UI.s("• Kuasai kotak tengah\n• Keluarkan kuda dan gajah lebih awal\n• Amankan raja dengan rokade",
		"• Control the centre\n• Develop knights and bishops early\n• Castle to protect your king"))
	p.button(UI.s("Siap bertanding!", "Ready to play!"), UI.GREEN)
	show_popup(p)


func next_camera() -> void:
	camera_step = (camera_step + 1) % 3
	board.reset_camera((player < 0) != (camera_step == 2))
	if camera_step == 1:
		board.top_view()


# ---------- alur permainan ----------

func current() -> Chess:
	return states.back()


# giliran bukan milik orang yang memegang HP
func waiting_turn() -> bool:
	if mode == ONLINE and watching:
		return true
	if mode == CPU:
		return current().turn != player
	return mode == ONLINE and current().turn != online_color


func new_game(new_mode: int) -> void:
	online.leave()
	mode = new_mode
	player = pref("color", 1)
	moves.clear()
	clock_set(pref("waktu", 0))
	open_game()
	sound.clip("gmmulai.mp3")


func resume_game() -> void:
	mode = pref("mode", CPU if pref("bot", false) else PVP)
	level = pref("tingkat", 2)
	player = pref("color", 1)
	moves.clear()
	var position := Chess.start()
	for text in str(pref("moves", "")).split(",", false):
		var m := int(text)
		if not position.legal(Chess.from_of(m)).has(m): # simpanan rusak: buang
			set_pref("moves", null)
			show_menu()
			return
		position.make(m)
		moves.append(m)
	var saved: Array = pref("jam", [0, 0.0, 0.0])
	clock_set(saved[0])
	if tc > 0:
		clock = [saved[1], saved[2]]
	open_game()


func open_game() -> void:
	generation += 1
	dismiss()
	states = [Chess.start()]
	for m in moves:
		states.append(current().after(m))
	playing = true
	over = false
	selected = -1
	legal = []
	camera_step = 0
	board.menu = false
	board.reset_camera(online_color < 0 if mode == ONLINE else player < 0)
	board.set_scenery(_venue())
	board.apply_theme(room_look[0] if mode == ONLINE else pref("theme", 0) % Board.THEMES.size())
	theme_button.visible = mode != ONLINE
	_seat()
	_ambience()
	undo_button.visible = mode != ONLINE
	chat_button.visible = mode == ONLINE and not watching
	_name_table()
	menu.visible = false
	hud.visible = true
	check_text.visible = false
	save_game()
	refresh(-1)
	sound.silence_clips()
	sound.music(true)
	think()


# ---------- mabar ----------

func open_online(color: int, rival: String) -> void:
	watching = false
	set_watchers([])
	mode = ONLINE
	online_color = color
	player = color
	opponent = rival
	moves.clear()
	open_game()
	sound.clip("gmmulai.mp3")
	hint(UI.s("Lawanmu: ", "Opponent: ") + rival + "  •  " + UI.s("kamu ", "you are ") + color_name(color))


func open_watch(white: String, black: String) -> void:
	set_watchers([])
	mode = ONLINE
	watching = true
	online_color = 1
	player = 1
	opponent = white + " vs " + black
	moves.clear()
	open_game()
	profile.add("nonton")
	hint(UI.s("Menonton: ", "Watching: ") + opponent)


# karakter tiap kursi menurut mode dan warna
func _seat() -> void:
	if mode == ONLINE:
		board.table.set_players(online.chars[0], online.chars[1])
	elif player > 0:
		board.table.set_players(setup.mine(), setup.rival())
	else:
		board.table.set_players(setup.rival(), setup.mine())


func _venue() -> int:
	return room_look[1] if mode == ONLINE else pref("suasana", 0)


func _ambience() -> void:
	sound.ambience(_venue() if playing else 0)


func _name_table() -> void:
	var mine: String = pref("nama", "")
	if mine == "":
		mine = UI.s("Kamu", "You")
	var names := [color_name(1), color_name(-1)]
	if mode == PVP:
		names = [UI.s("Pemain 1", "Player 1"), UI.s("Pemain 2", "Player 2")]
		if player < 0:
			names.reverse()
	elif mode == CPU:
		names = [mine, UI.s("Komputer ", "Computer ") + level_name(level)]
		if player < 0:
			names.reverse()
	elif mode == ONLINE and watching:
		names = Array(opponent.split(" vs "))
	elif mode == ONLINE:
		names = [mine, opponent]
		if online_color < 0:
			names.reverse()
	board.table.set_names(names[0], names[1] if names.size() > 1 else "")


# langkah lawan yang datang lewat Firebase, lebih dulu dari server
func fire_move(m: int) -> bool:
	if not playing or mode != ONLINE or over or not waiting_turn() or not current().legal(Chess.from_of(m)).has(m):
		return false
	apply_move(m)
	return true


# ---------- pesan & emot ----------

func chat_popup() -> void:
	var p := GamePopup.new(UI.s("Kirim Pesan", "Send a Message"), "sparkle", UI.ORANGE)
	p.dim = 0.3
	var faces := GridContainer.new()
	faces.columns = 6
	faces.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	faces.add_theme_constant_override("h_separation", 6)
	p.body.add_child(faces)
	for i in 6:
		var cell := UI.panel(faces, UI.box(Color(1, 1, 1, 0.14), 14, Color.TRANSPARENT, 0, 4))
		cell.add_child(Widgets.Face.new(i, 40))
		UI.pressable(cell, func():
			p.close()
			online.send_chat(i, ""))
	var grid := GridContainer.new()
	grid.columns = 2
	p.body.add_child(grid)
	for text in [UI.s("Semangat!", "Good luck!"), UI.s("Langkah bagus!", "Nice move!"), UI.s("Hati-hati, ya!", "Watch out!"),
			UI.s("Ayo, jalan!", "Your move!"), UI.s("Permainan seru!", "Great game!"), UI.s("Maaf ya", "Sorry")]:
		var b := UI.button(grid, text, UI.GREY, func():
			p.close()
			online.send_chat(-1, text))
		b.add_theme_font_size_override("font_size", 13)
	var field: LineEdit = online._field(UI.s("Tulis pesan…", "Type a message…"), "", 60)
	p.body.add_child(field)
	p.add_button(UI.s("Kirim", "Send"), UI.GREEN, func():
		p.close()
		online.send_chat(-1, field.text))
	p.button(UI.s("Tutup", "Close"), UI.GREY)
	show_popup(p)


# balon pesan di dekat pengirimnya: lawan di atas kepalanya, kamu di atas tombol
func show_chat(white: bool, emo: int, text: String) -> void:
	if not playing:
		return
	var side := 0 if white else 1
	if is_instance_valid(bubbles[side]):
		bubbles[side].queue_free()
	var bubble := UI.panel(root, UI.box(Color(1, 1, 1, 0.96), 18, UI.GOLD, 3, 10))
	bubbles[side] = bubble
	bubble.z_index = 4
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := UI.row(bubble, 8)
	if emo >= 0:
		row.add_child(Widgets.Face.new(emo, 46))
	if text != "":
		var words := UI.label(row, text, 16, Color("2b1b55"))
		words.custom_minimum_size.x = minf(230, UI.bold().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 6)
	await get_tree().process_frame
	if not is_instance_valid(bubble):
		return
	bubble.reset_size()
	var view := root.size
	var mine := white == (online_color > 0)
	var at := Vector2(view.x / 2, view.y - 190)
	if not mine:
		var camera := get_viewport().get_camera_3d()
		at = camera.unproject_position(board.table.head_point(white)) + Vector2(70, 0)
	bubble.position = (at - bubble.size / 2).clamp(Vector2(8, 180), view - bubble.size - Vector2(8, 90))
	UI.pop_in(bubble)
	sound.fx("chat")
	get_tree().create_timer(4.0).timeout.connect(func():
		if is_instance_valid(bubble):
			bubble.queue_free())


# samakan dengan daftar langkah di server
func sync_online(remote: Array) -> void:
	if not playing or mode != ONLINE:
		return
	if watching and moves.is_empty() and remote.size() > 1: # baru masuk: lompati yang sudah lewat
		moves = remote.slice(0, -1)
		open_game()
	var same := 0
	while same < moves.size() and same < remote.size() and moves[same] == remote[same]:
		same += 1
	if same < moves.size(): # langkah kita ditolak server: mundur
		moves.resize(same)
		open_game()
	for i in range(moves.size(), remote.size()):
		var m: int = remote[i]
		if not current().legal(Chess.from_of(m)).has(m):
			return
		apply_move(m)


# statistik untuk pencapaian; 2 pemain di satu HP tidak dihitung menang
func _record(winner: int, mate: bool) -> void:
	account.sync.call_deferred() # setelah semua pencapaian tercatat
	profile.add("main")
	var mine := online_color if mode == ONLINE else player
	if mode == ONLINE:
		profile.add("online")
	if mode == PVP or winner != mine:
		return
	profile.add("menang")
	if mode == ONLINE:
		profile.add("menang_online")
	elif level >= 3:
		profile.add("sulit")
		if level == 5:
			profile.add("gm")
	if mate and moves.size() <= 50:
		profile.add("kilat")


# winner: 1 putih, -1 hitam, 0 seri. Kalau papan sudah menampilkan akhir permainan, tidak diulang.
func finish_online(result: String, winner: int) -> void:
	if not playing or mode != ONLINE or over:
		return
	over = true
	refresh(-1)
	var won := winner == online_color
	var message := UI.s("Lawan menghilang terlalu lama.", "A player was away too long.") if result == "timeout" \
		else UI.s("Salah satu pemain menyerah.", "A player resigned.") if result == "resign" \
		else UI.s("Waktu habis.", "Time ran out.") if result == "flag" \
		else UI.s("Waktu habis, tetapi lawan tinggal raja: seri.", "Time ran out, but the rival has only a king: draw.") if result == "flagdraw" \
		else UI.s("Permainan selesai.", "Game over.")
	if winner != 0:
		message += "\n" + color_name(winner) + UI.s(" menang.", " wins.")
	if not watching:
		_record(winner, false)
	celebrate(UI.s("Hasil Seri", "Draw") if winner == 0 else color_name(winner) + UI.s(" Menang", " Wins") if watching else UI.s("Kamu Menang!", "You Win!") if won else UI.s("Kamu Kalah", "You Lose"), message, won, winner != 0)


func save_game() -> void:
	if mode == ONLINE:
		return # permainan lokal yang tersimpan tidak ditimpa
	if over:
		set_pref("moves", null)
	else:
		config.set_value("catur", "mode", mode)
		config.set_value("catur", "jam", [tc, clock[0], clock[1]])
		set_pref("moves", ",".join(moves.map(func(m): return str(m))))


# gambar ulang; animate = indeks langkah yang dianimasikan, atau -1
func refresh(animate: int) -> void:
	var now := current()
	_bars()
	board.pieces = now.board.duplicate()
	board.selected = selected
	board.targets = legal.map(func(m): return Chess.to_of(m))
	board.last_from = -1 if moves.is_empty() else Chess.from_of(moves.back())
	board.last_to = -1 if moves.is_empty() else Chess.to_of(moves.back())
	board.check = now.kings[0 if now.turn == 1 else 1] if now.in_check() else -1
	if animate >= 0:
		var before: Chess = states[animate]
		var m: int = moves[animate]
		var from := Chess.from_of(m)
		var to := Chess.to_of(m)
		board.anim_from = from
		board.anim_to = to
		board.taken_square = before.capture_square(m)
		board.anim_taken = before.board[board.taken_square] if board.taken_square >= 0 else 0
		var castled := absi(before.board[from]) == Chess.K and absi(to - from) == 2
		board.rook_from = (from + 3 if to > from else from - 4) if castled else -1
		@warning_ignore("integer_division")
		board.rook_to = (from + to) / 2 if castled else -1
		board.anim_time = 0.0
	board.dead = []
	for i in moves.size():
		var sq: int = states[i].capture_square(moves[i])
		if sq >= 0:
			board.dead.append(states[i].board[sq])
	board.ghost_time = 0.0 if animate >= 0 and board.anim_taken != 0 else 1.0
	board.refresh()
	if over:
		show_status(UI.s("Permainan selesai", "Game over"), "flag", now.turn)
	elif mode == CPU and waiting_turn():
		show_status(UI.s("Komputer berpikir…", "Computer is thinking…"), "robot", now.turn)
	elif mode == ONLINE:
		show_status(UI.s("Menonton: ", "Watching: ") + opponent if watching else UI.s("Menunggu ", "Waiting for ") + opponent if waiting_turn() else UI.s("Giliranmu!", "Your turn!"), "online", now.turn)
	else:
		show_status(UI.s("Giliran ", "Turn: ") + color_name(now.turn), "crown", now.turn)
	show_captured()


# papan status berganti warna sesuai giliran dan memantul saat teksnya berubah
func show_status(message: String, icon: String, turn: int) -> void:
	if status.text == message:
		return
	status.text = message
	status_panel.add_theme_stylebox_override("panel", UI.box(Color("b7791f", 0.93) if turn == 1 else Color("4c3fb0", 0.93), 18, UI.GOLD, 2, 11))
	for child in status_badge.get_children():
		child.queue_free()
	UI.badge(status_badge, icon, UI.AMBER if turn == 1 else UI.PURPLE, 34)
	UI.pop_in(status_panel)


# bunyi mengikuti tangan: angkat, taruh, dan bidak yang dimakan
func _piece_sound(what: String) -> void:
	var m: int = moves.back() if not moves.is_empty() else 0
	match what:
		"lift":
			sound.fx("lift")
		"placed":
			sound.fx("promote" if Chess.promo_of(m) != 0 else "move")
			if board.anim_taken != 0:
				sound.fx("capture")


func show_captured() -> void:
	var taken := [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0]] # [0] direbut putih, [1] direbut hitam
	var points := [0, 1, 3, 3, 5, 9, 0]
	var lead := 0
	for i in moves.size():
		var sq: int = states[i].capture_square(moves[i])
		if sq < 0:
			continue
		var p: int = states[i].board[sq]
		taken[0 if p < 0 else 1][absi(p)] += 1
		lead += (1 if p < 0 else -1) * points[absi(p)]
	captured.set_taken(taken[0], taken[1], lead)


func tap_square(square: int) -> void:
	if not playing or over or waiting_turn() or is_instance_valid(popup):
		return
	var matches: Array = legal.filter(func(m): return Chess.to_of(m) == square)
	if matches.size() > 1: # promosi
		var p := GamePopup.new(UI.s("Naik Pangkat!", "Promotion!"), "crown", UI.PURPLE).message(UI.s("Pionmu sampai di ujung. Jadi apa?", "Your pawn made it. Become what?"))
		var names := [UI.s("Menteri", "Queen"), UI.s("Benteng", "Rook"), UI.s("Gajah", "Bishop"), UI.s("Kuda", "Knight")]
		var colors := [UI.PINK, UI.BLUE, UI.GREEN, UI.ORANGE]
		for i in 4:
			var choice: int = matches[i]
			var line := UI.row(p.body, 8)
			line.add_child(Widgets.Coin.new(Chess.promo_of(choice), current().turn == 1, 42))
			UI.button(line, names[i], colors[i], func():
				p.close()
				commit(choice))
		show_popup(p)
		return
	if matches.size() == 1:
		commit(matches[0])
		return
	var own: bool = current().board[square] * current().turn > 0
	var again := square == selected
	if own and not again:
		sound.fx("select")
	elif selected >= 0 and not again:
		sound.fx("invalid")
	selected = square if own and not again else -1
	legal = Array(current().legal(selected)) if selected >= 0 else []
	refresh(-1)


# langkah dari pemegang HP
func commit(m: int) -> void:
	var report := mode == ONLINE
	var index := moves.size()
	apply_move(m)
	if report:
		online.send(index, m)


func apply_move(m: int) -> void:
	var before := current()
	var next := before.after(m)
	var taken := before.capture_square(m)
	var castled := absi(before.board[Chess.from_of(m)]) == Chess.K and absi(Chess.to_of(m) - Chess.from_of(m)) == 2
	var mine := mode == PVP or (mode == CPU and before.turn == player) or (mode == ONLINE and not watching and before.turn == online_color)
	if mine:
		if taken >= 0:
			profile.add("makan")
		if castled:
			profile.add("rokade")
		if Chess.promo_of(m) != 0:
			profile.add("promosi")
	if tc > 0 and not moves.is_empty():
		clock[0 if before.turn == 1 else 1] += online.Lan.CLOCKS[tc][1]
	moves.append(m)
	states.append(next)
	selected = -1
	legal = []
	var result := next.result()
	var key := next.key()
	var seen := states.filter(func(s): return s.key() == key).size()
	if result == Chess.PLAYING and seen >= 3:
		result = REPETITION
	over = result != Chess.PLAYING
	save_game()
	refresh(moves.size() - 1)

	var ticket := generation
	var land := Table.landing(Chess.from_of(m), Chess.to_of(m))
	get_tree().create_timer(land).timeout.connect(func():
		if ticket != generation:
			return
		if castled:
			sound.fx("move")
		if taken >= 0:
			board.celebrate(board.anim_to, 36)
			buzz(90)
		elif mine:
			buzz(35))
	if over:
		end_game(result)
	else:
		if next.in_check():
			get_tree().create_timer(land).timeout.connect(func():
				if ticket == generation:
					flash_check())
		think()


func buzz(ms: int) -> void:
	if pref("getar", true):
		Input.vibrate_handheld(ms)


func flash_check() -> void:
	sound.clip("skak.mp3")
	sound.fx("check")
	buzz(220)
	check_text.visible = true
	await get_tree().process_frame
	UI.pop_in(check_text)
	var ticket := generation
	await get_tree().create_timer(1.0).timeout
	if ticket == generation and is_instance_valid(check_text):
		check_text.visible = false


func end_game(result: int) -> void:
	var winner := -current().turn
	var mate := result == Chess.MATE
	var spectator := mode == ONLINE and watching
	var won := mate and not spectator and (mode == PVP or winner == player)
	if not spectator:
		_record(winner if mate else 0, mate)
	var title := UI.s("Hasil Seri", "Draw") if not mate else UI.s("Skakmat!", "Checkmate!") if mode == PVP or spectator \
		else UI.s("Selamat, kamu menang!", "You win!") if won else UI.s("Kamu kalah", "You lose")
	var message := color_name(winner) + UI.s(" memenangkan permainan.", " wins the game.") if mate \
		else UI.s("Pat: tidak ada langkah sah.", "Stalemate: no legal move.") if result == Chess.STALEMATE \
		else UI.s("Bidak tersisa tidak cukup untuk skakmat.", "Not enough pieces to checkmate.") if result == Chess.MATERIAL \
		else UI.s("Posisi yang sama terulang tiga kali.", "Same position three times.") if result == REPETITION \
		else UI.s("Aturan 50 langkah.", "50-move rule.")
	if mate:
		sound.clip("skakmat.mp3")
		sound.fx("mate")
	celebrate(title, message, won, mate)


func celebrate(title: String, message: String, won: bool, decided: bool) -> void:
	var ticket := generation
	await get_tree().create_timer(0.9).timeout
	if ticket != generation:
		return
	sound.music(false)
	sound.clip("seri.mp3" if not decided else "menang.wav" if won else "kalah.mp3")
	if not won and decided:
		sound.fx("lose")
	if won:
		sound.fx("win")
		sound.fx("applause")
		for i in 5:
			get_tree().create_timer(i * 0.28).timeout.connect(board.celebrate.bind(-1, 60))
	await get_tree().create_timer(1.5 if won else 0.2).timeout
	if ticket != generation:
		return
	@warning_ignore("integer_division")
	var full_moves := (moves.size() + 1) / 2
	_finished = func():
		var p := GamePopup.new(title, "handshake" if not decided else "trophy" if won else "flag", UI.AMBER if won else UI.RED if decided else UI.SKY) \
			.message(message + "\n" + str(full_moves) + UI.s(" langkah dimainkan.", " moves played."))
		p.cancelable = false
		if mode == ONLINE and not watching:
			p.button(UI.s("Lihat papan skor", "Leaderboard"), UI.GREEN, func():
				show_menu()
				online.leaderboard())
		elif mode != ONLINE:
			p.button(UI.s("Main lagi", "Play again"), UI.GREEN, func(): new_game(mode))
		if not moves.is_empty():
			p.button(UI.s("Lihat langkah penentu", "Show the deciding move"), UI.AMBER, func(): replay_popup())
		p.add_button(UI.s("Bagikan hasil", "Share result"), UI.PURPLE, func(): share_text("Catur Master: %s %s" % [title, message]))
		p.button(UI.s("Menu utama", "Main menu"), UI.BLUE, show_menu)
		show_popup(p)
	_finished.call()


func think() -> void:
	if over or mode != CPU or not waiting_turn():
		return
	var ticket := generation
	var pause := 0.4 if moves.is_empty() else Table.landing(Chess.from_of(moves.back()), Chess.to_of(moves.back())) + 0.4
	await get_tree().create_timer(pause).timeout # tunggu tanganmu selesai
	if ticket != generation:
		return
	var position := current().copy()
	var strength := level
	if OS.has_feature("web"): # tanpa thread: dicicil di antara bingkai
		var search := position.start_search(strength)
		var since := Time.get_ticks_msec()
		while not position.step_search(search):
			if Time.get_ticks_msec() - since > 30:
				await get_tree().process_frame
				if ticket != generation:
					return
				since = Time.get_ticks_msec()
		if not over and not search.picks.is_empty():
			apply_move(search.picks.pick_random())
		return
	var thread := Thread.new()
	threads.append(thread)
	thread.start(func():
		var m := position.best_move(strength)
		_thought.call_deferred(thread, ticket, m))


func _thought(thread: Thread, ticket: int, m: int) -> void:
	thread.wait_to_finish()
	threads.erase(thread)
	if ticket == generation and m >= 0 and not over:
		apply_move(m)


func undo() -> void:
	var index := moves.size() - 1 # lawan komputer: mundur sampai giliran pemain
	while index >= 0 and mode == CPU and states[index].turn != player:
		index -= 1
	if mode == ONLINE or over or index < 0:
		hint(UI.s("Tidak ada langkah untuk dibatalkan.", "Nothing to undo."))
		return
	moves.resize(index)
	var step := camera_step
	open_game()
	camera_step = step
	sound.fx("undo")


# ---------- jam catur ----------

func clock_set(index: int) -> void:
	tc = clampi(index, 0, online.Lan.CLOCKS.size() - 1)
	clock = [float(online.Lan.CLOCKS[tc][0]), float(online.Lan.CLOCKS[tc][0])]


func clock_choices(parent: Node) -> void:
	_choices(parent, "flag", UI.s("Waktu per pemain", "Time per player"), UI.ORANGE,
		[UI.s("Tanpa waktu", "No clock"), "3+2 Blitz", UI.s("10 menit", "10 minutes"), "15+10 Rapid", UI.s("30 menit", "30 minutes")],
		pref("waktu", 0), 2, func(i): set_pref("waktu", i))
	UI.label(parent, UI.s("15+10 = 15 menit per pemain, tambah 10 detik tiap langkah. Paling pas untuk santai maupun serius.",
		"15+10 = 15 minutes each, plus 10 seconds a move. Good for casual and serious games."), 12, UI.TEXT)


# Jam berjalan untuk pemain yang gilirannya, sesudah langkah pertama. Lawan komputer dan 2 pemain: berhenti saat popup terbuka.
func _process(delta: float) -> void:
	if captured == null:
		return
	var side := 0 if not playing or current().turn == 1 else 1
	if tc > 0 and playing and not over and not moves.is_empty() and not (mode != ONLINE and is_instance_valid(popup)):
		var before: float = clock[side]
		clock[side] = maxf(0.0, before - minf(delta, 0.5))
		if clock[side] < 10.0 and ceili(clock[side]) != ceili(before) and not waiting_turn():
			sound.fx("tick")
		if clock[side] == 0.0 and mode != ONLINE: # di mabar, server yang memutuskan
			_flag()
	var shown := ["", ""]
	if tc > 0:
		for i in 2:
			var left := ceili(clock[i])
			@warning_ignore("integer_division")
			shown[i] = "%d:%02d" % [left / 60, left % 60]
	if shown != captured.times or side != captured.turn:
		captured.times = shown
		captured.turn = side
		captured.low = [clock[0] < 10.0, clock[1] < 10.0]
		captured.queue_redraw()


# waktu habis: kalah, kecuali lawan tinggal raja saja (seri)
func _flag() -> void:
	over = true
	var winner := -current().turn
	var draw := Array(current().board).filter(func(v): return v * winner > 0).size() == 1
	save_game()
	refresh(-1)
	_record(0 if draw else winner, false)
	celebrate(UI.s("Hasil Seri", "Draw") if draw else UI.s("Waktu Habis!", "Time's Up!"),
		UI.s("Waktu habis, tetapi lawan tinggal raja: seri.", "Time ran out, but the rival has only a king: draw.") if draw
		else color_name(winner) + UI.s(" menang karena waktu lawan habis.", " wins on time."),
		not draw and (mode == PVP or winner == player), not draw)


# ---------- siklus hidup ----------

# Kembali dua kali (selang < 2 detik) memunculkan konfirmasi keluar.
func back() -> void:
	if is_instance_valid(popup) and popup.cancelable:
		dismiss()
		return
	var now := Time.get_ticks_msec()
	var twice := now - last_back < 2000
	last_back = now
	if playing and mode == ONLINE and not over and not watching:
		leave_game() # jangan menyerah tanpa sengaja
		return
	if twice and not playing:
		confirm_exit()
		return
	if playing:
		show_menu() # tekan pertama saat bermain: ke menu, permainan tersimpan
	hint(UI.s("Tekan sekali lagi untuk keluar", "Press back again to exit"))


func confirm_exit() -> void:
	hint_panel.hide()
	show_popup(GamePopup.new(UI.s("Mau Keluar?", "Leaving?"), "exit", UI.RED)
		.message(UI.s("Papan catur akan merindukanmu.\nPermainan yang belum selesai tetap tersimpan.", "The board will miss you.\nUnfinished games stay saved."))
		.button(UI.s("Lanjut main", "Keep playing"), UI.GREEN)
		.button(UI.s("Ya, keluar", "Yes, exit"), UI.RED, func(): get_tree().quit()))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		back()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and account != null and popup == null:
		account.sync()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		online.pause(true)
		sound.music(false)
		sound.silence_clips()
		sound.ambience(0)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		online.pause(false)
		_ambience()
		if not playing or not over:
			sound.music(true)
		updater.check() # begitu aplikasi dibuka, tawarkan versi baru
	elif what == NOTIFICATION_PREDELETE:
		for t in threads:
			t.wait_to_finish()
