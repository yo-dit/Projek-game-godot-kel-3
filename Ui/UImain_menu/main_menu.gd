extends Control

@onready var start_button = $MenuOptions/StartButton
@onready var option_button = $MenuOptions/OptionButton
@onready var credit_button = $MenuOptions/CreditButton
@onready var quit_button = $MenuOptions/QuitButton

@onready var credit_menu = $CreditMenu
@onready var option_menu = $OptionMenu

@onready var animation_player = $AnimationPlayer
@onready var BackgroundAnimator = $BackgroundAnimator
@onready var quit_confirmation = $QuitConfirmation

# Audio
@onready var bg_ambience = $BgAmbience
@onready var start_click_sfx = $StartClickSFX
@onready var normal_click_sfx = $NormalClickSFX
@onready var bgm_slider = $OptionMenu/ColorRect/BGMSlider
@onready var sfx_slider = $OptionMenu/ColorRect/SFXSlider

# --- Loading screen ---
const WORLD_PATH := "res://Map/main_world.tscn"
const MIN_LOAD_TIME := 1.0

# Gambar latar dan font untuk layar loading.
const BG_PATH := "res://Ui/assets/bg.png"
const FONT_PATH := "res://Ui/assets/Ghost Shadow.ttf"

var _loading := false
var _load_layer: CanvasLayer
var _load_label: Label
var _load_bar: ProgressBar


func _ready():
	credit_menu.hide()
	option_menu.hide()

	# Jalankan animasi background
	BackgroundAnimator.play("bg_move")

	# Hubungkan tombol
	start_button.pressed.connect(_on_start_pressed)
	option_button.pressed.connect(_on_option_pressed)
	credit_button.pressed.connect(_on_credit_pressed)
	quit_button.pressed.connect(_on_quit_pressed)

	# Hubungkan konfirmasi Quit
	quit_confirmation.confirmed.connect(_on_quit_confirmed)

	# Atur teks dialog
	quit_confirmation.dialog_text = "Are you sure you want to quit?"
	quit_confirmation.ok_button_text = "Yes"
	quit_confirmation.cancel_button_text = "No"

	# Hubungkan slider audio
	bgm_slider.value_changed.connect(_on_bgm_changed)
	sfx_slider.value_changed.connect(_on_sfx_changed)

	# Terapkan volume awal
	_on_bgm_changed(bgm_slider.value)
	_on_sfx_changed(sfx_slider.value)


func _on_start_pressed():
	print("Start ditekan")

	# Cegah tombol kepencet dua kali
	if _loading:
		return
	_loading = true
	start_button.disabled = true

	# SFX Start
	start_click_sfx.play()

	_run_start_sequence()


# Urutan: peringatan -> loading -> cutscene -> game
func _run_start_sequence() -> void:
	var tree := get_tree()

	# Mulai memuat dunia di latar belakang sejak sekarang,
	# jadi sambil pemain membaca peringatan, loading sudah berjalan.
	var err := ResourceLoader.load_threaded_request(WORLD_PATH, "", true)
	if err != OK:
		push_error("load_threaded_request gagal: " + WORLD_PATH)
		_loading = false
		start_button.disabled = false
		return

	# --- 1) Peringatan ---
	var warning := WarningScreen.new()
	tree.root.add_child(warning)
	await warning.covered
	bg_ambience.stop()
	await warning.pages_done

	# --- 2) Layar loading (dibangun di bawah layar peringatan, lalu peringatan memudar) ---
	_build_loading_ui()
	warning.close()

	var progress := []
	var elapsed := 0.0
	var shown := 0.0

	while true:
		await tree.process_frame
		var delta := get_process_delta_time()
		elapsed += delta
		_load_label.text = "LOADING" + ".".repeat(int(elapsed * 2.0) % 4)

		var status := ResourceLoader.load_threaded_get_status(WORLD_PATH, progress)
		if status == ResourceLoader.THREAD_LOAD_FAILED \
		or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_load_label.text = "GAGAL MEMUAT: " + WORLD_PATH
			push_error("Loading gagal: " + WORLD_PATH)
			return

		var target := 0.0
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			target = 1.0
		elif progress.size() > 0:
			target = progress[0]

		shown = move_toward(shown, target, delta * 1.2)
		_load_bar.value = shown * 100.0

		if status == ResourceLoader.THREAD_LOAD_LOADED and shown >= 0.999 and elapsed >= MIN_LOAD_TIME:
			break

	# Buat dunia game di thread latar supaya jendela tidak beku
	_load_label.text = "STARTING"
	var packed := ResourceLoader.load_threaded_get(WORLD_PATH) as PackedScene
	var holder := []
	var task_id := WorkerThreadPool.add_task(func(): holder.append(packed.instantiate()))
	while not WorkerThreadPool.is_task_completed(task_id):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task_id)

	if holder.is_empty():
		_load_label.text = "GAGAL MEMBUAT DUNIA GAME"
		return
	var world: Node = holder[0]

	# --- 3) Cutscene ---
	var cutscene := CutsceneScreen.new()
	tree.root.add_child(cutscene)
	await cutscene.covered

	# Layar sudah tertutup penuh: aman buang loading, sembunyikan menu, pasang dunia.
	# (Cutscene mem-pause game, jadi dunia baru jalan setelah cutscene selesai.)
	_load_layer.queue_free()
	hide()
	tree.root.add_child(world)
	tree.current_scene = world

	# Tunggu cutscene selesai, baru menu dibuang
	await cutscene.finished
	queue_free()


func _build_loading_ui() -> void:
	_load_layer = CanvasLayer.new()
	_load_layer.layer = 100
	add_child(_load_layer)

	var root_ui := Control.new()
	root_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_load_layer.add_child(root_ui)

	# --- Latar ---
	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.02, 0.02)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ui.add_child(bg)

	if BG_PATH != "" and ResourceLoader.exists(BG_PATH):
		var pic := TextureRect.new()
		pic.texture = load(BG_PATH)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.modulate = Color(0.55, 0.6, 0.6)
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root_ui.add_child(pic)

	# Vignette: tepi layar gelap, tengah lebih terang
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.35, 1.0])
	grad.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.95)])
	var vtex := GradientTexture2D.new()
	vtex.gradient = grad
	vtex.fill = GradientTexture2D.FILL_RADIAL
	vtex.fill_from = Vector2(0.5, 0.5)
	vtex.fill_to = Vector2(1.0, 0.5)
	vtex.width = 512
	vtex.height = 512
	var vignette := TextureRect.new()
	vignette.texture = vtex
	vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vignette.stretch_mode = TextureRect.STRETCH_SCALE
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ui.add_child(vignette)

	# --- Susunan: judul di tengah, loading + bar di bawah ---
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 10)
	root_ui.add_child(col)

	var top_gap := Control.new()
	top_gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_gap.size_flags_stretch_ratio = 1.0
	col.add_child(top_gap)

	# Font horor + cadangan font bawaan untuk karakter yang tidak ada di font horor
	var horror_font: Font = null
	if FONT_PATH != "" and ResourceLoader.exists(FONT_PATH):
		var base_font := load(FONT_PATH) as Font
		if base_font != null:
			var fv := FontVariation.new()
			fv.base_font = base_font
			fv.fallbacks = [ThemeDB.fallback_font]
			horror_font = fv

	var title := RichTextLabel.new()
	title.bbcode_enabled = true
	title.fit_content = true
	title.scroll_active = false
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.custom_minimum_size = Vector2(1000, 240)
	title.clip_contents = false
	title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	title.add_theme_font_size_override("normal_font_size", 110)
	title.add_theme_color_override("default_color", Color(0.92, 0.92, 0.9))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	title.add_theme_constant_override("outline_size", 8)
	if horror_font != null:
		title.add_theme_font_override("normal_font", horror_font)
	title.text = "[center][color=#b3121a]D[/color]USAT[color=#b3121a]O[/color]UT[/center]"
	col.add_child(title)

	var mid_gap := Control.new()
	# Jarak tetap antara judul dan tulisan LOADING (ubah angka 40 kalau mau lebih rapat/renggang)
	mid_gap.custom_minimum_size = Vector2(0, 40)
	col.add_child(mid_gap)

	_load_label = Label.new()
	_load_label.text = "LOADING"
	_load_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_load_label.add_theme_font_size_override("font_size", 20)
	_load_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
	if horror_font != null:
		_load_label.add_theme_font_override("font", horror_font)
	col.add_child(_load_label)

	# Progress bar berbingkai
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color(0, 0, 0, 0.35)
	frame_style.set_border_width_all(2)
	frame_style.border_color = Color(0.8, 0.8, 0.8)
	frame_style.set_content_margin_all(4)
	frame.add_theme_stylebox_override("panel", frame_style)
	col.add_child(frame)

	_load_bar = ProgressBar.new()
	_load_bar.custom_minimum_size = Vector2(380, 20)
	_load_bar.max_value = 100.0
	_load_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.82, 0.82, 0.82)
	var empty := StyleBoxEmpty.new()
	_load_bar.add_theme_stylebox_override("fill", fill)
	_load_bar.add_theme_stylebox_override("background", empty)
	frame.add_child(_load_bar)

	var bottom_gap := Control.new()
	bottom_gap.custom_minimum_size = Vector2(0, 70)
	col.add_child(bottom_gap)

	# Judul berdenyut pelan biar terasa hidup
	var pulse := title.create_tween().set_loops()
	pulse.tween_property(title, "modulate:a", 0.8, 1.4)
	pulse.tween_property(title, "modulate:a", 1.0, 1.4)


func _on_option_pressed():
	print("Option ditekan")

	# SFX normal
	normal_click_sfx.play()

	# Kalau Credits sedang terbuka
	if credit_menu.visible:
		animation_player.play("popup_close")
		await animation_player.animation_finished
		credit_menu.hide()

	# Kalau Options sedang terbuka → tutup
	if option_menu.visible:
		animation_player.play("popup_close")
		await animation_player.animation_finished
		option_menu.hide()
	else:
		# Kalau belum terbuka → buka
		option_menu.show()
		animation_player.play("popup_open")


func _on_credit_pressed():
	print("Credit ditekan")

	# SFX normal
	normal_click_sfx.play()

	# Kalau Options sedang terbuka
	if option_menu.visible:
		animation_player.play("popup_close")
		await animation_player.animation_finished
		option_menu.hide()

	# Kalau Credits sedang terbuka → tutup
	if credit_menu.visible:
		animation_player.play("popup_close")
		await animation_player.animation_finished
		credit_menu.hide()
	else:
		# Kalau belum terbuka → buka
		credit_menu.show()
		animation_player.play("popup_open")


func _on_quit_pressed():
	print("Quit ditekan")

	# SFX normal
	normal_click_sfx.play()

	# Tampilkan konfirmasi
	quit_confirmation.popup_centered()


func _on_quit_confirmed():
	print("Quit dikonfirmasi")

	# Keluar dari game
	get_tree().quit()


func _on_bgm_changed(value):
	var bus_index = AudioServer.get_bus_index("BGM")

	if bus_index != -1:
		if value == 0:
			AudioServer.set_bus_volume_db(bus_index, -80)
		else:
			AudioServer.set_bus_volume_db(
				bus_index,
				linear_to_db(value / 100.0)
			)


func _on_sfx_changed(value):
	var bus_index = AudioServer.get_bus_index("SFX")

	if bus_index != -1:
		if value == 0:
			AudioServer.set_bus_volume_db(bus_index, -80)
		else:
			AudioServer.set_bus_volume_db(
				bus_index,
				linear_to_db(value / 100.0)
			)
