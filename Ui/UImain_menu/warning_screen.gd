class_name WarningScreen
extends CanvasLayer

signal covered      # layar warning sudah menutup penuh loading screen
signal pages_done   # semua halaman selesai; layar masih hitam, tunggu close()
signal _key_pressed

# Isi path backsound horor lu (klik kanan file -> Copy Path). Kosong = tanpa musik.
const BACKSOUND_PATH := ""
# Opsional: font typewriter/serif seperti contoh. Kosong = font default.
const FONT_PATH := ""

const BACKSOUND_BUS := "BGM"          # biar ikut slider BGM di Options
const BACKSOUND_VOLUME_DB := -6.0
const MUSIC_FADE_IN := 3.0
const MUSIC_FADE_OUT := 1.0
const PAGE_FADE := 1.0
const INPUT_DELAY := 0.8              # cegah kepencet tidak sengaja

# Halaman yang ke-2 (index 1) memulai backsound.
const MUSIC_STARTS_ON_PAGE := 1

const PAGES := [
	{
		"title": "PERINGATAN",
		"body": "Game ini memuat jumpscare, teriakan keras yang tiba-tiba, dan kilatan cahaya.\n\nKejutan dan suara yang mendadak dapat memicu gagal jantung atau gangguan kesehatan lain bagi pemain dengan riwayat penyakit jantung, kecemasan berat, atau epilepsi.\n\nBila merasa tidak nyaman, hentikan permainan.",
		"hint": "tekan tombol apa saja untuk lanjut",
	},
	{
		"title": "GUNAKAN HEADPHONE",
		"body": "Untuk pengalaman terbaik, mainkan game ini dengan headset atau headphone.\n\nSuara adalah bagian penting dari permainan ini.\nCari tempat yang sepi dan matikan lampu.\n\nAtur volume secukupnya, jangan terlalu keras.",
		"hint": "tekan tombol apa saja untuk mulai",
	},
]

var _bg: ColorRect
var _content: VBoxContainer
var _title: Label
var _body: Label
var _hint: Label
var _music: AudioStreamPlayer
var _can_accept := false


func _ready() -> void:
	layer = 110
	# Tetap jalan walau game di-pause
	process_mode = Node.PROCESS_MODE_ALWAYS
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
		_can_accept = false
		get_viewport().set_input_as_handled()
		_key_pressed.emit()


func _run() -> void:
	# Latar hitam menutup loading screen
	_content.modulate.a = 0.0
	await _fade(_bg, 1.0, 0.6)
	covered.emit()

	for i in PAGES.size():
		_title.text = PAGES[i]["title"]
		_body.text = PAGES[i]["body"]
		_hint.text = PAGES[i]["hint"]

		if i == MUSIC_STARTS_ON_PAGE:
			_start_music()

		await _fade(_content, 1.0, PAGE_FADE)

		await get_tree().create_timer(INPUT_DELAY).timeout
		_can_accept = true
		await _key_pressed

		await _fade(_content, 0.0, PAGE_FADE)

	# Musik memudar, layar tetap hitam.
	# Setelah ini main_menu.gd menyiapkan layar loading, lalu memanggil close().
	_stop_music()
	await get_tree().create_timer(MUSIC_FADE_OUT).timeout
	pages_done.emit()


# Dipanggil main_menu.gd: layar hitam memudar (menampilkan layar loading di bawahnya), lalu dibuang.
func close() -> void:
	var tw := create_tween()
	tw.tween_property(_bg, "modulate:a", 0.0, 0.8)
	tw.tween_callback(queue_free)


func _fade(node: CanvasItem, to: float, t: float) -> void:
	var tw := create_tween()
	tw.tween_property(node, "modulate:a", to, t)
	await tw.finished


# --- Musik ---

func _start_music() -> void:
	if BACKSOUND_PATH == "" or not ResourceLoader.exists(BACKSOUND_PATH):
		return
	_music = AudioStreamPlayer.new()
	_music.stream = load(BACKSOUND_PATH)
	_music.volume_db = -60.0
	if AudioServer.get_bus_index(BACKSOUND_BUS) != -1:
		_music.bus = BACKSOUND_BUS
	add_child(_music)
	_music.play()
	create_tween().tween_property(_music, "volume_db", BACKSOUND_VOLUME_DB, MUSIC_FADE_IN)


func _stop_music() -> void:
	if _music == null:
		return
	var tw := create_tween()
	tw.tween_property(_music, "volume_db", -60.0, MUSIC_FADE_OUT)
	tw.tween_callback(_music.stop)


# --- UI ---

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	_bg = ColorRect.new()
	_bg.color = Color(0.055, 0.05, 0.055)
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.modulate.a = 0.0
	root.add_child(_bg)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 28)
	center.add_child(_content)

	var base: Font = ThemeDB.fallback_font
	if FONT_PATH != "" and ResourceLoader.exists(FONT_PATH):
		base = load(FONT_PATH) as Font

	# Judul: huruf renggang
	var spaced := FontVariation.new()
	spaced.base_font = base
	spaced.spacing_glyph = 16

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font", spaced)
	_title.add_theme_font_size_override("font_size", 44)
	_title.add_theme_color_override("font_color", Color(0.9, 0.88, 0.82))
	_content.add_child(_title)

	# Garis tipis
	var line_holder := CenterContainer.new()
	_content.add_child(line_holder)
	var line := ColorRect.new()
	line.custom_minimum_size = Vector2(420, 1)
	line.color = Color(0.45, 0.43, 0.4)
	line_holder.add_child(line)

	# Isi teks
	_body = Label.new()
	_body.custom_minimum_size = Vector2(900, 0)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.add_theme_font_override("font", base)
	_body.add_theme_font_size_override("font_size", 24)
	_body.add_theme_color_override("font_color", Color(0.85, 0.83, 0.78))
	_body.add_theme_constant_override("line_spacing", 8)
	_content.add_child(_body)

	# Hint miring
	var slanted := FontVariation.new()
	slanted.base_font = base
	slanted.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.25, 1), Vector2.ZERO)

	_hint = Label.new()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_override("font", slanted)
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.add_theme_color_override("font_color", Color(0.4, 0.4, 0.4))
	_content.add_child(_hint)
