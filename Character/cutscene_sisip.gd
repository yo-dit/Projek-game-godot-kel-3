class_name CutsceneSisip
extends CanvasLayer
# Cutscene gambar 2D + subtitle yang dipanggil DI TENGAH game (gaya sama dengan cutscene awal).
# Layar memudar hitam -> gambar & teks diketik, klik/tombol untuk lanjut -> memudar kembali.
# Game TIDAK di-pause (pemain sebaiknya sudah dikunci oleh yang memanggil).
#
# Pakai dari script lain:
#   var c := CutsceneSisip.new()
#   c.adegan = daftar_adegan            # Array[CutsceneAdegan]
#   get_tree().root.add_child(c)
#   await c.selesai

signal selesai
signal _lanjut

const KECEPATAN_KETIK := 0.05     # detik per huruf
const FADE_GAMBAR := 0.8
const WARNA_LATAR := Color(0.055, 0.05, 0.055)

var adegan: Array = []
var fade_masuk := 0.6
var fade_keluar := 0.8
var tunda_input := 0.35           # abaikan klik sebentar (supaya tombol E tadi tidak ikut melanjutkan)
var font: Font

var _bg: ColorRect
var _stage: Control
var _back: TextureRect
var _front: TextureRect
var _sub: VBoxContainer
var _who: Label
var _text: Label
var _bisa := false
var _gambar_sekarang: Texture2D


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bangun()
	_jalankan()


func _input(event: InputEvent) -> void:
	if not _bisa:
		return
	var tekan := false
	if event is InputEventKey and event.pressed and not event.echo:
		tekan = true
	elif event is InputEventMouseButton and event.pressed:
		tekan = true
	elif event is InputEventJoypadButton and event.pressed:
		tekan = true
	if tekan:
		get_viewport().set_input_as_handled()
		_lanjut.emit()


func _jalankan() -> void:
	await _fade(_bg, 1.0, fade_masuk)
	for e in adegan:
		if e is CutsceneAdegan:
			await _mainkan(e)
	_bisa = false
	await _fade(_stage, 0.0, fade_keluar)
	await _fade(_bg, 0.0, fade_keluar)
	selesai.emit()
	queue_free()


func _mainkan(e: CutsceneAdegan) -> void:
	_bisa = false
	var siapa := e.siapa
	var teks := e.teks
	if siapa == "":
		var i := teks.find(": ")
		if i > 0 and i <= 20:
			siapa = teks.left(i)
			teks = teks.substr(i + 2)

	if _sub.modulate.a > 0.01:
		await _fade(_sub, 0.0, 0.2)
	if e.gambar != null and e.gambar != _gambar_sekarang:
		await _ganti_gambar(e.gambar)
	if e.sfx != null:
		var p := AudioStreamPlayer.new()
		p.stream = e.sfx
		if AudioServer.get_bus_index("SFX") != -1:
			p.bus = "SFX"
		add_child(p)
		p.finished.connect(p.queue_free)
		p.play()

	_who.text = siapa
	_who.visible = siapa != ""
	_text.text = teks
	_text.visible_ratio = 0.0
	create_tween().tween_property(_sub, "modulate:a", 1.0, 0.2)
	var ketik := create_tween()
	ketik.tween_property(_text, "visible_ratio", 1.0, maxf(teks.length() * KECEPATAN_KETIK, 0.01))

	await get_tree().create_timer(tunda_input).timeout
	_bisa = true
	# Klik pertama saat masih mengetik = tampilkan semua teks. Klik berikutnya = lanjut.
	while true:
		await _lanjut
		if ketik.is_running():
			ketik.kill()
			_text.visible_ratio = 1.0
		else:
			break


func _ganti_gambar(tex: Texture2D) -> void:
	_gambar_sekarang = tex
	_front.texture = tex
	_front.modulate.a = 0.0
	await _fade(_front, 1.0, FADE_GAMBAR)
	_back.texture = tex
	_front.modulate.a = 0.0


func _fade(node: CanvasItem, ke: float, t: float) -> void:
	var tw := create_tween()
	tw.tween_property(node, "modulate:a", ke, t)
	await tw.finished


func _rect_gambar() -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return r


func _bangun() -> void:
	var akar := Control.new()
	akar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(akar)

	_bg = ColorRect.new()
	_bg.color = WARNA_LATAR
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.modulate.a = 0.0
	akar.add_child(_bg)

	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	akar.add_child(_stage)

	_back = _rect_gambar()
	_stage.add_child(_back)
	_front = _rect_gambar()
	_front.modulate.a = 0.0
	_stage.add_child(_front)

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
