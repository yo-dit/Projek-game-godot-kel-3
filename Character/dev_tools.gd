class_name DevTools
extends CanvasLayer

# Alat bantu testing supaya tidak perlu stop-start berulang kali.
#
# Pasang: di script player (_ready), tambahkan
#     if OS.is_debug_build() and DevTools.instance == null:
#         add_child(DevTools.new())
# (OS.is_debug_build() membuat DevTools otomatis hilang di game hasil export.)
#
# Tombol cepat (tanpa membuka panel):
#   F1   buka / tutup panel
#   F2   terbang tembus tembok (WASD, Space naik, Ctrl turun, Shift ngebut)
#   F3   tampilkan FPS dan posisi pemain
#   F4   teleport ke titik tersimpan berikutnya
#   F9   simpan posisi sekarang sebagai titik teleport
#
# Titik teleport disimpan ke file, jadi masih ada walau game ditutup lalu dibuka lagi.

static var instance: DevTools

const SAVE_PATH := "user://dev_tools.json"
const FLY_SPEED := 6.0
const FLY_FAST := 18.0
const TASK_STAIRS := "Pergi ke tangga."

var _u := 1.0
var _open := false
var _fly := false
var _info_on := false
var _prev_mouse := Input.MOUSE_MODE_CAPTURED
var _player: CharacterBody3D
var _points: Dictionary = {}
var _cycle := -1

var _root: Control
var _content: VBoxContainer
var _info: Label
var _name_edit: LineEdit
var _task_edit: LineEdit


func _ready() -> void:
	instance = self
	layer = 200
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = get_parent() as CharacterBody3D
	if _player == null:
		push_error("DevTools: harus dipasang sebagai child dari CharacterBody3D player (fitur teleport dan terbang nonaktif).")
	_u = get_viewport().get_visible_rect().size.y / 1080.0
	_load_points()
	_build_ui()
	_root.visible = false


func _exit_tree() -> void:
	if _fly and _player != null and is_instance_valid(_player):
		_player.set_physics_process(true)
	if instance == self:
		instance = null


func _px(v: float) -> int:
	return maxi(1, roundi(v * _u))


# =====================================================
# INPUT & PROSES
# =====================================================

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_F1:
			get_viewport().set_input_as_handled()
			if _open:
				close_panel()
			else:
				open_panel()
		KEY_F2:
			if not _open and not get_tree().paused:
				get_viewport().set_input_as_handled()
				_set_fly(not _fly)
		KEY_F3:
			get_viewport().set_input_as_handled()
			_info_on = not _info_on
		KEY_F4:
			if not _open and not get_tree().paused:
				get_viewport().set_input_as_handled()
				_cycle_point()
		KEY_F9:
			if not _open and not get_tree().paused:
				get_viewport().set_input_as_handled()
				_save_point("")


func _process(_delta: float) -> void:
	_info.visible = _info_on
	if _info_on and _player != null:
		var p := _player.global_position
		var fly_text := "off"
		if _fly:
			fly_text = "ON"
		_info.text = "FPS %d  |  Pos %.2f, %.2f, %.2f  |  Terbang %s" % [Engine.get_frames_per_second(), p.x, p.y, p.z, fly_text]


func _physics_process(delta: float) -> void:
	if not _fly or _player == null or get_tree().paused:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var inp := Input.get_vector("left", "right", "forward", "backward")
	var forward := -cam.global_transform.basis.z
	var right := cam.global_transform.basis.x
	var dir := forward * (-inp.y) + right * inp.x
	if Input.is_physical_key_pressed(KEY_SPACE):
		dir += Vector3.UP
	if Input.is_physical_key_pressed(KEY_CTRL):
		dir += Vector3.DOWN
	var speed := FLY_SPEED
	if Input.is_physical_key_pressed(KEY_SHIFT):
		speed = FLY_FAST
	_player.global_position += dir.limit_length(1.0) * speed * delta
	_player.velocity = Vector3.ZERO


# =====================================================
# PANEL
# =====================================================

func open_panel() -> void:
	if _open or get_tree().paused:
		return
	_open = true
	_prev_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	_build_content()
	_root.visible = true


func close_panel() -> void:
	if not _open:
		return
	_open = false
	_root.visible = false
	get_tree().paused = false
	Input.mouse_mode = _prev_mouse


func _refresh() -> void:
	call_deferred("_build_content")


# =====================================================
# PEMAIN: terbang, teleport
# =====================================================

func _set_fly(on: bool) -> void:
	if _player == null:
		return
	_fly = on
	_player.set_physics_process(not on)
	_player.velocity = Vector3.ZERO
	if on:
		# Hentikan bunyi langkah yang mungkin sedang berputar
		for n in ["footstep_audio", "footstep_sprint_audio"]:
			var a: Variant = _player.get(n)
			if a != null and a.has_method("stop"):
				a.stop()


func _teleport(pos: Vector3, yaw := NAN) -> void:
	if _player == null:
		return
	_player.global_position = pos
	_player.velocity = Vector3.ZERO
	if not is_nan(yaw):
		_player.rotation.y = yaw
	if _open:
		close_panel()


func _teleport_node(node: Node3D, offset: Vector3) -> void:
	if node != null and is_instance_valid(node):
		_teleport(node.global_position + offset)


func _teleport_saved(pname: String) -> void:
	if not _points.has(pname):
		return
	var d: Dictionary = _points[pname]
	var a: Array = d["p"]
	_teleport(Vector3(a[0], a[1], a[2]), float(d.get("y", 0.0)))


func _cycle_point() -> void:
	if _points.is_empty():
		return
	var keys := _points.keys()
	_cycle = (_cycle + 1) % keys.size()
	_teleport_saved(str(keys[_cycle]))
	_say("Teleport: " + str(keys[_cycle]))


func _save_point(pname: String) -> void:
	if _player == null:
		return
	if pname.strip_edges() == "":
		pname = "Titik %d" % (_points.size() + 1)
	var p := _player.global_position
	_points[pname] = {"p": [p.x, p.y, p.z], "y": _player.rotation.y}
	_save_points()
	_say("Titik disimpan: " + pname)


func _delete_point(pname: String) -> void:
	_points.erase(pname)
	_save_points()
	_refresh()


func _load_points() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var data: Variant = JSON.parse_string(f.get_as_text())
	if data is Dictionary:
		_points = data


func _save_points() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(_points))


# Pesan kecil konfirmasi (lewat subtitle HP kalau ada, kalau tidak ke Output)
func _say(text: String) -> void:
	var hp := PhoneUI.instance
	if hp != null and hp.has_method("show_subtitle"):
		hp.show_subtitle(text, "DEV", 1.2)
	else:
		print("[DEV] ", text)


# =====================================================
# AKSI DARI PANEL
# =====================================================

func _on_toggle_fly() -> void:
	_set_fly(not _fly)
	_refresh()


func _on_toggle_info() -> void:
	_info_on = not _info_on
	_refresh()


func _on_flashlight() -> void:
	if PhoneUI.instance != null:
		PhoneUI.instance.toggle_flashlight()


func _on_reload_scene() -> void:
	# Mulai ulang dunia dari awal TANPA melewati menu, warning, dan cutscene
	get_tree().paused = false
	Input.mouse_mode = _prev_mouse
	get_tree().reload_current_scene()


func _on_save_from_panel() -> void:
	var n := ""
	if _name_edit != null:
		n = _name_edit.text
	_save_point(n)
	_refresh()


func _complete_task(t: String) -> void:
	if PhoneUI.instance != null:
		PhoneUI.instance.complete_task(t)
	_refresh()


func _on_add_task() -> void:
	if PhoneUI.instance != null and _task_edit != null and _task_edit.text.strip_edges() != "":
		PhoneUI.instance.add_task(_task_edit.text.strip_edges())
	_refresh()


func _on_reset_tasks() -> void:
	var hp := PhoneUI.instance
	if hp == null:
		return
	hp.tasks.clear()
	hp.tasks.append(TASK_STAIRS)
	# Gerbang boleh menambahkan tugas "cari kunci" lagi
	for g in _scan()["gates"]:
		if g.get("_tugas_cari_ditambah") != null:
			g.set("_tugas_cari_ditambah", false)
	_refresh()


func _has_task(t: String) -> bool:
	if PhoneUI.instance == null:
		return false
	for x in PhoneUI.instance.tasks:
		if str(x) == t:
			return true
	return false


func _gate_unlock(g: Node) -> void:
	if is_instance_valid(g):
		g.call("buka_kunci")
	_refresh()


func _gate_lock(g: Node) -> void:
	if is_instance_valid(g):
		g.call("kunci")
	_refresh()


func _gate_task(g: Node) -> void:
	if not is_instance_valid(g):
		return
	var t := _prop_s(g, "tugas_cari_kunci")
	if t != "" and PhoneUI.instance != null:
		if not _has_task(t):
			PhoneUI.instance.add_task(t)
		g.set("_tugas_cari_ditambah", true)
	_refresh()


func _give_key(key_id: String) -> void:
	if PhoneUI.instance != null and key_id != "":
		PhoneUI.instance.add_item(key_id, "Dari DevTools")
	_refresh()


func _unlock_all() -> void:
	for g in _scan()["gates"]:
		g.call("buka_kunci")
	_refresh()


func _give_all_keys() -> void:
	for g in _scan()["gates"]:
		var kid := _prop_s(g, "id_kunci")
		if kid != "" and PhoneUI.instance != null:
			PhoneUI.instance.add_item(kid, "Dari DevTools")
	_refresh()


func _clear_items() -> void:
	if PhoneUI.instance != null:
		PhoneUI.instance.items.clear()
	_refresh()


func _pen_call(pen: Node, method: String) -> void:
	if is_instance_valid(pen):
		pen.call(method)
	_refresh()


func _test_subtitle() -> void:
	if PhoneUI.instance != null:
		PhoneUI.instance.show_subtitle("Ini contoh subtitle Sinta untuk mengetes tampilan.", "Sinta")
	close_panel()


func _test_message() -> void:
	if PhoneUI.instance != null:
		PhoneUI.instance.add_message("Dina", "Woi, lu di mana? Cepetan balik.")
	_refresh()


# =====================================================
# SCAN SCENE
# =====================================================

func _scan() -> Dictionary:
	var out := {"gates": [], "zones": [], "pens": [], "keys": []}
	var root := get_tree().current_scene
	if root == null:
		root = get_tree().root
	_walk(root, out)
	return out


func _walk(n: Node, out: Dictionary) -> void:
	if n == self:
		return
	if n.has_method("buka_kunci") and n.has_method("kunci"):
		out["gates"].append(n)
	elif n is ObjectiveZone:
		out["zones"].append(n)
	elif n is PenampakanUKS:
		out["pens"].append(n)
	elif n is KunciPickup:
		out["keys"].append(n)
	for c in n.get_children():
		_walk(c, out)


func _prop_s(n: Node, prop: String) -> String:
	var v: Variant = n.get(prop)
	if v == null:
		return ""
	return str(v)


# =====================================================
# ISI PANEL
# =====================================================

func _build_content() -> void:
	if _content == null:
		return
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()

	var scan := _scan()
	var gates: Array = scan["gates"]
	var zones: Array = scan["zones"]
	var pens: Array = scan["pens"]
	var keys: Array = scan["keys"]
	var hp := PhoneUI.instance

	# --- PEMAIN ---
	_add_header("PEMAIN")
	var fly_text := "off"
	if _fly:
		fly_text = "ON"
	_content.add_child(_row([
		_btn("Terbang: %s  [F2]" % fly_text, _on_toggle_fly),
		_btn("Senter  [F]", _on_flashlight),
	]))
	_content.add_child(_row([
		_btn("FPS / posisi  [F3]", _on_toggle_info),
		_btn("Ulang scene (tanpa intro)", _on_reload_scene, Color(0.45, 0.18, 0.18)),
	]))

	# --- TELEPORT ---
	_add_header("TELEPORT")
	_name_edit = _line_edit("Nama titik (kosong = otomatis)")
	_content.add_child(_name_edit)
	_content.add_child(_btn("Simpan posisi sekarang  [F9]", _on_save_from_panel, Color(0.16, 0.36, 0.22)))
	for pname in _points:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", _px(6))
		var go := _btn("> " + str(pname), _teleport_saved.bind(str(pname)))
		go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(go)
		var del := _btn("X", _delete_point.bind(str(pname)), Color(0.45, 0.18, 0.18))
		del.custom_minimum_size.x = _px(48)
		row.add_child(del)
		_content.add_child(row)
	for z in zones:
		_content.add_child(_btn("Zona tugas: " + str(z.name), _teleport_node.bind(z, Vector3(0, 0.6, 0))))
	for p in pens:
		var lihat := p.get_node_or_null("ZonaLihat") as Node3D
		var gadis := p.get_node_or_null("Gadis") as Node3D
		if lihat != null:
			_content.add_child(_btn("UKS: zona lihat", _teleport_node.bind(lihat, Vector3(0, 0.6, 0))))
		if gadis != null:
			_content.add_child(_btn("UKS: dekat kasur", _teleport_node.bind(gadis, Vector3(0, 1.0, 1.2))))
	for g in gates:
		_content.add_child(_btn("Gerbang: " + str(g.name), _teleport_node.bind(g, Vector3(0, 1.0, 1.5))))
	for k in keys:
		_content.add_child(_btn("Kunci: " + str(k.name), _teleport_node.bind(k, Vector3(0, 0.8, 0.8))))

	# --- TUGAS ---
	_add_header("TUGAS (HP)")
	if hp == null:
		_content.add_child(_label("PhoneUI belum ada.", 18, Color(0.8, 0.5, 0.5)))
	else:
		for t in hp.tasks:
			var trow := HBoxContainer.new()
			trow.add_theme_constant_override("separation", _px(6))
			var tl := _label(str(t), 18, Color(0.9, 0.9, 0.9), true)
			tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tl.custom_minimum_size.x = _px(280)
			trow.add_child(tl)
			var done := _btn("Selesai", _complete_task.bind(str(t)), Color(0.16, 0.36, 0.22))
			done.custom_minimum_size.x = _px(110)
			trow.add_child(done)
			_content.add_child(trow)
		if hp.tasks.is_empty():
			_content.add_child(_label("(tidak ada tugas)", 18, Color(0.55, 0.55, 0.55)))
		_task_edit = _line_edit("Tugas baru...")
		_content.add_child(_task_edit)
		_content.add_child(_row([
			_btn("Tambah tugas", _on_add_task),
			_btn("Reset tugas ke awal", _on_reset_tasks),
		]))

	# --- GERBANG & KUNCI ---
	_add_header("GERBANG & KUNCI")
	_content.add_child(_row([
		_btn("Buka semua gembok", _unlock_all),
		_btn("Beri semua kunci", _give_all_keys),
	]))
	_content.add_child(_btn("Kosongkan inventori", _clear_items))
	for g in gates:
		var gid := _prop_s(g, "id_kunci")
		var locked := _prop_s(g, "terkunci") == "true"
		if gid == "" and not locked:
			continue
		var state := "terbuka"
		if locked:
			state = "TERKUNCI"
		_content.add_child(_label("%s  [%s]" % [str(g.name), state], 19, Color(0.95, 0.85, 0.5)))
		var buttons: Array = [
			_btn("Buka gembok", _gate_unlock.bind(g)),
			_btn("Kunci", _gate_lock.bind(g)),
		]
		if gid != "":
			buttons.append(_btn("Beri kunci", _give_key.bind(gid)))
		if _prop_s(g, "tugas_cari_kunci") != "":
			buttons.append(_btn("Tugas", _gate_task.bind(g)))
		_content.add_child(_row(buttons))

	# --- PENAMPAKAN UKS ---
	if not pens.is_empty():
		_add_header("PENAMPAKAN UKS")
		for p in pens:
			_content.add_child(_row([
				_btn("Muncul", _pen_call.bind(p, "paksa_muncul")),
				_btn("Hilang", _pen_call.bind(p, "paksa_hilang")),
				_btn("Reset", _pen_call.bind(p, "reset_event")),
			]))

	# --- TES TAMPILAN ---
	_add_header("TES TAMPILAN")
	_content.add_child(_row([
		_btn("Tes subtitle", _test_subtitle),
		_btn("Pesan baru (HP)", _test_message),
	]))

	_content.add_child(_btn("Tutup panel  [F1]", close_panel, Color(0.3, 0.3, 0.36)))


# =====================================================
# HELPER UI
# =====================================================

func _box(color: Color, radius := 0.0, margin := 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(_px(radius) if radius > 0.0 else 0)
	s.set_content_margin_all(_px(margin) if margin > 0.0 else 0)
	return s


func _label(text: String, size: float, color := Color(0.9, 0.9, 0.9), wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", _px(size))
	l.add_theme_color_override("font_color", color)
	return l


func _add_header(text: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, _px(8))
	_content.add_child(gap)
	_content.add_child(_label(text, 20, Color(0.45, 0.85, 0.55)))
	var line := ColorRect.new()
	line.color = Color(0.45, 0.85, 0.55, 0.5)
	line.custom_minimum_size = Vector2(0, _px(2))
	_content.add_child(line)


func _btn(text: String, cb: Callable, color := Color(0.2, 0.22, 0.3)) -> Button:
	var b := Button.new()
	b.text = text
	b.clip_text = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, _px(42))
	b.add_theme_font_size_override("font_size", _px(19))
	b.add_theme_stylebox_override("normal", _box(color, 6, 8))
	b.add_theme_stylebox_override("hover", _box(color.lightened(0.18), 6, 8))
	b.add_theme_stylebox_override("pressed", _box(color.darkened(0.25), 6, 8))
	b.pressed.connect(cb)
	return b


func _row(children: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _px(6))
	for c in children:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(c)
	return row


func _line_edit(placeholder: String) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(0, _px(42))
	e.add_theme_font_size_override("font_size", _px(19))
	e.add_theme_stylebox_override("normal", _box(Color(0.1, 0.11, 0.15), 6, 8))
	e.add_theme_stylebox_override("focus", _box(Color(0.12, 0.14, 0.2), 6, 8))
	return e


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# Label info FPS / posisi di kanan atas (selalu terlihat saat F3 aktif)
	_info = Label.new()
	_info.anchor_left = 1.0
	_info.anchor_right = 1.0
	_info.offset_left = -_px(760)
	_info.offset_right = -_px(14)
	_info.offset_top = _px(10)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info.add_theme_font_size_override("font_size", _px(20))
	_info.add_theme_color_override("font_color", Color(0.6, 1.0, 0.7))
	_info.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_info.add_theme_constant_override("outline_size", _px(6))
	_info.visible = false
	add_child(_info)

	# Panel di sisi kanan
	var panel := Control.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -_px(560)
	_root.add_child(panel)

	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.07, 0.09, 0.95)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(bg)

	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = _px(18)
	vb.offset_right = -_px(18)
	vb.offset_top = _px(14)
	vb.offset_bottom = -_px(14)
	vb.add_theme_constant_override("separation", _px(8))
	panel.add_child(vb)

	vb.add_child(_label("DEV TOOLS", 28, Color(0.95, 0.95, 0.95)))
	vb.add_child(_label("F1 panel | F2 terbang | F3 info | F4 titik berikutnya | F9 simpan titik", 15, Color(0.6, 0.6, 0.65), true))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", _px(8))
	scroll.add_child(_content)
