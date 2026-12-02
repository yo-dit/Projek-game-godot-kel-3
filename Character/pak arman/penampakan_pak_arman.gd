class_name PenampakanPakArman
extends Node3D

# Jumpscare: pemain berjalan ke ruang guru, kontrol pemain DIKUNCI, kamera cepat
# berputar ke pintu, lalu Pak Arman tiba-tiba melesat keluar dan berdiri PERSIS di
# depan pintu (dia tidak mendekati pemain). Setelah dialog, kontrol dikembalikan.
#
# Susunan scene (taruh di main_world, dekat pintu ruang guru):
#   PenampakanPakArman   (Node3D + script ini)
#   ├── PakArman         (Node3D, instance teacher_joe.glb, diletakkan DI BALIK pintu)
#   ├── ZonaPicu         (Area3D + CollisionShape3D) area di depan pintu; pemain masuk = jumpscare
#   └── TitikBerdiri     (Marker3D, OPSIONAL) tempat Pak Arman berhenti, tepat di depan pintu
#
# Child area harus bernama PERSIS: ZonaPicu. Nama model Pak Arman bebas.
# Tanpa TitikBerdiri, dia berhenti "Jarak Dari Pintu" meter di depan posisi awalnya.
# Jumpscare hanya aktif kalau tugas pemicu sedang ada di HP.

signal mulai
signal selesai
# Pak Arman mulai berjalan pergi / sudah sampai di ujung rute (untuk animasi buatanmu)
signal mulai_jalan
signal sampai_tujuan

@export_group("Syarat")
# Jumpscare HANYA terjadi kalau tugas ini sedang ada di daftar tugas HP.
# Harus sama dengan "Tugas Setelah Hilang" di PenampakanUKS.
@export var tugas_pemicu := "Pergi ke ruang guru."
# Kosong = CharacterBody3D apa pun dianggap pemain. Isi "player" kalau
# pemain sudah ada di group "player".
@export var grup_pemain := ""

@export_group("Gerakan")
# Pintu yang ikut terbuka saat Pak Arman keluar. Drag node pintu ruang guru dari
# panel Scene ke sini. Pintunya harus punya fungsi interact() (seperti pintu kelas)
# atau buka() / buka_pintu() / open(). Kalau pintu sudah terbuka, tidak ditutup lagi.
# Kosong = pintu tidak disentuh.
@export var pintu: Node
# Pintu tambahan (mis. pintu dobel). Semuanya ikut terbuka.
@export var pintu_lain: Array[Node] = []
# Lama Pak Arman melesat dari balik pintu ke tempat berdirinya (detik). Makin kecil makin kaget.
@export_range(0.1, 2.0) var durasi_lari := 0.3
# Dipakai kalau tidak ada Marker3D bernama TitikBerdiri: Pak Arman berhenti sejauh ini
# (meter) dari posisi awalnya ke arah pemain. Cukup kecil supaya dia tetap di depan pintu.
@export_range(0.3, 4.0) var jarak_dari_pintu := 1.2
# Putar model kalau Pak Arman menghadap arah yang salah (coba 180).
@export var putar_model_derajat := 0.0
# false = titik asal node PakArman diletakkan persis di TitikBerdiri (cara biasa).
# true = titik tengah-kaki yang DIHITUNG dari semua mesh model yang diletakkan di marker.
# Matikan kalau modelnya punya mesh tambahan (mis. bidang/kotak) yang bikin hitungannya geser.
@export var koreksi_titik_asal := false
# Jeda dari jumpscare sampai dialog dimulai (detik).
@export var jeda_sebelum_dialog := 0.6
# true = Pak Arman menghilang setelah dialog selesai. false = tetap berdiri di sana.
@export var hilang_setelah_dialog := false

@export_group("Pergi ke lobby (setelah dialog)")
# true = baris dialog TERAKHIR terpotong tiba-tiba, lalu Pak Arman berjalan pergi lewat
# rute di bawah dan menghilang di ujungnya. false = dia tetap berdiri (lihat Hilang Setelah Dialog).
@export var pergi_setelah_dialog := true
# Titik-titik yang dilalui, berurutan. Titik TERAKHIR = pintu lobby (dia hilang di sana).
# Tambahkan Marker3D lalu drag ke sini. Kosong = otomatis memakai child Marker3D bernama
# "Rute1", "Rute2", dst. (urut nama).
@export var rute: Array[Node3D] = []
@export_range(0.3, 6.0) var kecepatan_jalan := 1.5
# Pintu lobby yang ikut terbuka saat dia hampir sampai (opsional).
@export var pintu_lobby: Node
@export_range(0.5, 4.0) var jarak_buka_pintu := 1.6
# Nama animasi jalan di AnimationPlayer model Pak Arman (kosong = tanpa animasi).
# Kamu bisa menyambungkannya sendiri lewat sinyal mulai_jalan / sampai_tujuan.
@export var animasi_jalan := ""
# Animasi saat dia berdiri / berbicara (mis. "Idle"). Kosong = tanpa animasi.
@export var animasi_diam := ""
# Animasi saat dia melesat keluar dari pintu (opsional, mis. "Run"). Kosong = tidak diganti.
@export var animasi_keluar := ""
# true = kamera pemain pelan-pelan mengikuti Pak Arman selama dia berjalan pergi.
@export var kamera_ikuti := true
# Baris terakhir tampil sebentar (detik) lalu langsung dipotong.
@export_range(0.2, 6.0) var lama_baris_terakhir := 1.4
# Layar sekejap menghitam saat dipotong.
@export var efek_potong := true
@export_range(0.0, 1.0) var lama_hitam_potong := 0.15

@export_group("Kamera & kontrol")
# Lama kamera berputar cepat ke arah Pak Arman (detik). Kontrol pemain dikunci selama event.
@export_range(0.05, 1.5) var durasi_putar_kamera := 0.25
# true = kamera membidik tulang KEPALA model (bone bernama "Head", otomatis ketemu di Skeleton3D),
# jadi selalu kena wajah walau tinggi modelnya beda. false / bone tidak ada = pakai Tinggi Pandang.
@export var pandang_ke_kepala := true
# Naikkan titik bidik dari sendi kepala ke wajah (meter).
@export_range(0.0, 0.4) var naik_ke_wajah := 0.1
# Cadangan kalau tulang kepala tidak ketemu: tinggi titik bidik dari titik asal model (meter).
@export_range(0.5, 2.5) var tinggi_pandang := 1.55

@export_group("Efek kamera")
@export var guncang_kamera := true
@export_range(0.0, 0.5) var kekuatan_guncang := 0.08
@export var kejutan_fov := true

@export_group("Dialog")
# true = tiap baris harus DIKLIK untuk lanjut (memakai DialogKlik seperti di UKS).
# false = baris tampil otomatis lalu hilang sendiri.
@export var dialog_klik := true
# Satu baris per elemen, format "Nama: teks". Contoh:
#   Pak Arman: Kamu ngapain di sini malam-malam?!
#   Sinta: Pak... tadi di UKS ada...
# Baris tanpa "Nama:" tampil tanpa nama. Kosong = tanpa dialog.
@export var dialog: Array[String] = []
# Lama tiap baris tampil (detik). 0 = otomatis mengikuti panjang teks.
@export var lama_per_baris := 0.0

@export_group("Tugas setelahnya")
# Tugas baru di HP setelah jumpscare dan dialog selesai (opsional).
@export var tugas_setelah := "Cari kunci gerbang tangga lantai 1."

@export_group("Suara")
# Backsound jumpscare, diputar tepat saat Pak Arman melesat keluar.
@export var sfx_jumpscare: AudioStream
@export_range(-40.0, 6.0) var volume_jumpscare_db := 0.0
# Backsound tambahan (bebas berapa pun). Semuanya diputar bersamaan dengan jumpscare.
# Klik "Add Element", lalu drag file audio ke tiap kolom.
@export var sfx_tambahan: Array[AudioStream] = []
# Suara pintu didobrak (opsional).
@export var sfx_pintu: AudioStream

var _arman: Node3D
var _zona: Area3D
var _awal: Vector3
var _skeleton: Skeleton3D
var _tulang_kepala := -1
# Selisih titik tengah-kaki model (yang kelihatan) dari titik asal node. Dipakai supaya
# model berdiri PERSIS di marker walau titik asal model tidak di kakinya.
var _offset_visual := Vector3.ZERO
var _berjalan := false
var _selesai := false
var _sudah_lapor := false


func _ready() -> void:
	_zona = get_node_or_null("ZonaPicu") as Area3D
	# Nama model bebas ("PakArman", "pak arman", dll): ambil child Node3D pertama yang bukan area.
	_arman = get_node_or_null("PakArman") as Node3D
	if _arman == null:
		for c in get_children():
			if c is Node3D and not (c is Area3D):
				_arman = c
				break
	if _arman == null or _zona == null:
		push_error("PenampakanPakArman: butuh satu child model Pak Arman (Node3D) dan satu child Area3D bernama ZonaPicu.")
		set_physics_process(false)
		return
	_awal = _arman.global_position
	if koreksi_titik_asal:
		_offset_visual = _hitung_offset_visual()
	_cari_tulang_kepala()
	_arman.visible = false


func _physics_process(_delta: float) -> void:
	if _berjalan or _selesai:
		return
	var di_zona: Node3D = null
	for b in _zona.get_overlapping_bodies():
		if _adalah_pemain(b):
			di_zona = b
			break
	if di_zona == null:
		_sudah_lapor = false
		return
	if not _aktif():
		# Info untuk debug: muncul sekali tiap pemain masuk zona tapi tugas pemicu belum ada
		if not _sudah_lapor:
			_sudah_lapor = true
			print("PenampakanPakArman: pemain di zona tapi belum aktif. Tugas pemicu: '%s' | Tugas di HP: %s" % [tugas_pemicu, PhoneUI.instance.tasks if PhoneUI.instance != null else []])
		return
	_jalankan(di_zona)


func _jalankan(pemain: Node3D) -> void:
	_berjalan = true
	mulai.emit()

	# Kunci pemain dulu supaya tidak bisa berjalan / menggerakkan kamera
	var rig := _ambil_rig()
	_kunci_pemain(true)

	# Tempat Pak Arman berdiri: tepat di depan pintu
	var tujuan := _titik_berdiri(pemain)
	print("PenampakanPakArman: mulai. Marker TitikBerdiri %s | node ke %s | offset model %s | posisi awal %s" % [
		"ADA" if get_node_or_null("TitikBerdiri") != null else "TIDAK ADA (pakai Jarak Dari Pintu)", tujuan, _offset_visual, _awal])

	# Pintu terbuka dan suara
	_buka_pintu(pintu)
	for p in pintu_lain:
		_buka_pintu(p)
	_bunyi(sfx_pintu)

	# Pak Arman muncul di balik pintu, menghadap pemain
	_arman.global_position = _awal
	_hadap(pemain.global_position)
	_arman.visible = true
	_putar_animasi(animasi_keluar if animasi_keluar != "" else animasi_diam)
	_bunyi(sfx_jumpscare, volume_jumpscare_db)
	for extra in sfx_tambahan:
		_bunyi(extra)

	# Kamera cepat berputar ke arahnya, bersamaan dengan dia melesat keluar
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_arman, "global_position", tujuan, durasi_lari) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	if not rig.is_empty():
		var cam: Camera3D = rig["cam"]
		var head: Node3D = rig["head"]
		var body: CharacterBody3D = rig["body"]
		var sudut := _hitung_sudut(cam, head, body, cam.global_position, tujuan + _offset_visual + Vector3.UP * _tinggi_kepala())
		var yaw_akhir := body.rotation.y + wrapf(sudut.x - body.rotation.y, -PI, PI)
		tw.tween_property(body, "rotation:y", yaw_akhir, durasi_putar_kamera) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(head, "rotation:x", sudut.y, durasi_putar_kamera) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_efek_kamera()

	await tw.finished
	_arman.global_position = tujuan
	_hadap(pemain.global_position)
	_putar_animasi(animasi_diam)

	await get_tree().create_timer(jeda_sebelum_dialog).timeout
	await _mainkan_dialog()

	if pergi_setelah_dialog:
		await _jalan_pergi()
	elif hilang_setelah_dialog:
		_arman.visible = false

	var hp := PhoneUI.instance
	if hp != null:
		if tugas_pemicu != "":
			hp.complete_task(tugas_pemicu)
		if tugas_setelah != "":
			hp.add_task(tugas_setelah)

	# Kontrol dikembalikan
	_kunci_pemain(false)
	_selesai = true
	_berjalan = false
	set_physics_process(false)
	selesai.emit()


# Tempat Pak Arman berhenti: Marker3D "TitikBerdiri" kalau ada, kalau tidak
# beberapa langkah di depan posisi awalnya (arah pemain). Tinggi = tinggi awal.
func _titik_berdiri(pemain: Node3D) -> Vector3:
	var m := get_node_or_null("TitikBerdiri") as Node3D
	if m != null:
		# Titik tengah-kaki model yang kelihatan diletakkan tepat di marker (X dan Z)
		return Vector3(m.global_position.x - _offset_visual.x, _awal.y, m.global_position.z - _offset_visual.z)
	var arah := pemain.global_position - _awal
	arah.y = 0.0
	arah = arah.normalized() if arah.length() > 0.01 else Vector3.FORWARD
	return _awal + arah * jarak_dari_pintu


func _mainkan_dialog() -> void:
	var hp := PhoneUI.instance
	var daftar: Array[String] = []
	for b in dialog:
		if b.strip_edges() != "":
			daftar.append(b.strip_edges())
	for idx in daftar.size():
		var teks := daftar[idx]
		var siapa := ""
		var i := teks.find(": ")
		if i > 0 and i <= 20:
			siapa = teks.left(i)
			teks = teks.substr(i + 2)

		# Baris terakhir: tampil sebentar lalu DIPOTONG (tanpa klik)
		if pergi_setelah_dialog and idx == daftar.size() - 1:
			if hp != null and hp.has_method("show_subtitle"):
				hp.show_subtitle(teks, siapa, 60.0)
			await get_tree().create_timer(lama_baris_terakhir).timeout
			if hp != null and hp.has_method("hide_subtitle"):
				hp.hide_subtitle()
			return

		var tahan := lama_per_baris
		if tahan <= 0.0:
			tahan = 1.8 + teks.length() * 0.05
		if dialog_klik:
			var d := DialogKlik.tampil(self, teks, siapa)
			await d.selesai
			continue
		if hp != null and hp.has_method("show_subtitle"):
			hp.show_subtitle(teks, siapa, tahan)
		else:
			print("%s: %s" % [siapa, teks])
		# Ketikan 0.2 detik + tahan + pudar 0.5 detik, lalu jeda sedikit
		await get_tree().create_timer(tahan + 0.9).timeout


# =====================================================
# PERGI KE LOBBY
# =====================================================

func _daftar_rute() -> Array[Vector3]:
	var titik: Array[Node3D] = []
	for n in rute:
		if n != null:
			titik.append(n)
	if titik.is_empty():
		var kandidat: Array[Node3D] = []
		for c in get_children():
			if c is Node3D and String(c.name).begins_with("Rute"):
				kandidat.append(c)
		kandidat.sort_custom(func(a: Node3D, b: Node3D): return String(a.name) < String(b.name))
		titik = kandidat
	var hasil: Array[Vector3] = []
	for n in titik:
		hasil.append(Vector3(n.global_position.x, _arman.global_position.y, n.global_position.z))
	return hasil


# Layar sekejap hitam (potongan adegan)
func _potong_adegan() -> void:
	if not efek_potong:
		return
	var layer := CanvasLayer.new()
	layer.layer = 94
	var kotak := ColorRect.new()
	kotak.color = Color.BLACK
	kotak.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	kotak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(kotak)
	add_child(layer)
	var tw := create_tween()
	tw.tween_interval(lama_hitam_potong)
	tw.tween_property(kotak, "modulate:a", 0.0, 0.25)
	tw.tween_callback(layer.queue_free)


# Memutar animasi model (berulang terus). Nama salah -> peringatan di Output berisi daftar animasi yang ada.
func _putar_animasi(nama: String) -> void:
	if nama == "":
		return
	var pemain_anim := _arman.find_children("*", "AnimationPlayer", true, false)
	if pemain_anim.is_empty():
		push_warning("PenampakanPakArman: tidak ada AnimationPlayer di dalam model Pak Arman.")
		return
	var ap := pemain_anim[0] as AnimationPlayer
	if not ap.has_animation(nama):
		push_warning("PenampakanPakArman: animasi '%s' tidak ada. Yang tersedia: %s" % [nama, ap.get_animation_list()])
		return
	# Animasi diam / jalan diulang terus selama dia di layar
	ap.get_animation(nama).loop_mode = Animation.LOOP_LINEAR
	if ap.current_animation != nama or not ap.is_playing():
		ap.play(nama)


func _jalan_pergi() -> void:
	var titik := _daftar_rute()
	if titik.is_empty():
		print("PenampakanPakArman: RUTE KOSONG, jadi Pak Arman tidak berjalan dan tetap berdiri. Isi kolom Rute (drag Marker3D) atau buat Marker3D bernama Rute1, Rute2, ... sebagai child node ini.")
		push_warning("PenampakanPakArman: Rute kosong, Pak Arman tetap berdiri.")
		return

	_potong_adegan()
	mulai_jalan.emit()
	_putar_animasi(animasi_jalan)
	var rig := _ambil_rig() if kamera_ikuti else {}
	var pintu_dibuka := false

	for idx in titik.size():
		var tujuan := titik[idx]
		var terakhir := idx == titik.size() - 1
		while true:
			var d := tujuan - _arman.global_position
			d.y = 0.0
			var jarak := d.length()
			if terakhir and not pintu_dibuka and jarak <= jarak_buka_pintu:
				pintu_dibuka = true
				_buka_pintu(pintu_lobby)
			if jarak <= 0.05:
				break
			await get_tree().process_frame
			var dt := get_process_delta_time()
			_arman.global_position += d.normalized() * minf(jarak, kecepatan_jalan * dt)
			var arah_y := atan2(d.x, d.z) + deg_to_rad(putar_model_derajat)
			_arman.global_rotation.y = lerp_angle(_arman.global_rotation.y, arah_y, clampf(12.0 * dt, 0.0, 1.0))
			if not rig.is_empty():
				_ikuti_kamera(rig, dt)

	# Sampai di pintu lobby: menghilang
	_arman.visible = false
	sampai_tujuan.emit()


func _ikuti_kamera(rig: Dictionary, dt: float) -> void:
	var cam: Camera3D = rig["cam"]
	var head: Node3D = rig["head"]
	var body: CharacterBody3D = rig["body"]
	if not is_instance_valid(cam) or not is_instance_valid(body):
		return
	var sudut := _hitung_sudut(cam, head, body, cam.global_position, _titik_wajah())
	var k := clampf(6.0 * dt, 0.0, 1.0)
	body.rotation.y = lerp_angle(body.rotation.y, sudut.x, k)
	head.rotation.x = lerpf(head.rotation.x, sudut.y, k)


# Cari tulang kepala di Skeleton3D model (nama "Head" / "mixamorig:Head" dst.)
func _cari_tulang_kepala() -> void:
	_skeleton = null
	_tulang_kepala = -1
	for n in _arman.find_children("*", "Skeleton3D", true, false):
		var sk := n as Skeleton3D
		for i in sk.get_bone_count():
			var nama := sk.get_bone_name(i).to_lower()
			if ":" in nama:
				nama = nama.get_slice(":", nama.get_slice_count(":") - 1)
			if nama == "head" or nama.ends_with("_head"):
				_skeleton = sk
				_tulang_kepala = i
				return
		# cadangan: nama mengandung "head" tapi bukan ujung / puncak
		for i in sk.get_bone_count():
			var nama2 := sk.get_bone_name(i).to_lower()
			if "head" in nama2 and not ("top" in nama2 or "end" in nama2):
				_skeleton = sk
				_tulang_kepala = i
				return


# Titik wajah Pak Arman di dunia (ikut animasi). Cadangan: titik asal + Tinggi Pandang.
func _titik_wajah() -> Vector3:
	if pandang_ke_kepala and _skeleton != null and is_instance_valid(_skeleton) and _tulang_kepala >= 0:
		var pos := (_skeleton.global_transform * _skeleton.get_bone_global_pose(_tulang_kepala)).origin
		return pos + Vector3.UP * naik_ke_wajah
	return _arman.global_position + _offset_visual + Vector3.UP * tinggi_pandang


# Tinggi wajah di atas titik asal model (dipakai membidik tempat dia akan berdiri)
func _tinggi_kepala() -> float:
	return _titik_wajah().y - (_arman.global_position.y + _offset_visual.y)


# Titik tengah-kaki dari semua mesh model, relatif ke titik asal node PakArman.
func _hitung_offset_visual() -> Vector3:
	var kotak := AABB()
	var ada := false
	for n in _arman.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var b := mi.global_transform * mi.get_aabb()
		kotak = b if not ada else kotak.merge(b)
		ada = true
	if not ada:
		return Vector3.ZERO
	var pusat_kaki := Vector3(kotak.get_center().x, kotak.position.y, kotak.get_center().z)
	return pusat_kaki - _arman.global_position


# Susunan player: CharacterBody3D -> head (pitch) -> Camera3D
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
	return {"cam": cam, "head": head, "body": body}


# Hitung yaw (putaran badan) dan pitch (kepala) supaya kamera melihat ke target.
# Dihitung dari susunan nyata kamera, jadi tetap benar walau kamera di dalam head
# diputar (mis. 180 derajat).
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


# Kunci / lepas kontrol pemain (jalan dan melihat dengan mouse)
func _kunci_pemain(on: bool) -> void:
	var rig := _ambil_rig()
	if rig.is_empty():
		return
	var body: CharacterBody3D = rig["body"]
	body.set_physics_process(not on)
	body.set_process_unhandled_input(not on)
	body.velocity = Vector3.ZERO
	if on:
		# Hentikan bunyi langkah yang mungkin sedang berputar
		for n in ["footstep_audio", "footstep_sprint_audio"]:
			var a: Variant = body.get(n)
			if a != null and a.has_method("stop"):
				a.stop()


func _efek_kamera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if guncang_kamera and kekuatan_guncang > 0.0:
		var tw := create_tween()
		tw.tween_method(func(t: float):
			var k := kekuatan_guncang * (1.0 - t)
			cam.h_offset = randf_range(-k, k)
			cam.v_offset = randf_range(-k, k), 0.0, 1.0, 0.7)
		tw.tween_callback(func():
			cam.h_offset = 0.0
			cam.v_offset = 0.0)
	if kejutan_fov:
		var fov0 := cam.fov
		var tw2 := create_tween()
		tw2.tween_property(cam, "fov", fov0 * 0.8, 0.12)
		tw2.tween_property(cam, "fov", fov0, 0.6).set_trans(Tween.TRANS_SINE)


# Model glTF menghadap +Z
func _hadap(titik: Vector3) -> void:
	var d := titik - _arman.global_position
	if Vector2(d.x, d.z).length() < 0.01:
		return
	_arman.global_rotation.y = atan2(d.x, d.z) + deg_to_rad(putar_model_derajat)


func _aktif() -> bool:
	if tugas_pemicu.strip_edges() == "":
		return true
	var hp := PhoneUI.instance
	if hp == null:
		return false
	var target := _normal(tugas_pemicu)
	for t in hp.tasks:
		if _normal(str(t)) == target:
			return true
	return false


func _normal(teks: String) -> String:
	var r := teks.strip_edges().to_lower()
	while r.ends_with(".") or r.ends_with("!") or r.ends_with("?") or r.ends_with(" "):
		r = r.left(r.length() - 1)
	return r


func _adalah_pemain(body: Node3D) -> bool:
	if grup_pemain != "":
		return body.is_in_group(grup_pemain)
	return body is CharacterBody3D


# Membuka pintu tanpa menutupnya kalau sudah terbuka.
func _buka_pintu(p: Node) -> void:
	if p == null or not is_instance_valid(p):
		return
	# Sudah terbuka? (nama properti yang umum dipakai)
	for nama in ["terbuka", "is_open", "opened", "open"]:
		var v: Variant = p.get(nama)
		if v is bool and v:
			return
	for fn in ["buka_pintu", "open_door", "buka"]:
		if p.has_method(fn):
			p.call(fn)
			return
	if p.has_method("interact"):
		p.interact()
	else:
		push_warning("PenampakanPakArman: pintu '%s' tidak punya interact()/buka(), jadi tidak bisa dibuka." % p.name)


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
