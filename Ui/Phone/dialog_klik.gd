class_name DialogKlik
extends CanvasLayer

# Subtitle di bawah layar yang MENUNGGU klik pemain untuk lanjut
# (tidak hilang sendiri).
#
# Pakai dari script lain:
#     var d := DialogKlik.tampil(self, "Eh... ada orang di dalam UKS?", "Sinta")
#     await d.selesai
#
# Klik kiri / Space / Enter:
#   - saat teks masih diketik  = tampilkan semua teks
#   - saat teks sudah penuh    = lanjut (subtitle hilang, sinyal "selesai" terkirim)

signal selesai

const FONT_PATH := ""        # opsional, kosong = font default
const TYPE_SPEED := 0.03     # detik per huruf (kecil = cepat)
const INPUT_DELAY := 0.25    # cegah klik yang tidak sengaja langsung melewati teks

var _teks := ""
var _who := ""
var _u := 1.0
var _font: Font
var _holder: Control
var _line: Label
var _hint: Label
var _type_tween: Tween
var _can_accept := false
var _typing := true
var _closed := false


static func tampil(host: Node, teks: String, who := "") -> DialogKlik:
	var d := DialogKlik.new()
	d._teks = teks
	d._who = who
	host.add_child(d)
	return d


func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	_u = get_viewport().get_visible_rect().size.y / 1080.0
	if FONT_PATH != "" and ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	_build_ui()

	_holder.modulate.a = 0.0
	create_tween().tween_property(_holder, "modulate:a", 1.0, 0.2)

	_type_tween = create_tween()
	_type_tween.tween_property(_line, "visible_ratio", 1.0, maxf(_teks.length() * TYPE_SPEED, 0.01))
	_type_tween.finished.connect(_on_type_done)

	await get_tree().create_timer(INPUT_DELAY, true).timeout
	_can_accept = true


func _input(event: InputEvent) -> void:
	if not _can_accept or _closed:
		return
	var klik := false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		klik = true
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE or event.keycode == KEY_ENTER:
			klik = true
	if not klik:
		return
	get_viewport().set_input_as_handled()

	if _typing:
		# Klik pertama: tampilkan semua teks dulu
		_type_tween.kill()
		_line.visible_ratio = 1.0
		_on_type_done()
		return
	_tutup()


func _on_type_done() -> void:
	_typing = false
	_hint.visible = true
	# Petunjuk berkedip pelan
	var pulse := _hint.create_tween().set_loops()
	pulse.tween_property(_hint, "modulate:a", 0.35, 0.8)
	pulse.tween_property(_hint, "modulate:a", 1.0, 0.8)


func _tutup() -> void:
	_closed = true
	selesai.emit()
	var tw := create_tween()
	tw.tween_property(_holder, "modulate:a", 0.0, 0.25)
	tw.tween_callback(queue_free)


func _px(v: float) -> int:
	return maxi(1, roundi(v * _u))


func _label(text: String, size: float, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", _px(size))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", _px(7))
	if _font:
		l.add_theme_font_override("font", _font)
	return l


func _build_ui() -> void:
	_holder = Control.new()
	_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_holder)

	# Gradasi gelap di bawah supaya teks selalu terbaca
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.8)])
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
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	shade.offset_top = -_px(300)
	shade.offset_bottom = 0
	_holder.add_child(shade)

	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	box.offset_left = _px(200)
	box.offset_right = -_px(200)
	box.offset_top = -_px(250)
	box.offset_bottom = -_px(50)
	box.alignment = BoxContainer.ALIGNMENT_END
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", _px(8))
	_holder.add_child(box)

	if _who != "":
		var name_label := _label(_who, 22, Color(0.85, 0.3, 0.3))
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(name_label)

	_line = _label(_teks, 28, Color(0.95, 0.93, 0.88))
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.visible_ratio = 0.0
	box.add_child(_line)

	# Petunjuk "klik untuk lanjut" (muncul setelah teks selesai diketik)
	var base: Font = ThemeDB.fallback_font
	if _font:
		base = _font
	var slanted := FontVariation.new()
	slanted.base_font = base
	slanted.variation_transform = Transform2D(Vector2(1, 0), Vector2(0.25, 1), Vector2.ZERO)

	_hint = _label("klik untuk lanjut", 18, Color(0.6, 0.6, 0.6))
	_hint.add_theme_font_override("font", slanted)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.visible = false
	box.add_child(_hint)
