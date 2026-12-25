extends Node
# Bagikan APK, riwayat versi, dan update lewat GitHub Releases (repo publik, tanpa token).

const REPO := "rynnn10/Catur-Master"
const DOWNLOADS := "https://github.com/%s/releases/download/" % REPO
const PAGE := "https://github.com/%s/releases/latest" % REPO
const WEB_PAGE := "https://rynnn10.github.io/Catur-Master/"
const STORE := "https://play.google.com/store/apps/details?id=com.riyan.caturmaster"
const APK_MIME := "application/vnd.android.package-archive"
const FILE := "user://update/CaturMaster.apk"

var game # main.gd
var _http: HTTPRequest # unduhan yang sedang jalan
var _bar: ProgressBar
var _popup: GamePopup
var _last_check := -60000
var _busy := false


static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


static func newer(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in maxi(x.size(), y.size()):
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return p > q
	return false


# ".../releases/tag/v2.2.9" -> "2.2.9"
static func tag_from(location: String) -> String:
	var at := location.find("/releases/tag/v")
	return "" if at < 0 else location.substr(at + 15)


# ---------- riwayat ----------

# "## 2.2.9 (2026-12-12)\n• ..." per versi -> [[versi, tanggal, isi]]
static func entries(text: String) -> Array:
	var out: Array = []
	for block in ("\n" + text.replace("\r", "")).split("\n## ", false):
		var lines := block.strip_edges().split("\n", true, 1)
		if lines.is_empty() or lines[0] == "":
			continue
		var head := lines[0].split(" (")
		out.append([head[0], head[1].trim_suffix(")") if head.size() > 1 else "", lines[1].strip_edges() if lines.size() > 1 else ""])
	return out


# Hanya versi yang lebih baru dari yang terpasang: yang dilewati pun ikut tampil.
static func missed(text: String, current: String) -> Array:
	return entries(text).filter(func(e): return newer(e[0], current))


static func _entry_title(e: Array) -> String:
	return UI.s("Versi ", "Version ") + e[0] + ("  •  " + UI.date(e[1]) if e[1] != "" else "")

func history() -> void:
	var popup := GamePopup.new(UI.s("Jejak Pembaruan", "Update History"), "update", UI.SKY).message(UI.s("Versi terpasang: v", "Installed version: v") + version())
	var colors := [UI.ORANGE, UI.SKY, UI.PURPLE, UI.GREEN, UI.PINK]
	var i := 0
	for e in entries(FileAccess.get_file_as_string("res://data/riwayat.txt")):
		UI.section(popup.body, "check" if e[0] == version() else "rocket" if i == 0 else "box", _entry_title(e), colors[i % colors.size()], e[2])
		i += 1
	popup.button(UI.s("Tutup", "Close"), UI.GREY)
	game.show_popup(popup)


# ---------- bagikan ----------

func share() -> void:
	if OS.has_feature("play"):
		share_text(UI.s("Main Catur Master 3D! ", "Play Catur Master 3D! ") + STORE + UI.s("\nAtau di browser: ", "\nOr in the browser: ") + WEB_PAGE)
		return
	if OS.has_feature("web"):
		share_text(UI.s("Main Catur Master 3D! Buka: ", "Play Catur Master 3D! Open: ") + WEB_PAGE + UI.s("\nAplikasi Android: ", "\nAndroid app: ") + PAGE)
		return
	game.show_popup(GamePopup.new(UI.s("Ajak Temanmu!", "Invite Friends!"), "share", UI.GREEN)
		.message(UI.s("Sebarkan Catur Master dan cari lawan tangguh.", "Spread Catur Master and find worthy rivals."))
		.button(UI.s("Kirim file APK", "Send APK file"), UI.GREEN, _share_apk)
		.button(UI.s("Bagikan tautan unduhan", "Share download link"), UI.SKY,
			func(): share_text(UI.s("Main Catur Master 3D! Unduh di sini: ", "Play Catur Master 3D! Download: ") + PAGE))
		.button(UI.s("Batal", "Cancel"), UI.GREY))


static func _activity():
	if not Engine.has_singleton("AndroidRuntime"):
		return null
	return Engine.get_singleton("AndroidRuntime").getActivity()


static func _java_error() -> String:
	var e = JavaClassWrapper.get_exception()
	return "" if e == null else str(e.toString())


static func _uri(activity, user_path: String):
	var JFile = JavaClassWrapper.wrap("java.io.File")
	var Provider = JavaClassWrapper.wrap("androidx.core.content.FileProvider")
	return Provider.getUriForFile(activity, activity.getPackageName() + ".fileprovider", JFile.File(ProjectSettings.globalize_path(user_path)))


# Lembar "Bagikan" Android; di PC disalin saja.
func share_text(text: String) -> void:
	var activity = _activity()
	if activity != null:
		var builder = JavaClassWrapper.wrap("androidx.core.app.ShareCompat$IntentBuilder").from(activity)
		builder.setType("text/plain")
		builder.setText(text)
		builder.setChooserTitle(UI.s("Bagikan", "Share"))
		builder.startChooser()
		if _java_error() == "":
			return
	DisplayServer.clipboard_set(text)
	game.hint(UI.s("Disalin. Tempel di chat.", "Copied. Paste it into a chat."))


# APK terpasang bernama base.apk, jadi disalin dulu dengan nama yang jelas.
func _share_apk() -> void:
	var activity = _activity()
	if activity == null:
		game.hint(UI.s("Kirim APK hanya bisa di HP.", "Sending the APK only works on a phone."))
		return
	DirAccess.make_dir_recursive_absolute("user://bagikan")
	for old in DirAccess.get_files_at("user://bagikan"):
		DirAccess.remove_absolute("user://bagikan/" + old)
	var copy := "user://bagikan/CaturMaster-v%s.apk" % version()
	var JFile = JavaClassWrapper.wrap("java.io.File")
	var Files = JavaClassWrapper.wrap("java.nio.file.Files")
	var Output = JavaClassWrapper.wrap("java.io.FileOutputStream")
	var out = Output.FileOutputStream(JFile.File(ProjectSettings.globalize_path(copy)))
	Files.copy(JFile.File(str(activity.getPackageCodePath())).toPath(), out)
	var failed := _java_error()
	out.close()
	if failed == "":
		var builder = JavaClassWrapper.wrap("androidx.core.app.ShareCompat$IntentBuilder").from(activity)
		builder.setType(APK_MIME)
		builder.addStream(_uri(activity, copy))
		builder.setText(UI.s("Catur Master 3D. Versi terbaru: ", "Catur Master 3D. Latest version: ") + PAGE)
		builder.setChooserTitle(UI.s("Bagikan Catur Master", "Share Catur Master"))
		builder.startChooser()
		failed = _java_error()
	if failed != "":
		game.hint(UI.s("Gagal menyiapkan APK: ", "Could not prepare APK: ") + failed.left(100))


# ---------- update ----------

func _request(redirects: int, done: Callable) -> HTTPRequest:
	var http := HTTPRequest.new()
	http.max_redirects = redirects
	add_child(http)
	http.request_completed.connect(func(result, code, headers, body):
		http.queue_free()
		done.call(result, code, headers, body))
	return http


# Tiap aplikasi dibuka; popup hanya muncul bila ada versi baru. Gagal atau offline: diam.
# Memakai alamat web rilis, bukan api.github.com (API dibatasi per IP lalu menjawab 403).
func check() -> void:
	if OS.has_feature("play") or _activity() == null or _busy or is_instance_valid(_popup) or Time.get_ticks_msec() - _last_check < 60000:
		return
	_last_check = Time.get_ticks_msec()
	_busy = true
	var http := _request(0, func(_result, code, headers: PackedStringArray, _body):
		_busy = false
		var tag := ""
		for h in headers:
			if h.to_lower().begins_with("location:"):
				tag = tag_from(h.substr(9).strip_edges())
		if code / 100 != 3:
			_last_check = -60000 # coba lagi saat dibuka berikutnya
		if tag != "" and newer(tag, version()):
			_notes(tag))
	http.timeout = 15
	http.request(PAGE, ["User-Agent: CaturMaster"])


# riwayat.txt berisi semua versi; rilis lama hanya punya catatan.txt (versi terakhir saja)
func _notes(tag: String, file := "riwayat.txt") -> void:
	var http := _request(8, func(_result, code, _headers, body):
		var text: String = body.get_string_from_utf8().strip_edges() if code == 200 else ""
		if file == "catatan.txt":
			_offer(tag, [[tag, "", "• " + text]])
		elif missed(text, version()).is_empty():
			_notes(tag, "catatan.txt")
		else:
			_offer(tag, missed(text, version())))
	http.timeout = 15
	http.request(DOWNLOADS + "v" + tag + "/" + file, ["User-Agent: CaturMaster"])


func _offer(tag: String, list: Array) -> void:
	_popup = GamePopup.new(UI.s("Versi Baru!", "New Version!"), "update", UI.GREEN).message("v%s  ➜  v%s" % [version(), tag])
	for e in list:
		UI.section(_popup.body, "gift", _entry_title(e), UI.GREEN, e[2])
	_bar = ProgressBar.new()
	_bar.custom_minimum_size.y = 22
	_bar.visible = false
	_popup.body.add_child(_bar)
	_popup.message(UI.s("Data tetap ada. Jangan uninstall.", "Your data is kept. Do not uninstall."))
	_popup.cancelable = false
	var popup := _popup
	var ready_file := [false]
	var go: Array = [null, null]
	go[0] = popup.add_button(UI.s("Update sekarang", "Update now"), UI.GREEN, func():
		if ready_file[0]:
			_install()
			return
		go[0].disabled = true
		go[1].disabled = true
		go[0].text = UI.s("Mengunduh…", "Downloading…")
		_bar.visible = true
		_download(tag, func(error: String):
			go[0].disabled = false
			go[1].disabled = false
			if error != "":
				go[0].text = UI.s("Coba lagi", "Try again")
				game.hint(UI.s("Unduhan gagal: ", "Download failed: ") + error)
			else:
				ready_file[0] = true
				go[0].text = UI.s("Pasang", "Install")
				_install()))
	go[1] = popup.add_button(UI.s("Nanti saja", "Later"), UI.GREY, popup.close)
	game.show_popup(popup)


func _download(tag: String, done: Callable) -> void:
	DirAccess.make_dir_recursive_absolute("user://update")
	_http = _request(8, func(result, code, _headers, _body):
		var expected := _http.get_body_size()
		var got := _http.get_downloaded_bytes()
		_http = null
		if result != HTTPRequest.RESULT_SUCCESS or code != 200 or (expected > 0 and got != expected):
			DirAccess.remove_absolute(FILE)
			done.call(UI.s("unduhan terputus", "download interrupted"))
		else:
			done.call(""))
	_http.download_file = FILE
	if _http.request("%sv%s/CaturMaster-v%s.apk" % [DOWNLOADS, tag, tag], ["User-Agent: CaturMaster"]) != OK:
		done.call(UI.s("tidak bisa memulai", "could not start"))


func _process(_delta: float) -> void:
	if _http and is_instance_valid(_bar) and _http.get_body_size() > 0:
		_bar.value = 100.0 * _http.get_downloaded_bytes() / _http.get_body_size()


# Android memeriksa tanda tangan: APK dengan kunci berbeda ditolak.
func _install() -> void:
	var activity = _activity()
	var Intent = JavaClassWrapper.wrap("android.content.Intent")
	var intent = Intent.Intent()
	if not activity.getPackageManager().canRequestPackageInstalls():
		var Uri = JavaClassWrapper.wrap("android.net.Uri")
		intent.setAction("android.settings.MANAGE_UNKNOWN_APP_SOURCES")
		intent.setData(Uri.parse("package:" + activity.getPackageName()))
		game.hint(UI.s("Aktifkan \"Izinkan dari sumber ini\", kembali, lalu tekan Pasang.", "Enable \"Allow from this source\", come back, then tap Install."))
	else:
		intent.setAction("android.intent.action.VIEW")
		intent.setDataAndType(_uri(activity, FILE), APK_MIME)
		intent.addFlags(1 | 0x10000000) # izin baca URI, task baru
	activity.startActivity(intent)
	var error := _java_error()
	if error != "":
		game.hint(UI.s("Gagal membuka pemasang: ", "Could not open installer: ") + error.left(100))
