class_name PhoneUI
extends CanvasLayer

# HP pemain: Catatan, Pesan, Inventori, Senter.
#
# Pasang: di script player (_ready) tambahkan
#     if PhoneUI.instance == null:
#         add_child(PhoneUI.new())
#
# Kontrol:
#   TAB          buka / tutup HP
#   F            nyalakan / matikan senter (tanpa buka HP)
#   KLIK KANAN   kembali / tutup aplikasi
#   ESC          tutup HP
#
# Dipanggil dari script lain (contoh):
#   PhoneUI.instance.add_task("Cari kunci gerbang.")
#   PhoneUI.instance.add_message("Dina", "Lu di mana?")
#   PhoneUI.instance.add_item("Kunci Gerbang", "Kunci gerbang lantai 1.")
#   PhoneUI.instance.has_item("Kunci Gerbang")
#   PhoneUI.instance.remove_item("Kunci Gerbang")
#   PhoneUI.instance.show_subtitle("Eh... ada orang di UKS?", "Sinta")   # subtitle di bawah layar
#   PhoneUI.instance.show_toast("Gerbangnya dikunci.")                  # subtitle tanpa nama
#
# Semua ukuran di script ini ditulis untuk layar 1080p, lalu otomatis
# diskalakan mengikuti resolusi game (jadi tidak kegedean / kekecilan).

static var instance: PhoneUI

# true = tulisan objective di kiri atas dibuat oleh script ini.
const OBJECTIVE_HUD := true

signal opened
signal closed
signal flashlight_changed(is_on: bool)

# --- Pengaturan tampilan ---
const CARRIER := "IRISEL"
const DATE_TEXT := "06/11/2026"
const START_HOUR := 17
const START_MINUTE := 42          # jam di HP berjalan 1 menit tiap 1 menit nyata
const BATTERY_PERCENT := 87
const FONT_PATH := ""             # opsional, kosong = font default
const NOTIF_SFX_PATH := ""        # opsional: bunyi pesan baru
const CLICK_SFX_PATH := ""        # opsional: bunyi klik senter
# Opsional: gambar ikon aplikasi. Kosong = huruf di lingkaran berwarna.
const ICON_PATHS := {"catatan": "", "pesan": "", "inventori": "", "senter": ""}

const APP_ORDER := ["catatan", "pesan", "inventori", "senter"]

# =====================================================
# ISI DATA AWAL DI SINI
# =====================================================
var tasks: Array = [
	"Pergi ke tangga.",
]

# "body" = daftar paragraf
var notes: Array = [
	{"title": "KISAH", "body": ["TODO: isi catatan di sini.", "TODO: paragraf berikutnya."]},
]

# Nama kontak -> daftar pesan. "me": true = pesan dari pemain (rata kanan).
var conversations: Dictionary = {
	# Kosong di awal. Chat Dodit & Budi dimasukkan oleh node PesanKunci.
	# Mau chat awal? Contoh: "Dodit": [{"me": false, "text": "Halo."}],
}

var items: Array = []   # {"name": ..., "desc": ...}

# =====================================================

var APPS := {
	"catatan": {"name": "Catatan", "color": Color(0.82, 0.14, 0.18), "letter": "C", "tabs": ["DAFTAR TUGAS", "CATATAN"]},
	"pesan": {"name": "Pesan", "color": Color(0.14, 0.58, 0.24), "letter": "P", "tabs": ["PESAN"]},
	"inventori": {"name": "Inventori", "color": Color(0.8, 0.52, 0.27), "letter": "I", "tabs": ["INVENTORI"]},
	"senter": {"name": "Senter", "color": Color(0.85, 0.8, 0.22), "letter": "S", "tabs": []},
}

var _font: Font
var _u := 1.0
var _left_w := 330
var _app_w := 450
var _built_size := Vector2.ZERO

var _open := false
var _app := ""
var _tab := 0
var _chat_with := ""
var _notif: Control = null
var _notif_tween: Tween = null
var _prev_mouse := Input.MOUSE_MODE_CAPTURED

var _unread := {"catatan": false, "inventori": false}
var _unread_chats := {}

var _flashlight_on := false
var _light: SpotLight3D
var _senter_style: StyleBoxFlat

var _root: Control
var _hud: Control
var _hud_title: Label
var _hud_text: Label
var _hud_tween: Tween
var _hud_shown := ""            # teks objective yang sedang tampil di layar
var _hud_dirty := false
var _objective_override := ""   # objective sementara (hanya tampilan, daftar tugas tidak berubah)
var _clock_label: Label
var _dots := {}
var _app_panel: Control
var _head_icon_bg: ColorRect
var _head_icon_label: Label
var _tab_box: HBoxContainer
var _scroll: ScrollContainer
var _content: VBoxContainer


func _ready() -> void:
	instance = self
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	if FONT_PATH != "" and ResourceLoader.exists(FONT_PATH):
		_font = load(FONT_PATH) as Font
	_rebuild_ui()


func _exit_tree() -> void:
	if instance == self:
		instance = null


# Ubah ukuran desain (1080p) menjadi ukuran nyata di layar.
func _px(v: float) -> int:
	return maxi(1, roundi(v * _u))


func _rebuild_ui() -> void:
	if _root != null:
		_root.queue_free()
	if _hud != null:
		_hud.queue_free()
	_dots.clear()
	_senter_style = null
	_built_size = get_viewport().get_visible_rect().size
	_u = _built_size.y / 1080.0
	_left_w = _px(550)
	_app_w = _px(750)
	_build_ui()
	_build_objective_hud()
	_root.visible = false
	_app_panel.visible = false
	_refresh_flashlight_icon()
	_hud_shown = ""
	_refresh_objective()


# =====================================================
# INPUT
# =====================================================

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			if _open:
				get_viewport().set_input_as_handled()
				close_phone()
			elif not get_tree().paused:
				get_viewport().set_input_as_handled()
				open_phone()
		elif event.keycode == KEY_ESCAPE:
			if _open:
				get_viewport().set_input_as_handled()
				close_phone()
		elif event.keycode == KEY_F:
			if not _open and not get_tree().paused:
				toggle_flashlight()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if _open and _app != "":
			get_viewport().set_input_as_handled()
			_go_back()


# =====================================================
# BUKA / TUTUP HP
# =====================================================

func open_phone() -> void:
	if _open or get_tree().paused:
		return
	if get_viewport().get_visible_rect().size != _built_size:
		_rebuild_ui()
	_open = true
	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	_update_clock()
	_refresh_dots()
	_root.modulate.a = 0.0
	_root.visible = true
	_hud.visible = false
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.15)
	opened.emit()


func close_phone() -> void:
	if not _open:
		return
	_open = false
	_close_app()
	_root.visible = false
	_hud.visible = OBJECTIVE_HUD
	get_tree().paused = false
	Input.mouse_mode = _prev_mouse
	closed.emit()


func _open_app(id: String) -> void:
	_app = id
	_tab = 0
	_chat_with = ""
	if id != "pesan":
		_unread[id] = false
	var def: Dictionary = APPS[id]
	_head_icon_bg.color = def["color"]
	_head_icon_label.text = def["letter"]
	_app_panel.modulate.a = 0.0
	_app_panel.visible = true
	create_tween().tween_property(_app_panel, "modulate:a", 1.0, 0.15)
	_refresh_dots()
	_rebuild_tabs()
	_rebuild_content()


func _close_app() -> void:
	_app = ""
	_chat_with = ""
	_app_panel.visible = false


func _go_back() -> void:
	if _chat_with != "":
		_chat_with = ""
		_rebuild_tabs()
		_rebuild_content()
	elif _app != "":
		_close_app()


func _on_app_pressed(id: String) -> void:
	if id == "senter":
		toggle_flashlight()
	else:
		_open_app(id)


func _on_tab(i: int) -> void:
	_tab = i
	_rebuild_tabs()
	_rebuild_content()


# =====================================================
# SENTER
# =====================================================

func toggle_flashlight() -> void:
	_flashlight_on = not _flashlight_on
	_ensure_light()
	if _light != null:
		_light.visible = _flashlight_on
	_refresh_flashlight_icon()
	_play_sfx(CLICK_SFX_PATH)
	flashlight_changed.emit(_flashlight_on)


func _ensure_light() -> void:
	if _light == null or not is_instance_valid(_light):
		_light = SpotLight3D.new()
		_light.name = "Senter"
		_light.spot_range = 14.0
		_light.spot_angle = 32.0
		_light.spot_attenuation = 0.8
		_light.light_energy = 4.0
		_light.shadow_enabled = true
		_light.visible = false
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _light.get_parent() != cam:
		if _light.get_parent() != null:
			_light.get_parent().remove_child(_light)
		cam.add_child(_light)
		_light.transform = Transform3D.IDENTITY


func _refresh_flashlight_icon() -> void:
	if _senter_style == null:
		return
	_senter_style.set_border_width_all(_px(5) if _flashlight_on else 0)
	_senter_style.border_color = Color(1.0, 1.0, 0.75)


# =====================================================
# API UNTUK SCRIPT LAIN
# =====================================================

# Tulisan tugas dianggap sama walau beda huruf besar/kecil atau titik di akhir
# ("Pergi ke tangga." == "pergi ke tangga").
func _norm(text: String) -> String:
	var r := text.strip_edges().to_lower()
	while r.ends_with(".") or r.ends_with("!") or r.ends_with("?") or r.ends_with(" "):
		r = r.left(r.length() - 1)
	return r


func _find_task(text: String) -> int:
	var target := _norm(text)
	for i in tasks.size():
		if _norm(str(tasks[i])) == target:
			return i
	return -1


func add_task(text: String) -> void:
	# Tugas yang sama tidak ditambahkan dua kali (mis. dari zona tangga dan gerbang)
	if _find_task(text) != -1:
		return
	tasks.append(text)
	_unread["catatan"] = true
	_after_data_change()


func complete_task(text: String) -> void:
	var i := _find_task(text)
	if i != -1:
		tasks.remove_at(i)
	_after_data_change()


# Objective sementara di kiri atas (dan paling atas di daftar tugas).
# Hanya mengubah tampilan: isi "tasks" tidak berubah, jadi pengecekan tugas
# oleh script lain (mis. PenampakanUKS) tetap jalan.
func set_objective_override(text: String) -> void:
	_objective_override = text
	_after_data_change()


func clear_objective_override() -> void:
	_objective_override = ""
	_after_data_change()


# Objective yang sedang ditampilkan: yang sementara dulu, kalau tidak ada
# ambil tugas terbaru yang belum selesai.
func current_objective() -> String:
	if _objective_override != "":
		return _objective_override
	if not tasks.is_empty():
		return str(tasks.back())
	return ""


func add_note(title: String, body: Array) -> void:
	notes.append({"title": title, "body": body})
	_unread["catatan"] = true
	_after_data_change()


func add_message(contact: String, text: String, from_me := false) -> void:
	if not conversations.has(contact):
		conversations[contact] = []
	conversations[contact].append({"me": from_me, "text": text})
	if not from_me:
		_unread_chats[contact] = true
		_play_sfx(NOTIF_SFX_PATH)
	_after_data_change()

# Pesan masuk + notifikasi HP di kanan bawah (tanpa harus buka HP).
func add_message_notif(contact: String, text: String, from_me := false, duration := 4.0) -> void:
	add_message(contact, text, from_me)
	if not from_me:
		show_phone_notif(contact, text, duration)


# Banner notifikasi HP di kanan bawah layar.
func show_phone_notif(title: String, text: String, duration := 4.0) -> void:
	if _notif != null and is_instance_valid(_notif):
		_notif.queue_free()
	if _notif_tween != null:
		_notif_tween.kill()

	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_notif = holder

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color(0.1, 0.1, 0.11, 0.95), _px(14), _px(14)))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = Vector2(_px(380), 0)
	holder.add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _px(14))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)

	var accent: Color = APPS["pesan"]["color"]
	var avatar := Label.new()
	avatar.text = title.substr(0, 1).to_upper()
	avatar.custom_minimum_size = Vector2(_px(52), _px(52))
	avatar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	avatar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar.add_theme_font_size_override("font_size", _px(26))
	avatar.add_theme_stylebox_override("normal", _box(accent, _px(26)))
	row.add_child(avatar)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	col.add_child(_label(title, 22, Color(1, 1, 1)))
	var body := _label(text, 19, Color(0.75, 0.75, 0.75), true)
	body.custom_minimum_size = Vector2(_px(270), 0)
	body.max_lines_visible = 3
	body.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(body)

	# Posisi: kanan bawah, meluncur masuk dari kanan
	await get_tree().process_frame
	if not is_instance_valid(panel):
		return
	var vp := get_viewport().get_visible_rect().size
	var tujuan := Vector2(vp.x - panel.size.x - _px(30), vp.y - panel.size.y - _px(40))
	panel.position = tujuan + Vector2(panel.size.x + _px(60), 0)
	if _notif_tween != null:
		_notif_tween.kill()
	_notif_tween = create_tween()
	_notif_tween.tween_property(panel, "position", tujuan, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_notif_tween.tween_interval(duration)
	_notif_tween.tween_property(holder, "modulate:a", 0.0, 0.4)
	_notif_tween.tween_callback(holder.queue_free)


func add_item(item_name: String, desc := "") -> void:
	if has_item(item_name):
		return
	items.append({"name": item_name, "desc": desc})
	_unread["inventori"] = true
	_after_data_change()


func has_item(item_name: String) -> bool:
	for it in items:
		if it["name"] == item_name:
			return true
	return false


func remove_item(item_name: String) -> void:
	for i in items.size():
		if items[i]["name"] == item_name:
			items.remove_at(i)
			break
	_after_data_change()


func _after_data_change() -> void:
	_refresh_dots()
	# Ditunda satu frame: complete_task + add_task berurutan jadi satu pergantian mulus
	if not _hud_dirty:
		_hud_dirty = true
		_refresh_objective.call_deferred()
	if _open and _app != "":
		_rebuild_content()


func _refresh_dots() -> void:
	for id in _dots:
		var dot: Control = _dots[id]
		if id == "pesan":
			dot.visible = not _unread_chats.is_empty()
		else:
			dot.visible = _unread.get(id, false)


func _play_sfx(path: String) -> void:
	if path == "" or not ResourceLoader.exists(path):
		return
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	if AudioServer.get_bus_index("SFX") != -1:
		p.bus = "SFX"
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func _update_clock() -> void:
	var total := START_HOUR * 60 + START_MINUTE + int(Time.get_ticks_msec() / 60000.0)
	var h := floori(total / 60.0) % 24
	var m := total % 60
	_clock_label.text = "%02d:%02d" % [h, m]


func _accent() -> Color:
	var c: Color = APPS[_app]["color"]
	return c


# =====================================================
# ISI APLIKASI
# =====================================================

func _rebuild_tabs() -> void:
	_clear(_tab_box)
	var accent := _accent()
	if _chat_with != "":
		var back := _tab_button("<   " + _chat_with.to_upper(), true, accent)
		back.pressed.connect(_go_back)
		_tab_box.add_child(back)
		return
	var tabs: Array = APPS[_app]["tabs"]
	for i in tabs.size():
		var b := _tab_button(str(tabs[i]), i == _tab, accent)
		b.pressed.connect(_on_tab.bind(i))
		_tab_box.add_child(b)


func _rebuild_content() -> void:
	_clear(_content)
	match _app:
		"catatan":
			_content_catatan()
		"pesan":
			_content_pesan()
		"inventori":
			_content_inventori()
	_scroll.scroll_vertical = 0


func _content_catatan() -> void:
	var accent := _accent()
	if _tab == 0:
		_add_heading("DAFTAR TUGAS", accent)
		if tasks.is_empty() and _objective_override == "":
			_add_empty("Belum ada tugas.")
		var daftar: Array = tasks.duplicate()
		if _objective_override != "":
			daftar.push_front(_objective_override)
		for t in daftar:
			var card := _make_card(accent)
			card.add_child(_label("-  " + str(t), 20, Color(0.88, 0.88, 0.88), true))
			_content.add_child(card)
	else:
		if notes.is_empty():
			_add_heading("CATATAN", accent)
			_add_empty("Belum ada catatan.")
		for n in notes:
			_add_heading(str(n["title"]), accent)
			for p in n["body"]:
				_content.add_child(_label(str(p), 20, Color(0.8, 0.8, 0.8), true))


func _content_pesan() -> void:
	var accent := _accent()
	if _chat_with == "":
		if conversations.is_empty():
			_add_empty("Belum ada pesan.")
			return
		for contact in conversations:
			_content.add_child(_make_chat_row(str(contact), accent))
	else:
		var msgs: Array = conversations.get(_chat_with, [])
		for m in msgs:
			_add_bubble(str(m["text"]), bool(m["me"]), accent)
		_scroll_bottom()


func _make_chat_row(contact: String, accent: Color) -> Button:
	var msgs: Array = conversations[contact]
	var last := ""
	if msgs.size() > 0:
		last = str(msgs[msgs.size() - 1]["text"])

	var row := Button.new()
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size = Vector2(0, _px(100))
	row.add_theme_stylebox_override("normal", _box(Color(0.17, 0.17, 0.17), 14))
	row.add_theme_stylebox_override("hover", _box(Color(0.23, 0.23, 0.23), 14))
	row.add_theme_stylebox_override("pressed", _box(Color(0.12, 0.12, 0.12), 14))
	row.pressed.connect(_open_chat.bind(contact))

	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = _px(20)
	hb.offset_right = -_px(20)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", _px(20))
	row.add_child(hb)

	# Avatar bulat
	var avatar := Panel.new()
	avatar.custom_minimum_size = Vector2(_px(60), _px(60))
	avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	avatar.add_theme_stylebox_override("panel", _box(accent, 30))
	var initial := Label.new()
	initial.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	initial.text = contact.substr(0, 1).to_upper()
	initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	initial.add_theme_font_size_override("font_size", _px(28))
	avatar.add_child(initial)
	hb.add_child(avatar)

	# Nama + pesan terakhir
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_theme_constant_override("separation", _px(4))
	var name_label := _label(contact, 24, Color(0.96, 0.96, 0.96))
	texts.add_child(name_label)
	var last_label := _label(last, 18, Color(0.62, 0.62, 0.62))
	last_label.clip_text = true
	last_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	texts.add_child(last_label)
	hb.add_child(texts)

	# Titik merah kalau ada pesan baru
	if _unread_chats.has(contact):
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(_px(16), _px(16))
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.add_theme_stylebox_override("panel", _box(Color(1, 0.15, 0.15), 8))
		hb.add_child(dot)

	return row


func _open_chat(contact: String) -> void:
	_chat_with = contact
	_unread_chats.erase(contact)
	_refresh_dots()
	_rebuild_tabs()
	_rebuild_content()


func _content_inventori() -> void:
	if items.is_empty():
		_add_empty("Inventori kosong.")
		return
	var accent := _accent()
	for it in items:
		var card := _make_card(accent)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", _px(6))
		card.add_child(v)
		v.add_child(_label(str(it["name"]), 24, Color(0.96, 0.96, 0.96), true))
		var desc := str(it["desc"])
		if desc != "":
			v.add_child(_label(desc, 18, Color(0.65, 0.65, 0.65), true))
		_content.add_child(card)


func _scroll_bottom() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


# =====================================================
# HELPER UI
# =====================================================

func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


# radius dan margin dalam ukuran desain 1080p (otomatis diskalakan)
func _box(color: Color, radius := 0.0, margin := 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(_px(radius) if radius > 0.0 else 0)
	s.set_content_margin_all(_px(margin) if margin > 0.0 else 0)
	return s


# size dalam ukuran desain 1080p. wrap = true hanya untuk teks panjang.
func _label(text: String, size: float, color := Color(0.85, 0.85, 0.85), wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", _px(size))
	l.add_theme_color_override("font_color", color)
	if _font:
		l.add_theme_font_override("font", _font)
	return l


func _make_card(stripe: Color) -> PanelContainer:
	var card := PanelContainer.new()
	var sb := _box(Color(0.17, 0.17, 0.17), 12, 18)
	sb.border_width_left = _px(5)
	sb.border_color = stripe
	card.add_theme_stylebox_override("panel", sb)
	return card


func _add_heading(text: String, accent: Color) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", _px(8))
	box.add_child(_label(text, 28, Color(0.96, 0.96, 0.96)))
	var line := ColorRect.new()
	line.color = accent
	line.custom_minimum_size = Vector2(_px(56), _px(4))
	line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(line)
	_content.add_child(box)


func _add_empty(text: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, _px(60))
	_content.add_child(gap)
	var l := _label(text, 22, Color(0.45, 0.45, 0.45), true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(l)


func _add_bubble(text: String, me: bool, accent: Color) -> void:
	var row := HBoxContainer.new()
	var bg := Color(0.23, 0.23, 0.23)
	if me:
		row.alignment = BoxContainer.ALIGNMENT_END
		bg = accent.darkened(0.2)
	else:
		row.alignment = BoxContainer.ALIGNMENT_BEGIN
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(bg, 18, 18))
	var l := _label(text, 22, Color(0.96, 0.96, 0.96), true)
	l.custom_minimum_size.x = clampf(text.length() * _px(13), _px(60), _px(430))
	panel.add_child(l)
	row.add_child(panel)
	_content.add_child(row)


func _tab_button(text: String, active: bool, accent: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, _px(100))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.content_margin_left = _px(34)
	sb.content_margin_right = _px(34)
	if active:
		sb.border_width_bottom = _px(5)
		sb.border_color = accent.lightened(0.25)
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_font_size_override("font_size", _px(24))
	var c := Color(0.6, 0.6, 0.6)
	if active:
		c = Color(1, 1, 1)
	b.add_theme_color_override("font_color", c)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	if _font:
		b.add_theme_font_override("font", _font)
	return b


# =====================================================
# OBJECTIVE DI KIRI ATAS
# =====================================================

func _build_objective_hud() -> void:
	_hud = Control.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)

	var box := VBoxContainer.new()
	box.position = Vector2(_px(48), _px(40))
	box.custom_minimum_size = Vector2(_px(620), 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", _px(2))
	_hud.add_child(box)

	_hud_title = _label("OBJEKTIF", 18, Color(0.85, 0.25, 0.25))
	_hud_title.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_hud_title.add_theme_constant_override("outline_size", _px(6))
	box.add_child(_hud_title)

	_hud_text = _label("", 26, Color(0.95, 0.93, 0.88), true)
	_hud_text.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_hud_text.add_theme_constant_override("outline_size", _px(8))
	box.add_child(_hud_text)

	_hud.modulate.a = 0.0
	_hud.visible = OBJECTIVE_HUD and not _open


# Teks lama memudar hilang, lalu teks baru memudar muncul.
# Kalau tidak ada objective, tulisan hilang sama sekali.
func _refresh_objective() -> void:
	_hud_dirty = false
	if _hud == null or not is_instance_valid(_hud):
		return
	var target := current_objective()
	if target == _hud_shown:
		return
	_hud_shown = target
	if _hud_tween != null:
		_hud_tween.kill()
	_hud_tween = create_tween()
	_hud_tween.tween_property(_hud, "modulate:a", 0.0, 0.3)
	_hud_tween.tween_callback(func(): _hud_text.text = target)
	if target != "":
		_hud_tween.tween_property(_hud, "modulate:a", 1.0, 0.5)


func _make_blur_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur = 3.0;
uniform float dim = 0.5;
void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, blur).rgb;
	COLOR = vec4(c * (1.0 - dim), 1.0);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	return mat


# =====================================================
# BANGUN UI
# =====================================================

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	# Latar: dunia game memburam dan menggelap
	var blur := ColorRect.new()
	blur.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blur.material = _make_blur_material()
	_root.add_child(blur)

	_build_home()
	_build_app_panel()


func _build_status_bar() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _px(10))

	# Sinyal: 4 batang naik
	var bars := HBoxContainer.new()
	bars.add_theme_constant_override("separation", _px(4))
	bars.custom_minimum_size = Vector2(0, _px(30))
	for i in 4:
		var b := ColorRect.new()
		b.color = Color(0.9, 0.9, 0.9) if i < 3 else Color(0.9, 0.9, 0.9, 0.35)
		b.custom_minimum_size = Vector2(_px(7), _px(10 + i * 6))
		b.size_flags_vertical = Control.SIZE_SHRINK_END
		bars.add_child(b)
	row.add_child(bars)

	var net := _label("4G", 18, Color(0.85, 0.85, 0.85))
	net.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(net)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	var pct := _label("%d%%" % BATTERY_PERCENT, 18, Color(0.85, 0.85, 0.85))
	pct.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pct)

	# Baterai: bingkai + isi + kepala kecil
	var batt := PanelContainer.new()
	batt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0, 0, 0, 0)
	bsb.set_border_width_all(_px(2))
	bsb.border_color = Color(0.9, 0.9, 0.9)
	bsb.set_corner_radius_all(_px(4))
	bsb.set_content_margin_all(_px(3))
	batt.add_theme_stylebox_override("panel", bsb)
	var fill := ColorRect.new()
	fill.color = Color(0.9, 0.9, 0.9)
	fill.custom_minimum_size = Vector2(_px(34.0 * BATTERY_PERCENT / 100.0), _px(12))
	fill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var fill_holder := Control.new()
	fill_holder.custom_minimum_size = Vector2(_px(34), _px(12))
	fill_holder.add_child(fill)
	batt.add_child(fill_holder)
	row.add_child(batt)

	var nub := ColorRect.new()
	nub.color = Color(0.9, 0.9, 0.9)
	nub.custom_minimum_size = Vector2(_px(4), _px(10))
	nub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(nub)

	return row


func _build_home() -> void:
	var left := Control.new()
	left.anchor_bottom = 1.0
	left.offset_right = _left_w
	_root.add_child(left)

	# Latar gelap transparan + garis pembatas tipis di tepi kanan
	var left_bg := ColorRect.new()
	left_bg.color = Color(0, 0, 0, 0.4)
	left_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	left.add_child(left_bg)

	var edge := ColorRect.new()
	edge.color = Color(1, 1, 1, 0.1)
	edge.anchor_left = 1.0
	edge.anchor_right = 1.0
	edge.anchor_bottom = 1.0
	edge.offset_left = -_px(2)
	left.add_child(edge)

	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = _px(44)
	vb.offset_right = -_px(44)
	vb.offset_top = _px(30)
	vb.offset_bottom = -_px(36)
	vb.add_theme_constant_override("separation", _px(6))
	left.add_child(vb)

	vb.add_child(_build_status_bar())

	var top_gap := Control.new()
	top_gap.custom_minimum_size = Vector2(0, _px(30))
	vb.add_child(top_gap)

	var carrier := _label(CARRIER, 26, Color(0.8, 0.8, 0.8))
	carrier.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(carrier)

	_clock_label = _label("00:00", 110, Color(0.97, 0.97, 0.97))
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_clock_label)

	var date := _label(DATE_TEXT, 26, Color(0.8, 0.8, 0.8))
	date.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(date)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, _px(70))
	vb.add_child(gap)

	var center := CenterContainer.new()
	vb.add_child(center)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", _px(90))
	grid.add_theme_constant_override("v_separation", _px(44))
	center.add_child(grid)
	for id in APP_ORDER:
		grid.add_child(_make_app_cell(id))

	var sp1 := Control.new()
	sp1.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sp1)

	var hint := _label("KLIK KANAN: kembali   |   TAB: tutup HP   |   F: senter", 17, Color(0.7, 0.7, 0.7), true)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hint)


func _make_app_cell(id: String) -> Control:
	var def: Dictionary = APPS[id]
	var color: Color = def["color"]
	var isz := _px(112)

	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", _px(12))

	var btn := Button.new()
	btn.custom_minimum_size = Vector2(isz, isz)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.focus_mode = Control.FOCUS_NONE
	btn.text = def["letter"]
	btn.add_theme_font_size_override("font_size", _px(48))
	btn.add_theme_color_override("font_color", Color(1, 1, 1))
	if _font:
		btn.add_theme_font_override("font", _font)

	var icon_path: String = ICON_PATHS.get(id, "")
	if icon_path != "" and ResourceLoader.exists(icon_path):
		btn.text = ""
		btn.icon = load(icon_path) as Texture2D
		btn.expand_icon = true

	var normal := StyleBoxFlat.new()
	normal.bg_color = color
	normal.set_corner_radius_all(isz / 2)
	normal.border_color = Color(1.0, 1.0, 0.75)
	normal.shadow_size = _px(14)
	normal.shadow_color = Color(0, 0, 0, 0.5)
	normal.shadow_offset = Vector2(0, _px(5))
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = color.lightened(0.15)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = color.darkened(0.2)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.pressed.connect(_on_app_pressed.bind(id))
	if id == "senter":
		_senter_style = normal
	cell.add_child(btn)

	# Titik merah notifikasi
	var dsz := _px(22)
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(dsz, dsz)
	dot.size = Vector2(dsz, dsz)
	dot.position = Vector2(isz * 0.72, isz * 0.02)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.add_theme_stylebox_override("panel", _box(Color(1, 0.12, 0.12), 11))
	dot.visible = false
	btn.add_child(dot)
	_dots[id] = dot

	var name_label := _label(str(def["name"]), 22, Color(0.95, 0.95, 0.95))
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cell.add_child(name_label)
	return cell


func _build_app_panel() -> void:
	_app_panel = Control.new()
	_app_panel.anchor_bottom = 1.0
	_app_panel.offset_left = _left_w
	_app_panel.offset_right = _left_w + _app_w
	_root.add_child(_app_panel)

	var bg := ColorRect.new()
	bg.color = Color(0.13, 0.13, 0.13)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_app_panel.add_child(bg)

	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 0)
	_app_panel.add_child(vb)

	# Header: kotak ikon + tab
	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", _box(Color(0.08, 0.08, 0.08)))
	vb.add_child(header)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 0)
	header.add_child(hrow)

	_head_icon_bg = ColorRect.new()
	_head_icon_bg.custom_minimum_size = Vector2(_px(100), _px(100))
	hrow.add_child(_head_icon_bg)

	_head_icon_label = Label.new()
	_head_icon_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_head_icon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_head_icon_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_head_icon_label.add_theme_font_size_override("font_size", _px(44))
	_head_icon_bg.add_child(_head_icon_label)

	_tab_box = HBoxContainer.new()
	_tab_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_box.add_theme_constant_override("separation", 0)
	hrow.add_child(_tab_box)

	# Isi
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(_scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", _px(80))
	margin.add_theme_constant_override("margin_right", _px(80))
	margin.add_theme_constant_override("margin_top", _px(50))
	margin.add_theme_constant_override("margin_bottom", _px(50))
	_scroll.add_child(margin)

	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", _px(22))
	margin.add_child(_content)


# =====================================================
# SUBTITLE DI BAWAH LAYAR
# =====================================================

var _subtitle: Control
var _subtitle_tween: Tween


# Subtitle di bawah layar. who = nama pembicara (boleh kosong).
# duration 0 = otomatis mengikuti panjang teks.
func show_subtitle(text: String, who := "", duration := 0.0) -> void:
	if _subtitle_tween != null:
		_subtitle_tween.kill()
	if _subtitle != null and is_instance_valid(_subtitle):
		_subtitle.queue_free()

	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_subtitle = holder

	# Gradasi gelap di bawah supaya teks selalu terbaca
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.75)])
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
	shade.offset_top = -_px(280)
	shade.offset_bottom = 0
	holder.add_child(shade)

	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	box.offset_left = _px(200)
	box.offset_right = -_px(200)
	box.offset_top = -_px(230)
	box.offset_bottom = -_px(60)
	box.alignment = BoxContainer.ALIGNMENT_END
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", _px(8))
	holder.add_child(box)

	if who != "":
		var name_label := _label(who, 22, Color(0.85, 0.3, 0.3))
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		name_label.add_theme_constant_override("outline_size", _px(6))
		box.add_child(name_label)

	var line := _label(text, 28, Color(0.95, 0.93, 0.88), true)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	line.add_theme_constant_override("outline_size", _px(8))
	line.visible_ratio = 0.0
	box.add_child(line)

	# Muncul memudar, teks diketik, bertahan, lalu memudar hilang
	var hold := duration
	if hold <= 0.0:
		hold = 1.8 + text.length() * 0.05
	holder.modulate.a = 0.0
	_subtitle_tween = create_tween()
	_subtitle_tween.tween_property(holder, "modulate:a", 1.0, 0.2)
	_subtitle_tween.parallel().tween_property(line, "visible_ratio", 1.0, maxf(text.length() * 0.03, 0.01))
	_subtitle_tween.tween_interval(hold)
	_subtitle_tween.tween_property(holder, "modulate:a", 0.0, 0.5)
	_subtitle_tween.tween_callback(holder.queue_free)


# Subtitle langsung hilang (dipotong tiba-tiba, tanpa memudar).
func hide_subtitle() -> void:
	if _subtitle_tween != null:
		_subtitle_tween.kill()
	if _subtitle != null and is_instance_valid(_subtitle):
		_subtitle.queue_free()
	_subtitle = null


# Dipakai script lain (gerbang, kunci, zona tugas): tampil sebagai subtitle tanpa nama.
func show_toast(text: String, duration := 0.0) -> void:
	show_subtitle(text, "", duration)
