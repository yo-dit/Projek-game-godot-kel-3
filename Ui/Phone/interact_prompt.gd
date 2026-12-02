class_name InteractPrompt
extends CanvasLayer

# Petunjuk interaksi di tengah layar: muncul saat pemain mengarahkan crosshair ke
# benda yang bisa di-interact (punya fungsi interact(), sama seperti yang dicari
# script player saat menekan E).
#
# Pasang: di script player (_ready), di bawah baris PhoneUI, tambahkan
#     if InteractPrompt.instance == null:
#         add_child(InteractPrompt.new())
#
# Teks petunjuk diambil dari benda yang dilihat, dengan urutan:
#   1. fungsi get_interact_text() -> String   (boleh berubah-ubah, mis. "Buka" / "Tutup")
#      Boleh juga mengembalikan Dictionary {"teks": "...", "redup": true} untuk tampilan
#      redup (mis. benda terkunci). Teks kosong "" = petunjuk disembunyikan.
#   2. variabel teks_interaksi  (cukup tambah:  @export var teks_interaksi := "Buka pintu")
#   3. teks bawaan "Interaksi"

static var instance: InteractPrompt

const FONT_PATH := ""            # opsional, kosong = font default
const ACTION := "interact"       # nama action di Input Map
const DEFAULT_TEXT := "Interaksi"
const FADE_TIME := 0.12

var _u := 1.0
var _font: Font
var _built_size := Vector2.ZERO

var _player: CharacterBody3D
var _ray: RayCast3D

var _root: Control
var _ring: Panel
var _pill: PanelContainer
var _key_panel: PanelContainer
var _key_label: Label
var _text_label: Label
var _key_style: StyleBoxFlat

var _shown := false
var _last_text := ""
var _last_dim := false
var _tween: Tween


func _ready() -> void:
	instance = self
	layer = 70
	# Tetap berjalan saat game di-pause supaya bisa menyembunyikan diri
	process_mode = Node.PROCESS_MODE_ALWAYS
	if FONT_PATH != "" and ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	_player = get_parent() as CharacterBody3D
	if _player != null:
		_ray = _player.get_node_or_null("head/Camera3D/InteractionRay") as RayCast3D
	if _ray == null:
		push_error("InteractPrompt: harus jadi child player dan butuh node head/Camera3D/InteractionRay.")
		set_process(false)
	_rebuild()


func _exit_tree() -> void:
	if instance == self:
		instance = null


func _px(v: float) -> int:
	return maxi(1, roundi(v * _u))


func _input(event: InputEvent) -> void:
	# Efek tekan singkat saat tombol interaksi ditekan
	if _shown and event.is_action_pressed(ACTION):
		_pulse()


func _process(_delta: float) -> void:
	if get_viewport().get_visible_rect().size != _built_size:
		_rebuild()

	var target: Object = null
	var boleh := not get_tree().paused
	# Pemain terkunci (cutscene, dialog, mode terbang) = tidak bisa interact
	if _player != null and not _player.is_physics_processing():
		boleh = false
	if boleh:
		target = _cari_target()

	if target == null:
		_tampil(false)
		return

	var info := _info(target)
	var teks: String = info["teks"]
	if teks == "":
		_tampil(false)
		return
	if teks != _last_text or info["redup"] != _last_dim:
		_last_text = teks
		_last_dim = info["redup"]
		_terapkan(teks, _last_dim)
	_tampil(true)


# Naik dari benda yang kena sinar sampai ketemu yang punya interact()
# (cara yang sama dengan script player).
func _cari_target() -> Object:
	if _ray == null or not _ray.is_colliding():
		return null
	var obj: Object = _ray.get_collider()
	while obj != null:
		if obj.has_method("interact"):
			return obj
		if obj is Node:
			obj = (obj as Node).get_parent()
		else:
			obj = null
	return null


func _info(obj: Object) -> Dictionary:
	var teks := DEFAULT_TEXT
	var redup := false
	if obj.has_method("get_interact_text"):
		var v: Variant = obj.call("get_interact_text")
		if v is Dictionary:
			teks = str(v.get("teks", DEFAULT_TEXT))
			redup = bool(v.get("redup", false))
		elif v is String:
			teks = v
	elif "teks_interaksi" in obj:
		teks = str(obj.get("teks_interaksi"))
	return {"teks": teks, "redup": redup}


# Nama tombol dari Input Map (mis. "E")
func _key_name() -> String:
	for e in InputMap.action_get_events(ACTION):
		if e is InputEventKey:
			var k: Key = e.physical_keycode
			if k == KEY_NONE:
				k = e.keycode
			return OS.get_keycode_string(k)
		return e.as_text()
	return "E"


# =====================================================
# TAMPILAN
# =====================================================

func _terapkan(teks: String, redup: bool) -> void:
	_text_label.text = teks
	_key_label.text = _key_name()
	if redup:
		_text_label.add_theme_color_override("font_color", Color(0.62, 0.62, 0.62))
		_key_style.bg_color = Color(0.55, 0.55, 0.55)
		_pill.modulate.a = 0.75
		_ring.modulate = Color(1, 1, 1, 0.45)
	else:
		_text_label.add_theme_color_override("font_color", Color(0.97, 0.97, 0.97))
		_key_style.bg_color = Color(0.93, 0.93, 0.9)
		_pill.modulate.a = 1.0
		_ring.modulate = Color(1, 1, 1, 1.0)


func _tampil(on: bool) -> void:
	if on == _shown:
		return
	_shown = on
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_root, "modulate:a", 1.0 if on else 0.0, FADE_TIME)
	if not on:
		_last_text = ""


func _pulse() -> void:
	_pill.pivot_offset = _pill.size / 2.0
	var tw := create_tween()
	tw.tween_property(_pill, "scale", Vector2(0.92, 0.92), 0.06)
	tw.tween_property(_pill, "scale", Vector2.ONE, 0.10)


func _rebuild() -> void:
	if _root != null:
		_root.queue_free()
	_built_size = get_viewport().get_visible_rect().size
	_u = _built_size.y / 1080.0
	_shown = false
	_last_text = ""

	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.modulate.a = 0.0
	add_child(_root)

	# Cincin kecil di sekeliling crosshair
	var rs := _px(34)
	_ring = Panel.new()
	_ring.anchor_left = 0.5
	_ring.anchor_right = 0.5
	_ring.anchor_top = 0.5
	_ring.anchor_bottom = 0.5
	_ring.offset_left = -rs / 2
	_ring.offset_right = rs / 2
	_ring.offset_top = -rs / 2
	_ring.offset_bottom = rs / 2
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color(0, 0, 0, 0)
	rsb.set_border_width_all(_px(2))
	rsb.border_color = Color(1, 1, 1, 0.85)
	rsb.set_corner_radius_all(rs / 2)
	_ring.add_theme_stylebox_override("panel", rsb)
	_root.add_child(_ring)

	# Kotak petunjuk di bawah crosshair: [E] teks
	var holder := CenterContainer.new()
	holder.anchor_left = 0.5
	holder.anchor_right = 0.5
	holder.anchor_top = 0.5
	holder.anchor_bottom = 0.5
	holder.offset_left = -_px(360)
	holder.offset_right = _px(360)
	holder.offset_top = _px(48)
	holder.offset_bottom = _px(120)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(holder)

	_pill = PanelContainer.new()
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0, 0, 0, 0.55)
	psb.set_corner_radius_all(_px(12))
	psb.content_margin_left = _px(12)
	psb.content_margin_right = _px(22)
	psb.content_margin_top = _px(10)
	psb.content_margin_bottom = _px(10)
	_pill.add_theme_stylebox_override("panel", psb)
	holder.add_child(_pill)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", _px(14))
	_pill.add_child(row)

	# Lencana tombol
	_key_panel = PanelContainer.new()
	_key_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_key_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_key_style = StyleBoxFlat.new()
	_key_style.bg_color = Color(0.93, 0.93, 0.9)
	_key_style.set_corner_radius_all(_px(7))
	_key_style.content_margin_left = _px(12)
	_key_style.content_margin_right = _px(12)
	_key_style.content_margin_top = _px(4)
	_key_style.content_margin_bottom = _px(4)
	_key_panel.add_theme_stylebox_override("panel", _key_style)
	row.add_child(_key_panel)

	_key_label = Label.new()
	_key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_key_label.text = _key_name()
	_key_label.add_theme_font_size_override("font_size", _px(26))
	_key_label.add_theme_color_override("font_color", Color(0.1, 0.1, 0.12))
	if _font:
		_key_label.add_theme_font_override("font", _font)
	_key_panel.add_child(_key_label)

	_text_label = Label.new()
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_text_label.add_theme_font_size_override("font_size", _px(26))
	_text_label.add_theme_color_override("font_color", Color(0.97, 0.97, 0.97))
	_text_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_text_label.add_theme_constant_override("outline_size", _px(5))
	if _font:
		_text_label.add_theme_font_override("font", _font)
	row.add_child(_text_label)
