extends CanvasLayer
# Info performa di pojok kiri atas: fps, RAM, baterai, suhu. Yang tidak bisa dibaca di perangkat itu tidak ditampilkan.

var label := Label.new()
var _wait := 0.0
var _android = null # [activity, filter, Debug]


func _ready() -> void:
	layer = 20
	label.position = Vector2(8, 0)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	add_child(label)
	if Engine.has_singleton("AndroidRuntime"):
		var filter = JavaClassWrapper.wrap("android.content.IntentFilter").IntentFilter("android.intent.action.BATTERY_CHANGED")
		_android = [Engine.get_singleton("AndroidRuntime").getActivity(), filter, JavaClassWrapper.wrap("android.os.Debug")]


func _process(delta: float) -> void:
	_wait -= delta
	if visible and _wait <= 0:
		_wait = 1.0
		label.text = text()


func text() -> String:
	var ram := OS.get_static_memory_usage() / 1048576.0 # hanya terisi di build debug
	var battery := -1
	var heat := 0.0
	if _android != null:
		ram = _android[2].getPss() / 1024.0
		var intent = _android[0].registerReceiver(null, _android[1])
		if intent != null:
			battery = intent.getIntExtra("level", -1)
			heat = intent.getIntExtra("temperature", 0) / 10.0
	elif OS.has_feature("web"): # window.mem dan window.bat diisi head_include di export_presets.cfg
		var web = JSON.parse_string(str(JavaScriptBridge.eval(
			"JSON.stringify([window.mem?window.mem.buffer.byteLength/1048576:0,window.bat?Math.round(window.bat.level*100):-1])")))
		if web is Array:
			ram = web[0]
			battery = web[1]
	return line(Engine.get_frames_per_second(), ram, battery, heat)


static func line(fps: float, ram: float, battery: int, heat: float) -> String:
	var parts := ["FPS %d" % fps]
	if ram > 0:
		parts.append("RAM %d MB" % ram)
	if battery >= 0:
		parts.append(("Battery %d%%" if UI.english else "Baterai %d%%") % battery)
	if heat > 0:
		parts.append("%.1f°C" % heat)
	return "  •  ".join(parts)
