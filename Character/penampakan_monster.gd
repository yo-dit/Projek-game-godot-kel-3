class_name PenampakanMonster
extends Node3D
# Jumpscare monster. Tanpa syarat, bisa terjadi kapan saja.
#
# Alur:
#   1. Monster berdiri jauh dengan animasi IDLE.
#   2. Pemain mulai MELIHAT bayangannya -> dialog (isi sendiri) -> objective sementara
#      "dekati sosok itu".
#   3. Pemain berjalan mendekat -> layar makin gelap & rusak seperti TV (glitch, noise, kedip).
#   4. Pemain mencapai titik serang -> monster LANGSUNG menerjang dengan animasi serbu,
#      kamera menghadap wajahnya, jumpscare.
#   5. Layar hitam sekejap, monster hilang, pemain bebas lagi.
#
# PASANG: pasang script ini di node ROOT-nya (Node3D yang punya child MonsterPSX).
# Nama animasi dilihat di panel Animation (mis. "MonsterPSX_Rig|Idle_Watchful").

signal terlihat
signal mulai_serang
signal selesai

@export_group("Model")
# Kosong = otomatis memakai child Node3D pertama (MonsterPSX).
@export var model: Node3D
@export var putar_model_derajat := 0.0       # ubah ke 180 kalau modelnya membelakangi pemain
@export var hadap_pemain := true             # monster pelan-pelan menoleh ke pemain

@export_group("Animasi")
@export var animasi_idle := "MonsterPSX_Rig|Idle_Watchful"
@export var animasi_serbu := "MonsterPSX_Rig|Run_Frantic"     # saat berlari/berjalan ke pemain (ganti ke Walk_Nervous kalau mau jalan)
@export var animasi_serang := "MonsterPSX_Rig|Attack_Lunge"   # saat sudah di depan pemain

@export_group("Terlihat")
@export var jarak_lihat := 30.0              # jarak maksimal yang dianggap "melihat"
@export var sudut_lihat := 35.0              # derajat dari tengah layar
@export var lama_lihat_min := 0.3            # harus terlihat sebesar ini (detik) agar terpicu
@export var cek_halangan := true             # dinding di antara pemain dan monster = tidak terlihat
@export var grup_pemain := ""

@export_group("Dialog saat terlihat")
# Format "Nama: teks". Jumlah bebas. Baris TODO dilewati.
@export var dialog: Array[String] = [
	"Sinta: TODO isi dialog saat melihat bayangan.",
]
@export var dialog_klik := true
@export var lama_per_baris := 0.0
@export var kunci_saat_dialog := true
@export var jeda_sebelum_dialog := 0.5

@export_group("Objective sementara")
@export var objective_sementara := "Dekati sosok itu."

@export_group("Layar rusak (saat mendekat)")
@export var jarak_mulai_gelap := 14.0        # mulai gelap dari jarak ini
@export var jarak_serang := 4.0              # sampai jarak ini = monster menerjang
@export var kekuatan_efek := 1.0             # 1 = normal, 0.5 = lebih ringan
@export var lapisan_efek := 80               # CanvasLayer (di bawah HP/objective yang 90)

@export_group("Serangan")
@export var kecepatan_serbu := 9.0           # meter per detik
@export var jarak_berhenti := 0.9            # monster berhenti sejauh ini di depan pemain
@export var lama_jumpscare := 1.6            # detik berdiri di depan wajah sebelum layar hitam
@export var tinggi_pandang := 1.6            # cadangan kalau tulang kepala tak ketemu
@export var pandang_ke_kepala := true
@export var naik_ke_wajah := 0.1
@export var kecepatan_kamera := 10.0         # makin besar makin cepat kamera menoleh
@export var guncang_kamera := true
@export var kekuatan_guncang := 0.05
@export var kejutan_fov := true
@export var lama_hitam := 0.5                # layar hitam setelah jumpscare
@export var monster_hilang_setelah := true

@export_group("Setelahnya")
@export var dialog_setelah: Array[String] = []
@export var tugas_setelah := ""

@export_group("Suara")
@export var sfx_mencekam: AudioStream        # diputar berulang saat mendekat, makin keras makin dekat
@export var sfx_jumpscare: AudioStream
@export var volume_jumpscare_db := 0.0
@export var sfx_tambahan: Array[AudioStream] = []

enum {TUNGGU, DIALOG, DEKATI, SERANG, BERES}

var _fase := TUNGGU
var _model: Node3D
var _awal := Vector3.ZERO
var _lihat_waktu := 0.0
var _ap: AnimationPlayer
var _skeleton: Skeleton3D
var _tulang := -1
var _layer: CanvasLayer
var _mat: ShaderMaterial
var _loop_audio: AudioStreamPlayer
var _ikuti := false


func _ready() -> void:
	_model = model
	if _model == null:
		for c in get_children():
			if c is Node3D:
				_model = c
				break
	if _model == null:
		push_warning("PenampakanMonster: tidak ada model. Isi kolom Model atau jadikan model child node ini.")
		set_physics_process(false)
		return
	_awal = _model.global_position
	var aps := _model.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		_ap = aps[0] as AnimationPlayer
	_cari_tulang_kepala()
	_putar(animasi_idle)
	print("PenampakanMonster: siap. Model=%s, posisi=%s, kelihatan=%s, AnimationPlayer=%s, anim idle ada=%s, tulang kepala=%s" % [
		_model.name, _model.global_position, _model.is_visible_in_tree(), _ap != null,
		_ap != null and _ap.has_animation(animasi_idle), _tulang >= 0])


var _lapor := 0.0


func _physics_process(delta: float) -> void:
	# Cek (hapus kalau sudah tidak perlu): tiap 3 detik tulis jarak pemain & kondisi lihat
	_lapor += delta
	if _lapor >= 3.0 and _fase == TUNGGU:
		_lapor = 0.0
		print("PenampakanMonster: jarak=%.1f m, kelihatan=%s, posisi monster=%s" % [_jarak_datar(), _sedang_dilihat(), _model.global_position])
	match _fase:
		TUNGGU:
			_hadap_pelan(delta)
			if _sedang_dilihat():
				_lihat_waktu += delta
				if _lihat_waktu >= lama_lihat_min:
					_fase = DIALOG
					_mulai_dialog()
			else:
				_lihat_waktu = 0.0
		DEKATI:
			_hadap_pelan(delta)
			_perbarui_dekat()
		SERANG:
			pass


func _process(delta: float) -> void:
	if _ikuti:
		_ikuti_kamera(delta)


# =====================================================
# TERLIHAT
# =====================================================

func _sedang_dilihat() -> bool:
	var rig := _ambil_rig()
	if rig.is_empty():
		return false
	var cam: Camera3D = rig["cam"]
	var target := _titik_wajah()
	var ke := target - cam.global_position
	var jarak := ke.length()
	if jarak > jarak_lihat or jarak < 0.1:
		return false
	var maju := -cam.global_transform.basis.z
	var sudut := rad_to_deg(maju.angle_to(ke.normalized()))
	if sudut > sudut_lihat:
		return false
	if cek_halangan:
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, target)
		q.exclude = [(rig["body"] as CollisionObject3D).get_rid()]
		q.collide_with_areas = false
		var hasil := get_world_3d().direct_space_state.intersect_ray(q)
		if not hasil.is_empty():
			return false
	return true


func _mulai_dialog() -> void:
	terlihat.emit()
	if kunci_saat_dialog:
		_kunci(true)
	await get_tree().create_timer(jeda_sebelum_dialog).timeout
	await _mainkan_dialog(dialog)
	if kunci_saat_dialog:
		_kunci(false)
	var hp := PhoneUI.instance
	if hp != null and objective_sementara.strip_edges() != "":
		hp.set_objective_override(objective_sementara)
	_siapkan_efek()
	_fase = DEKATI


# =====================================================
# MENDEKAT: layar rusak
# =====================================================

func _jarak_datar() -> float:
	var rig := _ambil_rig()
	if rig.is_empty():
		return 999.0
	var b: Node3D = rig["body"]
	var d := b.global_position - _awal
	return Vector2(d.x, d.z).length()


func _perbarui_dekat() -> void:
	var d := _jarak_datar()
	var rentang := maxf(jarak_mulai_gelap - jarak_serang, 0.01)
	var t := clampf((jarak_mulai_gelap - d) / rentang, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	if _mat != null:
		_mat.set_shader_parameter("intensity", t * kekuatan_efek)
	if _loop_audio != null:
		_loop_audio.volume_db = lerpf(-40.0, 0.0, t)
	if d <= jarak_serang:
		_fase = SERANG
		_serang()


func _siapkan_efek() -> void:
	if _layer != null:
		return
	_layer = CanvasLayer.new()
	_layer.layer = lapisan_efek
	var kotak := ColorRect.new()
	kotak.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	kotak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = _KODE_SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("intensity", 0.0)
	_mat.set_shader_parameter("flash", 0.0)
	kotak.material = _mat
	_layer.add_child(kotak)
	add_child(_layer)
	if sfx_mencekam != null:
		_loop_audio = AudioStreamPlayer.new()
		_loop_audio.stream = sfx_mencekam
		_loop_audio.volume_db = -40.0
		if AudioServer.get_bus_index("SFX") != -1:
			_loop_audio.bus = "SFX"
		add_child(_loop_audio)
		_loop_audio.finished.connect(func():
			if is_instance_valid(_loop_audio) and _fase == DEKATI:
				_loop_audio.play())
		_loop_audio.play()


const _KODE_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float intensity = 0.0;
uniform float flash = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float t = TIME;
	// garis horizontal bergeser (glitch TV rusak)
	float band = floor(uv.y * 40.0);
	float g = step(0.985 - intensity * 0.08, hash(vec2(band, floor(t * 12.0))));
	uv.x += (hash(vec2(band, t)) - 0.5) * 0.07 * g * intensity;
	vec3 col = texture(screen_tex, uv).rgb;
	col.r = texture(screen_tex, uv + vec2(0.005 * intensity, 0.0)).r;
	col.b = texture(screen_tex, uv - vec2(0.005 * intensity, 0.0)).b;
	// garis scan
	float scan = sin(uv.y * 900.0) * 0.5 + 0.5;
	col *= 1.0 - scan * 0.25 * intensity;
	// bintik noise
	float n = hash(uv * vec2(640.0, 360.0) + t);
	col = mix(col, vec3(n), 0.25 * intensity * intensity);
	// tepi layar menggelap
	float v = smoothstep(0.2, 0.9, distance(SCREEN_UV, vec2(0.5)));
	col *= 1.0 - v * intensity * 1.1;
	col *= 1.0 - intensity * 0.55;
	// kedip hitam
	float k = step(0.96 - intensity * 0.1, hash(vec2(floor(t * 9.0), 3.0)));
	col *= 1.0 - k * intensity * 0.85;
	col *= 1.0 - flash;
	COLOR = vec4(col, 1.0);
}
"""


# =====================================================
# SERANGAN
# =====================================================

func _serang() -> void:
	mulai_serang.emit()
	var hp := PhoneUI.instance
	if hp != null:
		hp.clear_objective_override()
	_kunci(true)
	if _loop_audio != null:
		_loop_audio.stop()
	var rig := _ambil_rig()
	var pemain: Node3D = rig["body"]

	# Titik berhenti: di depan pemain, di garis menuju monster
	var arah := _awal - pemain.global_position
	arah.y = 0.0
	arah = arah.normalized() if arah.length() > 0.01 else Vector3.FORWARD
	var tujuan := pemain.global_position + arah * jarak_berhenti
	tujuan.y = _awal.y
	var mulai := _model.global_position
	var jarak := Vector2(tujuan.x - mulai.x, tujuan.z - mulai.z).length()
	var durasi := clampf(jarak / maxf(kecepatan_serbu, 0.1), 0.2, 3.0)

	_hadap(pemain.global_position)
	_putar(animasi_serbu)
	_bunyi(sfx_jumpscare, volume_jumpscare_db)
	for extra in sfx_tambahan:
		_bunyi(extra)
	_efek_kamera()
	if _mat != null:
		_mat.set_shader_parameter("intensity", 1.0 * kekuatan_efek)
	_ikuti = true

	var tw := create_tween()
	tw.tween_method(func(p: float):
		_model.global_position = mulai.lerp(tujuan, p)
		_hadap(pemain.global_position), 0.0, 1.0, durasi)
	await tw.finished

	_model.global_position = tujuan
	_hadap(pemain.global_position)
	_putar(animasi_serang)
	await get_tree().create_timer(lama_jumpscare).timeout

	# Layar hitam sekejap, monster hilang
	_ikuti = false
	if _mat != null:
		_mat.set_shader_parameter("flash", 1.0)
	await get_tree().create_timer(lama_hitam).timeout
	if monster_hilang_setelah:
		_model.visible = false
	else:
		_putar(animasi_idle)
	if _layer != null:
		_layer.queue_free()
		_layer = null
		_mat = null
	_fase = BERES
	await _mainkan_dialog(dialog_setelah)
	_kunci(false)
	if hp != null and tugas_setelah.strip_edges() != "":
		hp.add_task(tugas_setelah)
	selesai.emit()


func _ikuti_kamera(dt: float) -> void:
	var rig := _ambil_rig()
	if rig.is_empty():
		return
	var cam: Camera3D = rig["cam"]
	var head: Node3D = rig["head"]
	var body: CharacterBody3D = rig["body"]
	var sudut := _hitung_sudut(cam, head, body, cam.global_position, _titik_wajah())
	var k := clampf(kecepatan_kamera * dt, 0.0, 1.0)
	var yaw_akhir := body.rotation.y + wrapf(sudut.x - body.rotation.y, -PI, PI)
	body.rotation.y = lerp_angle(body.rotation.y, yaw_akhir, k)
	head.rotation.x = lerpf(head.rotation.x, sudut.y, k)


func _efek_kamera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if guncang_kamera and kekuatan_guncang > 0.0:
		var tw := create_tween()
		tw.tween_method(func(t: float):
			var k := kekuatan_guncang * (1.0 - t)
			cam.h_offset = randf_range(-k, k)
			cam.v_offset = randf_range(-k, k), 0.0, 1.0, 1.0)
		tw.tween_callback(func():
			cam.h_offset = 0.0
			cam.v_offset = 0.0)
	if kejutan_fov:
		var fov0 := cam.fov
		var tw2 := create_tween()
		tw2.tween_property(cam, "fov", fov0 * 0.8, 0.12)
		tw2.tween_property(cam, "fov", fov0, 0.6).set_trans(Tween.TRANS_SINE)


# =====================================================
# DIALOG, ANIMASI, KAMERA, PEMAIN
# =====================================================

func _mainkan_dialog(baris: Array[String]) -> void:
	var hp := PhoneUI.instance
	for b in baris:
		var teks := b.strip_edges()
		if teks == "" or teks.begins_with("TODO") or teks.find(": TODO") > 0:
			continue
		var siapa := ""
		var i := teks.find(": ")
		if i > 0 and i <= 20:
			siapa = teks.left(i)
			teks = teks.substr(i + 2)
		if dialog_klik:
			var d := DialogKlik.tampil(self, teks, siapa)
			await d.selesai
			continue
		var tahan := lama_per_baris
		if tahan <= 0.0:
			tahan = 1.8 + teks.length() * 0.05
		if hp != null and hp.has_method("show_subtitle"):
			hp.show_subtitle(teks, siapa, tahan)
		else:
			print("%s: %s" % [siapa, teks])
		await get_tree().create_timer(tahan + 0.9).timeout


func _putar(nama: String) -> void:
	if nama == "" or _ap == null:
		return
	if not _ap.has_animation(nama):
		push_warning("PenampakanMonster: animasi '%s' tidak ada. Yang tersedia: %s" % [nama, _ap.get_animation_list()])
		return
	if nama == animasi_idle or nama == animasi_serbu:
		_ap.get_animation(nama).loop_mode = Animation.LOOP_LINEAR
	if _ap.current_animation != nama or not _ap.is_playing():
		_ap.play(nama)


func _hadap(titik: Vector3) -> void:
	var d := titik - _model.global_position
	if Vector2(d.x, d.z).length() < 0.01:
		return
	_model.global_rotation.y = atan2(d.x, d.z) + deg_to_rad(putar_model_derajat)


func _hadap_pelan(dt: float) -> void:
	if not hadap_pemain:
		return
	var rig := _ambil_rig()
	if rig.is_empty():
		return
	var p: Node3D = rig["body"]
	var d := p.global_position - _model.global_position
	if Vector2(d.x, d.z).length() < 0.01:
		return
	var target := atan2(d.x, d.z) + deg_to_rad(putar_model_derajat)
	_model.global_rotation.y = lerp_angle(_model.global_rotation.y, target, clampf(2.0 * dt, 0.0, 1.0))


func _cari_tulang_kepala() -> void:
	_skeleton = null
	_tulang = -1
	for n in _model.find_children("*", "Skeleton3D", true, false):
		var sk := n as Skeleton3D
		for i in sk.get_bone_count():
			var nama := sk.get_bone_name(i).to_lower()
			if ":" in nama:
				nama = nama.get_slice(":", nama.get_slice_count(":") - 1)
			if nama == "head" or nama.ends_with("_head") or nama == "kepala":
				_skeleton = sk
				_tulang = i
				return
		for i in sk.get_bone_count():
			var nama2 := sk.get_bone_name(i).to_lower()
			if "head" in nama2 and not ("top" in nama2 or "end" in nama2):
				_skeleton = sk
				_tulang = i
				return


func _titik_wajah() -> Vector3:
	if pandang_ke_kepala and _skeleton != null and is_instance_valid(_skeleton) and _tulang >= 0:
		var pos := (_skeleton.global_transform * _skeleton.get_bone_global_pose(_tulang)).origin
		return pos + Vector3.UP * naik_ke_wajah
	return _model.global_position + Vector3.UP * tinggi_pandang


func _ambil_rig() -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return {}
	var head := cam.get_parent() as Node3D
	if head == null:
		return {}
	var body := head.get_parent() as CharacterBody3D
	if body == null:
		return {}
	if grup_pemain != "" and not body.is_in_group(grup_pemain):
		return {}
	return {"cam": cam, "head": head, "body": body}


func _hitung_sudut(cam: Camera3D, head: Node3D, body: Node3D, cam_pos: Vector3, target: Vector3) -> Vector2:
	var d := (target - cam_pos).normalized()
	var parent_basis := Basis.IDENTITY
	var par := body.get_parent() as Node3D
	if par != null:
		parent_basis = par.global_transform.basis.orthonormalized()
	var dl := parent_basis.inverse() * d
	var u := cam.transform.basis * Vector3(0, 0, -1)
	var best_p := head.rotation.x
	var best_err := INF
	var p := -1.5
	while p <= 1.5:
		var y := u.y * cos(p) - u.z * sin(p)
		var err := absf(y - dl.y)
		if err < best_err:
			best_err = err
			best_p = p
		p += 0.005
	var w := Basis(Vector3.RIGHT, best_p) * u
	var yaw := atan2(dl.x, dl.z) - atan2(w.x, w.z)
	return Vector2(yaw, best_p)


func _kunci(on: bool) -> void:
	var rig := _ambil_rig()
	if rig.is_empty():
		return
	var body: CharacterBody3D = rig["body"]
	body.set_physics_process(not on)
	body.set_process_unhandled_input(not on)
	body.velocity = Vector3.ZERO
	if on:
		for n in ["footstep_audio", "footstep_sprint_audio"]:
			var a: Variant = body.get(n)
			if a != null and a.has_method("stop"):
				a.stop()


func _bunyi(s: AudioStream, db := 0.0) -> void:
	if s == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	if AudioServer.get_bus_index("SFX") != -1:
		p.bus = "SFX"
	get_tree().root.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
