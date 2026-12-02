class_name GameOver
extends Node
# Menu "kamu mati": muncul saat nyawa pemain habis (sinyal `died` di script pemain).
# Pilihan: ULANGI DARI AWAL (muat ulang dunia, misi mulai dari nol) atau MENU UTAMA.
#
# CARA PAKAI
#   Tambah Node biasa di main_world (sejajar event lain), pasang script ini, beri nama "GameOver".
#   Isi "Scene Menu" dengan scene menu utamamu (kosong = memakai Main Scene project).

signal pemain_mati
signal diulang
signal ke_menu

@export_group("Pemain")
@export var grup_pemain := "player"               # grup node pemain (script pemain sudah add_to_group("player"))
@export var sinyal_mati := "died"

@export_group("Tampilan")
@export var teks_judul := "KAMU MATI"
@export var teks_tombol_ulang := "Ulangi dari Awal"
@export var teks_tombol_menu := "Menu Utama"
@export var warna_judul := Color(0.75, 0.05, 0.05)
@export var ukuran_judul := 110
@export var jeda_sebelum_menu := 1.6              # detik layar memerah sebelum menu muncul
@export var lama_fade := 1.4

@export_group("Akhir")
@export_file("*.tscn") var scene_menu := ""       # kosong = Main Scene di Project Settings
@export var jeda_input := 0.6                     # tombol baru bisa diklik setelah ini (cegah klik tak sengaja)

@export_group("Suara")
@export var sfx_mati: AudioStream
@export var musik_game_over: AudioStream          # .ogg / .mp3
@export var volume_db := 0.0
@export var sfx_klik: AudioStream

var _lapisan: CanvasLayer
var _sudah := false
var _bisa_klik := false
var _pemain: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cari_pemain.call_deferred()


func _cari_pemain() -> void:
	# tunggu satu frame supaya pemain sempat masuk grup
	await get_tree().process_frame
	_pemain = get_tree().get_first_node_in_group(grup_pemain)
	if _pemain == null:
		push_warning("GameOver: tidak menemukan node pemain di grup '%s'." % grup_pemain)
		return
	if _pemain.has_signal(sinyal_mati):
		_pemain.connect(sinyal_mati, _mati)
		print("GameOver: siap, terhubung ke '%s'." % _pemain.name)
	else:
		push_warning("GameOver: pemain tidak punya sinyal '%s'." % sinyal_mati)


func _mati() -> void:
	if _sudah:
		return
	_sudah = true
	pemain_mati.emit()
	print("GameOver: pemain mati.")
	_bunyi(sfx_mati)

	_lapisan = CanvasLayer.new()
	_lapisan.layer = 200
	add_child(_lapisan)

	# layar memerah lalu gelap
	var merah := ColorRect.new()
	merah.color = Color(0.35, 0.0, 0.0, 0.0)
	merah.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	merah.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lapisan.add_child(merah)
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(merah, "color:a", 0.55, maxf(jeda_sebelum_menu, 0.1) * 0.6)
	tw.tween_property(merah, "color", Color(0.02, 0.0, 0.0, 1.0), maxf(lama_fade, 0.1))
	await tw.finished

	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_mulai_musik()
	_bangun_menu()


func _bangun_menu() -> void:
	var kolom := VBoxContainer.new()
	kolom.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	kolom.alignment = BoxContainer.ALIGNMENT_CENTER
	kolom.add_theme_constant_override("separation", 22)
	kolom.modulate.a = 0.0
	_lapisan.add_child(kolom)

	var judul := Label.new()
	judul.text = teks_judul
	judul.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	judul.add_theme_font_size_override("font_size", ukuran_judul)
	judul.add_theme_color_override("font_color", warna_judul)
	judul.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	judul.add_theme_constant_override("outline_size", 10)
	kolom.add_child(judul)

	var jarak := Control.new()
	jarak.custom_minimum_size = Vector2(0, 30)
	kolom.add_child(jarak)

	var b1 := _tombol(teks_tombol_ulang)
	var b2 := _tombol(teks_tombol_menu)
	b1.pressed.connect(_ulang)
	b2.pressed.connect(_menu)
	kolom.add_child(b1)
	kolom.add_child(b2)

	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(kolom, "modulate:a", 1.0, 0.8)
	b1.grab_focus()
	await get_tree().create_timer(jeda_input, true, false, true).timeout
	_bisa_klik = true


func _tombol(teks: String) -> Button:
	var b := Button.new()
	b.text = teks
	b.custom_minimum_size = Vector2(340, 64)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 28)
	b.focus_mode = Control.FOCUS_ALL
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.02, 0.02, 0.9)
	normal.set_border_width_all(2)
	normal.border_color = Color(0.55, 0.1, 0.1)
	normal.set_corner_radius_all(4)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.3, 0.05, 0.05, 0.95)
	hover.border_color = Color(0.9, 0.2, 0.2)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_color_override("font_color", Color(0.9, 0.85, 0.85))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	return b


func _ulang() -> void:
	if not _bisa_klik:
		return
	_bisa_klik = false
	_bunyi(sfx_klik)
	diulang.emit()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _menu() -> void:
	if not _bisa_klik:
		return
	_bisa_klik = false
	_bunyi(sfx_klik)
	ke_menu.emit()
	var path := scene_menu
	if path == "" or not ResourceLoader.exists(path):
		path = String(ProjectSettings.get_setting("application/run/main_scene", ""))
	if path == "" or not ResourceLoader.exists(path):
		push_warning("GameOver: scene menu tidak ditemukan. Isi 'Scene Menu' di Inspector.")
		_bisa_klik = true
		return
	get_tree().paused = false
	get_tree().change_scene_to_file(path)


func _mulai_musik() -> void:
	if musik_game_over == null:
		return
	if "loop" in musik_game_over:
		musik_game_over.loop = true
	var m := AudioStreamPlayer.new()
	m.process_mode = Node.PROCESS_MODE_ALWAYS
	m.stream = musik_game_over
	m.volume_db = volume_db
	if AudioServer.get_bus_index("Music") != -1:
		m.bus = "Music"
	_lapisan.add_child(m)
	m.play()


func _bunyi(s: AudioStream) -> void:
	if s == null:
		return
	var p := AudioStreamPlayer.new()
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	p.stream = s
	p.volume_db = volume_db
	if AudioServer.get_bus_index("SFX") != -1:
		p.bus = "SFX"
	get_tree().root.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
