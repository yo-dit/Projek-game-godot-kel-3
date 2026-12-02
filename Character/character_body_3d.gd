extends CharacterBody3D

signal health_changed(current: float, maximum: float)
signal stamina_changed(current: float, maximum: float)
signal died

@export_group("Movement")
@export var walk_speed := 2.0
@export var sprint_speed := 3.5
@export var jump_velocity := 0.0
@export var mouse_sensitivity := 0.002

@export_group("Tangga")
@export var max_step_height := 0.35
@export var coyote_time := 0.15

@export_group("Head Bob")
@export var bob_enabled := true
## Seberapa tinggi kamera naik-turun (meter)
@export var bob_amount := 0.04
## Kecepatan ayunan (dikali kecepatan jalan)
@export var bob_frequency := 5.5
## Pengali amplitudo saat sprint
@export var sprint_bob_multiplier := 1.6
@export var bob_smoothing := 10.0

@export_group("Health")
@export var max_health := 100.0
## Regen HP per detik (0 = tidak ada regen)
@export var health_regen := 0.0

@export_group("Stamina")
@export var max_stamina := 100.0
@export var stamina_drain := 20.0       # per detik saat sprint
@export var stamina_regen := 15.0       # per detik saat tidak sprint
@export var stamina_regen_delay := 1.0  # jeda sebelum regen mulai
## Kalau stamina habis, harus pulih sampai nilai ini baru boleh sprint lagi
@export var stamina_recover_threshold := 20.0

@onready var footstep_audio = $FootstepAudio
@onready var footstep_sprint_audio = $FootstepAudioSprint
@onready var head = $head
@onready var camera: Camera3D = $head/Camera3D
@onready var animation_player = $Muryotaisu/AnimationPlayer
@onready var interaction_ray = $head/Camera3D/InteractionRay

var air_time := 0.0

# Head bob
var bob_time := 0.0
var camera_base_pos := Vector3.ZERO

# Health & stamina
var health := 0.0
var stamina := 0.0
var is_sprinting := false
var stamina_exhausted := false
var stamina_regen_timer := 0.0
var is_dead := false


func _ready():
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	add_to_group("player")

	floor_snap_length = max_step_height

	camera_base_pos = camera.position

	health = max_health
	stamina = max_stamina

	if InteractPrompt.instance == null:
		add_child(InteractPrompt.new())

	if OS.is_debug_build() and DevTools.instance == null:
		add_child(DevTools.new())

	if PhoneUI.instance == null:
		add_child(PhoneUI.new())

	# HUD health & stamina
	var hud := PlayerHUD.new()
	add_child(hud)
	hud.setup(self)


func _unhandled_input(event):
	if is_dead:
		return

	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * mouse_sensitivity)

		head.rotate_x(event.relative.y * mouse_sensitivity)

		head.rotation.x = clamp(
			head.rotation.x,
			deg_to_rad(-89),
			deg_to_rad(89)
		)


func _physics_process(delta):

	if is_dead:
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity += get_gravity() * delta
		move_and_slide()
		footstep_audio.stop()
		footstep_sprint_audio.stop()
		return

	# =========================
	# INTERACTION
	# =========================

	if Input.is_action_just_pressed("interact"):
		print("E DITEKAN")

		if interaction_ray.is_colliding():
			var object = interaction_ray.get_collider()

			while object:
				if object.has_method("interact"):
					print("INTERACT DITEMUKAN DI: ", object.name)
					object.interact()
					break

				object = object.get_parent()


	# =========================
	# GRAVITY
	# =========================

	if not is_on_floor():
		velocity += get_gravity() * delta


	# =========================
	# JUMP - SPACE
	# =========================

	if Input.is_action_just_pressed("ui_accept") and is_on_floor():
		velocity.y = jump_velocity


	# =========================
	# WASD
	# =========================

	var input_dir := Input.get_vector(
		"left",
		"right",
		"forward",
		"backward"
	)

	var direction := (
		transform.basis * Vector3(
			-input_dir.x,
			0,
			-input_dir.y
		)
	).normalized()


	# =========================
	# STAMINA + SPEED
	# =========================

	update_stamina(delta, input_dir != Vector2.ZERO)

	var speed := sprint_speed if is_sprinting else walk_speed


	# =========================
	# MOVEMENT
	# =========================

	if direction:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed

	else:
		velocity.x = move_toward(velocity.x, 0, speed * 8 * delta)
		velocity.z = move_toward(velocity.z, 0, speed * 8 * delta)


	# =========================
	# NAIK TANGGA
	# =========================

	if is_on_floor() and velocity.y <= 0.0:
		step_up(Vector3(velocity.x, 0.0, velocity.z) * delta)

	move_and_slide()

	if is_on_floor():
		air_time = 0.0
	else:
		air_time += delta


	# =========================
	# HEALTH REGEN
	# =========================

	if health_regen > 0.0 and health < max_health:
		heal(health_regen * delta)


	# =========================
	# FOOTSTEP
	# =========================

	var sedang_berjalan = (
		is_grounded()
		and Vector2(velocity.x, velocity.z).length() > 0.1
	)

	if sedang_berjalan:

		if is_sprinting:

			if not footstep_sprint_audio.playing:
				footstep_audio.stop()
				footstep_sprint_audio.play()

		else:

			if not footstep_audio.playing:
				footstep_sprint_audio.stop()
				footstep_audio.play()

	else:

		footstep_audio.stop()
		footstep_sprint_audio.stop()


	# =========================
	# HEAD BOB + ANIMATION
	# =========================

	update_head_bob(delta)
	update_animation()


# =====================================
# HEAD BOB
# =====================================

func update_head_bob(delta: float) -> void:
	var target_offset := Vector3.ZERO

	var horizontal_speed := Vector2(velocity.x, velocity.z).length()

	if bob_enabled and is_on_floor() and horizontal_speed > 0.1:
		bob_time += delta * horizontal_speed * bob_frequency

		var amp := bob_amount
		if is_sprinting:
			amp *= sprint_bob_multiplier

		# Vertikal: 1 siklus = 1 langkah. Horizontal: setengah frekuensi (goyang kiri-kanan).
		target_offset.y = sin(bob_time) * amp
		target_offset.x = cos(bob_time * 0.5) * amp * 0.5

	# Lerp supaya kamera mulus kembali ke posisi awal saat berhenti
	camera.position = camera.position.lerp(
		camera_base_pos + target_offset,
		clamp(delta * bob_smoothing, 0.0, 1.0)
	)


# =====================================
# STAMINA
# =====================================

func update_stamina(delta: float, is_moving: bool) -> void:
	var old := stamina

	var wants_sprint := Input.is_action_pressed("sprint") and is_moving
	is_sprinting = wants_sprint and not stamina_exhausted and stamina > 0.0

	if is_sprinting:
		stamina = max(stamina - stamina_drain * delta, 0.0)
		stamina_regen_timer = stamina_regen_delay

		if stamina <= 0.0:
			stamina_exhausted = true
	else:
		stamina_regen_timer -= delta

		if stamina_regen_timer <= 0.0 and stamina < max_stamina:
			stamina = min(stamina + stamina_regen * delta, max_stamina)

	if stamina_exhausted and stamina >= stamina_recover_threshold:
		stamina_exhausted = false

	if not is_equal_approx(old, stamina):
		stamina_changed.emit(stamina, max_stamina)


# =====================================
# HEALTH
# =====================================

func take_damage(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return

	health = max(health - amount, 0.0)
	health_changed.emit(health, max_health)

	if health <= 0.0:
		die()


func heal(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return

	health = min(health + amount, max_health)
	health_changed.emit(health, max_health)


func die() -> void:
	if is_dead:
		return

	is_dead = true
	is_sprinting = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	died.emit()
	print("PLAYER MATI")
	# TODO: tampilkan layar game over / restart scene di sini
	# contoh: get_tree().reload_current_scene()


# =====================================
# TANGGA
# =====================================

func is_grounded() -> bool:
	return is_on_floor() or (air_time < coyote_time and velocity.y <= 0.1)


func step_up(motion: Vector3) -> void:
	if motion.length() < 0.0001:
		return

	# 1. Kalau jalan lurus tidak terhalang, tidak perlu naik.
	if not test_move(global_transform, motion):
		return

	# 2. Ruang di atas kepala harus kosong setinggi max_step_height.
	var lift := Vector3.UP * max_step_height
	if test_move(global_transform, lift):
		return

	# 3. Dari posisi terangkat, jalan ke depan harus bebas.
	var raised := global_transform.translated(lift)
	if test_move(raised, motion):
		return

	# 4. Turun lagi dari titik itu untuk mencari permukaan anak tangga.
	var landing := KinematicCollision3D.new()
	var moved := raised.translated(motion)
	if not test_move(moved, -lift, landing):
		return

	# 5. Permukaannya harus bisa dipijak.
	if landing.get_normal().dot(up_direction) < cos(floor_max_angle):
		return

	var rise := max_step_height - landing.get_travel().length()
	if rise > 0.001:
		global_position.y += rise


# =====================================
# ANIMATION
# =====================================

func update_animation():

	if is_dead:
		animation_player.play("Armature|FaceIdle")
		return

	if velocity.y > 0.1 or not is_grounded():
		animation_player.play("Armature|Jump")
		return

	var horizontal_velocity := Vector2(velocity.x, velocity.z)

	if horizontal_velocity.length() > 0.1:
		animation_player.play("Armature|Walk")

	else:
		animation_player.play("Armature|FaceIdle")
