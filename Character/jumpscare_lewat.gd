class_name JumpscareLewat
extends Node3D
# Jumpscare "melesat lewat": pemain menyentuh area -> objek langsung muncul, berlari
# melewati pemain, lalu hilang. Tanpa dialog, tanpa mengunci kamera/gerakan pemain.
#
# SUSUNAN NODE (semua di dalam satu Node3D yang diberi script ini):
#   JumpscareLewat (Node3D + script ini)
#   ├── Model        model objek (child Node3D pertama, disembunyikan sampai dipicu)
#   ├── ZonaPicu     Area3D + CollisionShape3D (area yang disentuh pemain)
#   ├── TitikAwal    Marker3D (opsional) tempat objek muncul
#   └── TitikAkhir   Marker3D (opsional) tempat objek berhenti/hilang
# Tanpa marker: objek muncul di depan pemain (Jarak Awal) dan berlari lewat sampai di belakang
# pemain (Jarak Lewat).

signal dipicu
signal melewati_pemain
signal selesai

@export_group("Pemicu")
@export var syarat: Node                         # opsional: baru aktif setelah node ini mengirim sinyal
@export var sinyal_syarat := "selesai"
@export var sekali := true                       # false = bisa terulang (setelah pemain keluar lalu masuk zona lagi)
@export var jeda_ulang := 5.0                    # (kalau tidak sekali) jeda minimal antar jumpscare
@export var grup_pemain := ""

@export_group("Objek")
@export var model: Node3D                        # kosong = child Node3D pertama
@export var putar_model_derajat := 0.0           # putar kalau modelnya menghadap arah lain
@export var animasi := ""                        # mis. MonsterPSX_Rig|Run_Frantic (kosong = tanpa animasi)
@export var kecepatan := 14.0                    # meter per detik
@export var skala_muncul := 1.0

@export_group("Jalur (tanpa marker)")
@export var jarak_awal := 7.0                    # muncul sejauh ini di depan pemain
@export var jarak_lewat := 6.0                   # berhenti sejauh ini di belakang pemain
@export var geser_samping := 0.0                 # geser jalur ke samping (+ kanan, - kiri); 0 = tepat menembus pemain

@export_group("Efek")
@export var getar_kamera := 0.03                 # getaran sekejap (tidak mengunci kamera). 0 = mati
@export var lama_getar := 0.5
@export var debu_saat_hilang := true
@export var warna_debu := Color(0.42, 0.38, 0.34, 0.85)

@export_group("Suara")
@export var sfx_jumpscare: AudioStream           # bunyi saat objek muncul
@export var sfx_lewat: AudioStream               # bunyi saat melewati pemain (opsional)
@export var vol_jumpscare := 0.0
@export var vol_lewat := 0.0
@export var volume_db := 0.0

var _model: Node3D
var _ap: AnimationPlayer
var _zona: Area3D
var _titik_awal: Node3D
var _titik_akhir: Node3D
var _siap := true
var _aktif := false
var _sudah := false
var _terakhir := -999.0


func _ready() -> void:
	_model = model
	if _model == null:
		for c in get_children():
			if c is Node3D and not (c is Area3D) and not (c is Marker3D):
				_model = c
				break
	if _model == null:
		push_warning("JumpscareLewat: model tidak ada. Jadikan model child node ini atau isi kolom Model.")
		return
	_model.visible = false
	var aps := _model.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		_ap = aps[0] as AnimationPlayer
	_zona = get_node_or_null("ZonaPicu") as Area3D
	_titik_awal = get_node_or_null("TitikAwal") as Node3D
	_titik_akhir = get_node_or_null("TitikAkhir") as Node3D
	if _zona == null:
		push_warning("JumpscareLewat: tambahkan child Area3D bernama 'ZonaPicu'.")
	if syarat != null:
		_siap = false
		if syarat.has_signal(sinyal_syarat):
			syarat.connect(sinyal_syarat, func(_a = null): _siap = true)
		else:
			push_warning("JumpscareLewat: Syarat tidak punya sinyal '%s'." % sinyal_syarat)
	print("JumpscareLewat: siap. Model=%s ZonaPicu=%s TitikAwal=%s TitikAkhir=%s" % [_model.name, _zona != null, _titik_awal != null, _titik_akhir != null])


func _physics_process(_dt: float) -> void:
	if _model == null or _zona == null or _aktif or not _siap:
		return
	if sekali and _sudah:
		return
	var rig := _ambil_rig()
	if rig.is_empty():
		return
	var di_dalam := false
	for b in _zona.get_overlapping_bodies():
		if b == rig["body"]:
			di_dalam = true
			break
	if not di_dalam:
		return
	if not sekali and Time.get_ticks_msec() / 1000.0 - _terakhir < jeda_ulang:
		return
	_jalankan(rig)


func picu() -> void:
	# bisa dipanggil dari script/sinyal lain
	if _model == null or _aktif:
		return
	var rig := _ambil_rig()
	if rig.is_empty():
		return
	_jalankan(rig)


func _jalankan(rig: Dictionary) -> void:
	_aktif = true
	_sudah = true
	_terakhir = Time.get_ticks_msec() / 1000.0
	dipicu.emit()
	var body: CharacterBody3D = rig["body"]
	var cam: Camera3D = rig["cam"]
	var p := body.global_position

	# --- jalur
	var maju := -cam.global_transform.basis.z
	maju.y = 0.0
	maju = maju.normalized() if maju.length() > 0.01 else Vector3.FORWARD
	var samping := maju.cross(Vector3.UP).normalized()
	var awal := p + maju * jarak_awal + samping * geser_samping
	awal.y = p.y
	if _titik_awal != null:
		awal = _titik_awal.global_position
	var arah := p - awal
	arah.y = 0.0
	arah = arah.normalized() if arah.length() > 0.01 else -maju
	var akhir := p + arah * jarak_lewat + samping * geser_samping
	akhir.y = awal.y
	if _titik_akhir != null:
		akhir = _titik_akhir.global_position

	# --- tampilkan & lari
	_model.global_position = awal
	_hadap(akhir - awal)
	_model.scale = _model.scale.normalized() * skala_muncul if skala_muncul != 1.0 else _model.scale
	_model.visible = true
	_putar(animasi)
	_bunyi(sfx_jumpscare, vol_jumpscare)
	_getar(cam)

	var total := awal.distance_to(akhir)
	var lama := maxf(total / maxf(kecepatan, 0.1), 0.05)
	var tw := create_tween()
	tw.tween_property(_model, "global_position", akhir, lama)
	# bunyi saat tepat melewati pemain
	var t_dekat := clampf(awal.distance_to(Vector3(p.x, awal.y, p.z)) / maxf(kecepatan, 0.1), 0.0, lama)
	get_tree().create_timer(t_dekat).timeout.connect(func():
		_bunyi(sfx_lewat, vol_lewat)
		melewati_pemain.emit())
	await tw.finished

	if debu_saat_hilang:
		_debu(_model.global_position + Vector3.UP * 0.9, 70, 1.4)
	_model.visible = false
	_aktif = false
	selesai.emit()


func _getar(cam: Camera3D) -> void:
	if getar_kamera <= 0.0 or cam == null:
		return
	var tw := create_tween()
	tw.tween_method(func(t: float):
		var k := getar_kamera * (1.0 - t)
		cam.h_offset = randf_range(-k, k)
		cam.v_offset = randf_range(-k, k), 0.0, 1.0, maxf(lama_getar, 0.05))
	tw.tween_callback(func():
		cam.h_offset = 0.0
		cam.v_offset = 0.0)


func _putar(nama: String) -> void:
	if nama == "" or _ap == null:
		return
	if not _ap.has_animation(nama):
		push_warning("JumpscareLewat: animasi '%s' tidak ada. Yang tersedia: %s" % [nama, _ap.get_animation_list()])
		return
	_ap.get_animation(nama).loop_mode = Animation.LOOP_LINEAR
	_ap.play(nama)


func _hadap(arah: Vector3) -> void:
	if Vector2(arah.x, arah.z).length() < 0.01:
		return
	_model.global_rotation.y = atan2(arah.x, arah.z) + deg_to_rad(putar_model_derajat)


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


func _bunyi(s: AudioStream, vol: float = 0.0) -> void:
	if s == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = volume_db + vol
	if AudioServer.get_bus_index("SFX") != -1:
		p.bus = "SFX"
	get_tree().root.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func _debu(pos: Vector3, banyak: int = 40, ukuran: float = 1.0) -> void:
	var p := CPUParticles3D.new()
	p.amount = banyak
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 1.4
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.8 * ukuran
	p.gravity = Vector3(0, -0.3, 0)
	p.damping_min = 0.6
	p.damping_max = 1.2
	p.scale_amount_min = 0.6 * ukuran
	p.scale_amount_max = 1.5 * ukuran
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.45 * ukuran
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([warna_debu, warna_debu, Color(warna_debu.r, warna_debu.g, warna_debu.b, 0.0)])
	p.color_ramp = g
	var mesh := SphereMesh.new()
	mesh.radius = 0.06
	mesh.height = 0.12
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = mat
	p.mesh = mesh
	get_tree().root.add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.5).timeout.connect(p.queue_free)
