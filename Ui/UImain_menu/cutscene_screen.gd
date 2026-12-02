class_name CutsceneScreen
extends CanvasLayer

# Cutscene gambar + subtitle (tanpa dubbing).
# Dipanggil dari main_menu.gd setelah layar loading selesai.

signal covered    # layar sudah gelap penuh (loading screen tertutup, aman memasang dunia game)
signal finished   # cutscene selesai, game lanjut
signal _advance

# Folder tempat gambar cutscene. Nama file di SCENES cukup nama filenya saja.
const DIR := "res://Ui/Cutscene/"
# Opsional: font untuk subtitle. Kosong = font default.
const FONT_PATH := ""

const TYPE_SPEED := 0.05      # detik per huruf (kecil = cepat)
const IMAGE_FADE := 0.8       # durasi pergantian gambar
const BG_COLOR := Color(0.055, 0.05, 0.055)

# =====================================================
# ISI CUTSCENE DI SINI
# Satu baris { ... } = satu "klik". Gambar yang sama boleh dipakai
# berkali-kali untuk beberapa baris teks (gambarnya tidak diulang fade).
#
#   "image": nama file gambar di folder DIR
#   "text" : teks subtitle (boleh kosong "")
#   "who"  : (opsional) nama pembicara, tampil kecil di atas teks
#   "sfx"  : (opsional) path suara sekali putar, mis. "res://Audio/pesan.ogg"
# =====================================================
const SCENES := [
	{"image": "tgs.png", "text": "Hari Senin akan ada Ujian Matematika"},
	{"image": "tgs2.png", "text": "Namun Sinta Lupa Membawa buku Matematikanya yang ketinggalan di Lantai 3"},
	{"image": "tgs2.png", "text": "Sinta pun pergi ke sekolah untuk mengambil bukunya"},
	{"image": "tgs3.png", "text": "Sinta:hadeeh.. segala ketinggalan buku matematika aku "},
	{"image": "tgs3.png", "text": "Sinta:si Budi juga Baru ngasih tau lagi kalo buku aku ketinggalan"},
	{"image": "tgs4.png", "text": "Sinta:Semoga aja bukunya gak Hilang"},
	{"image": "tgs4.png", "text": "Sinta:habis ngambil buku aku ingin segera belajar ahh... biar nilai aku gak jeblok lagi"},
]

var _bg: ColorRect
var _stage: Control
var _back: TextureRect
var _front: TextureRect
var _sub: VBoxContainer
var _who: Label
var _text: Label
var _can_accept := false
var _current_image := ""


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	_build_ui()
	_run()


func _input(event: InputEvent) -> void:
	if not _can_accept:
		return
	var pressed := false
	if event is InputEventKey and event.pressed and not event.echo:
		pressed = true
	elif event is InputEventMouseButton and event.pressed:
		pressed = true
	elif event is InputEventJoypadButton and event.pressed:
		pressed = true
	if pressed:
		get_viewport().set_input_as_handled()
		_advance.emit()


func _run() -> void:
	# Latar memudar masuk menutup layar loading
	await _fade(_bg, 1.0, 0.6)
	covered.emit()

	for entry in SCENES:
		await _play_entry(entry)

	# Akhir: gambar memudar, game lanjut, latar memudar
	_can_accept = false
	await _fade(_stage, 0.0, 0.8)
	get_tree().paused = false
	await _fade(_bg, 0.0, 0.8)
	finished.emit()
	queue_free()


func _play_entry(e: Dictionary) -> void:
	var file: String = e.get("image", "")
	var text: String = e.get("text", "")
	var who: String = e.get("who", "")
	var sfx: String = e.get("sfx", "")

	_can_accept = false

	# Subtitle sebelumnya memudar dulu
	if _sub.modulate.a > 0.01:
		await _fade(_sub, 0.0, 0.2)

	if file != "" and file != _current_image:
		await _change_image(file)

	if sfx != "":
		_play_sfx(sfx)

	_who.text = who
	_who.visible = who != ""
	_text.text = text
	_text.visible_ratio = 0.0
	create_tween().tween_property(_sub, "modulate:a", 1.0, 0.2)

	# Efek mengetik
	var type_tween := create_tween()
	type_tween.tween_property(_text, "visible_ratio", 1.0, maxf(text.length() * TYPE_SPEED, 0.01))
	_can_accept = true

	# Klik pertama saat masih mengetik = tampilkan semua teks.
	# Klik berikutnya = lanjut.
	while true:
		await _advance
		if type_tween.is_running():
			type_tween.kill()
			_text.visible_ratio = 1.0
		else:
			break


func _change_image(file: String) -> void:
	_current_image = file
	var path := DIR + file
	if not ResourceLoader.exists(path):
		push_error("Gambar cutscene tidak ditemukan: " + path)
		return
	var tex := load(path) as Texture2D
	_front.texture = tex
	_front.modulate.a = 0.0
	await _fade(_front, 1.0, IMAGE_FADE)
	_back.texture = tex
	_front.modulate.a = 0.0


func _play_sfx(path: String) -> void:
	if not ResourceLoader.exists(path):
		push_error("SFX cutscene tidak ditemukan: " + path)
		return
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	if AudioServer.get_bus_index("SFX") != -1:
		p.bus = "SFX"
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func _fade(node: CanvasItem, to: float, t: float) -> void:
	var tw := create_tween()
	tw.tween_property(node, "modulate:a", to, t)
	await tw.finished


# --- UI ---

func _make_image_rect() -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return r


func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	# Latar mulai transparan lalu memudar masuk (menutup layar loading)
	_bg = ColorRect.new()
	_bg.color = BG_COLOR
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.modulate.a = 0.0
	root.add_child(_bg)

	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_stage)

	_back = _make_image_rect()
	_stage.add_child(_back)
	_front = _make_image_rect()
	_front.modulate.a = 0.0
	_stage.add_child(_front)

	# Gradasi gelap di bawah supaya subtitle selalu terbaca
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.88)])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0, 0)
	gtex.fill_to = Vector2(0, 1)
	gtex.width = 8
	gtex.height = 256
	var shade := TextureRect.new()
	shade.texture = gtex
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	shade.offset_top = -320
	shade.offset_bottom = 0
	_stage.add_child(shade)

	var font: Font = null
	if FONT_PATH != "" and ResourceLoader.exists(FONT_PATH):
		font = load(FONT_PATH) as Font

	# Area subtitle
	_sub = VBoxContainer.new()
	_sub.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_sub.offset_left = 160
	_sub.offset_right = -160
	_sub.offset_top = -230
	_sub.offset_bottom = -50
	_sub.alignment = BoxContainer.ALIGNMENT_END
	_sub.add_theme_constant_override("separation", 8)
	_sub.modulate.a = 0.0
	_stage.add_child(_sub)

	_who = Label.new()
	_who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_who.add_theme_font_size_override("font_size", 22)
	_who.add_theme_color_override("font_color", Color(0.75, 0.25, 0.25))
	_who.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_who.add_theme_constant_override("outline_size", 6)
	if font:
		_who.add_theme_font_override("font", font)
	_sub.add_child(_who)

	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.add_theme_font_size_override("font_size", 28)
	_text.add_theme_color_override("font_color", Color(0.93, 0.91, 0.86))
	_text.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_text.add_theme_constant_override("outline_size", 8)
	_text.add_theme_constant_override("line_spacing", 6)
	if font:
		_text.add_theme_font_override("font", font)
	_sub.add_child(_text)
