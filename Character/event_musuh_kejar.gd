class_name EventMusuhKejar
extends Node3D
# Musuh pengejar "jangan berkedip":
#   - DIAM kalau dilihat pemain, MENGEJAR kalau tidak dilihat.
#   - Saat pemain turun ke lantai 2: kamera disorot ke musuh dulu, lalu pemain bebas & musuh mengejar.
#   - Musuh dekat & kena -> pemain kena damage, musuh mundur sebentar lalu muncul lagi.
#   - Berhenti saat event kertas selesai (kertas terakhir diambil).
#
# PASANG (semua di dalam satu node Node3D yang diberi script ini):
#   EventMusuhKejar (Node3D + script ini)
#   ├── ModelMusuh        model musuh (child Node3D pertama; disembunyikan sampai event mulai)
#   ├── ZonaPicu          Area3D + CollisionShape3D di lantai 2 (area pemicu setelah turun)
#   ├── TitikMuncul       Marker3D: tempat musuh berdiri saat kamera disorot (opsional)
#   ├── Respawn1, Respawn2 ...  Marker3D: tempat musuh muncul lagi setelah menyerang (opsional)
#   └── Jalur1, Jalur2 ...      Marker3D: jalan yang diikuti musuh (berurutan, mis. sepanjang balkon).
#                               Dipakai kalau navmesh tidak punya jalur. Lihat "Jalan Musuh" di Inspector.
#
# Pemicu: pemain masuk ZonaPicu SETELAH "Kertas Syarat" (kertas lantai 3) diambil.

signal mulai
signal sorot_selesai
signal pemain_kena(damage: float)
signal selesai

enum {TUNGGU, SOROT, KEJAR, BERES}

@export_group("Pemicu")
@export var kertas_syarat: Node                  # KertasNilai lantai 3 (sinyal "diambil"). Kosong = tanpa syarat
@export var sinyal_syarat := "diambil"
@export var mulai_otomatis := false
@export var grup_pemain := ""

@export_group("Musuh")
@export var model: Node3D                        # kosong = child Node3D pertama
@export var putar_model_derajat := 0.0
@export var animasi_diam := ""                   # dipakai saat musuh berdiri (mis. saat sorot)
@export var animasi_jalan := ""                  # animasi saat mengejar
@export var bekukan_animasi := true              # saat dilihat, pose animasi dibekukan
@export var kecepatan := 3.2                     # meter per detik saat mengejar
@export var tinggi_pandang := 1.6                # cadangan kalau tulang kepala tak ketemu
@export var pandang_ke_kepala := true
@export var naik_ke_wajah := 0.1

@export_group("Jalan musuh")
# Musuh mencari jalur lewat NavigationRegion3D (navmesh harus di-bake & mencakup balkon/tangga).
# Kalau navmesh tidak punya jalur ke pemain, ia memakai Marker3D bernama Jalur1, Jalur2, ...
# yang disusun BERURUTAN sepanjang jalan (musuh masuk di marker terdekat, berjalan menyusuri
# marker, keluar di marker terdekat pemain). Kalau keduanya tidak ada, musuh DIAM dan Output
# menulis peringatan (supaya tidak berjalan lurus menembus tengah lapangan).
@export var jalan_lurus_jika_tanpa_jalur := false
@export var cegah_tembus := true                 # musuh berhenti di depan tembok/pintu (tidak menembusnya)
@export var buka_pintu_otomatis := true          # pintu yang menghalangi (punya open_door / is_open) dibuka musuh
@export var tinggi_cek_tembok := 1.3             # tinggi sinar cek tembok (di atas bangku/kursi, di bawah kepala)
@export var toleransi_jalur := 3.0               # jalur navmesh yang berakhir lebih jauh dari ini dari pemain dianggap tidak sampai

@export_group("Dilihat")
@export var sudut_lihat := 50.0                  # derajat dari tengah layar yang dianggap "melihat"
@export var jarak_lihat_maks := 40.0
@export var cek_halangan := true                 # dinding di antara = tidak dianggap melihat

@export_group("Sorot kamera")
@export var lama_sorot := 2.0                    # detik kamera menghadap musuh saat pertama muncul
@export var kecepatan_kamera := 8.0
@export var dialog_sorot: Array[String] = []     # "Nama: teks" (opsional), dimainkan saat kamera menyorot
@export var dialog_klik := true

@export_group("Serangan")
@export var jarak_serang := 1.1
@export var damage := 10.0
@export var jeda_setelah_kena := 4.0             # musuh menghilang selama ini lalu muncul di titik Respawn
@export var guncang_kamera := true
@export var kekuatan_guncang := 0.06

@export_group("Objective")
# Misi tetap sama (cari lembar kertas). Isi hanya kalau mau menambah objective baru saat musuh muncul.
@export var tugas_selesai := ""
@export var tugas_baru := ""

@export_group("Berhenti")
@export var pengakhir: Node                      # mis. EventMusuh (sinyal "selesai"): musuh berhenti
@export var sinyal_pengakhir := "selesai"

@export_group("Suara")
@export var sfx_sorot: AudioStream
@export_range(-30.0, 30.0, 0.5) var vol_sorot := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_kena: AudioStream
@export_range(-30.0, 30.0, 0.5) var vol_kena := 0.0   # tambah/kurangi volume suara di atas (dB)
# Suara langkah musuh saat BERJALAN (tidak bunyi saat dia diam/dilihat). Isi satu atau beberapa
# (dipilih acak). Suaranya 3D: makin dekat makin keras, arahnya terdengar dari posisi musuh.
@export var sfx_langkah: Array[AudioStream] = []
@export var jeda_langkah := 0.5                  # detik antar langkah (kecil = cepat)
@export var volume_langkah_db := 0.0
@export var jarak_suara_langkah := 20.0          # makin besar makin jauh terdengar
@export var sfx_tambahan: Array[AudioStream] = []
@export var debu_saat_hilang := true             # musuh menghilang jadi butiran debu
@export var warna_debu := Color(0.42, 0.38, 0.34, 0.85)
@export var sfx_hilang: AudioStream              # suara saat musuh menghilang
@export_range(-30.0, 30.0, 0.5) var vol_hilang := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var volume_db := 0.0

var _fase := TUNGGU
var _model: Node3D
var _ap: AnimationPlayer
var _skeleton: Skeleton3D
var _tulang := -1
var _zona: Area3D
var _titik_muncul: Node3D
var _respawn: Array[Node3D] = []
var _siap := false
var _ikuti := false
var _beku := false
var _tertahan := false
var _jalur := PackedVector3Array()
var _marker_jalur: Array[Node3D] = []
var _sudah_lapor_jalur := false
var _audio_langkah: AudioStreamPlayer3D
var _waktu_langkah := 0.0
var _idx := 0
var _t_jalur := 0.0


func _ready() -> void:
	_model = model
	if _model == null:
		for c in get_children():
			if c is Node3D and not (c is Area3D) and not (c is Marker3D):
				_model = c
				break
	if _model == null:
		push_warning("EventMusuhKejar: model musuh tidak ada. Jadikan model child node ini atau isi kolom Model.")
		set_physics_process(false)
		return
	_model.visible = false
	_audio_langkah = AudioStreamPlayer3D.new()
	_audio_langkah.unit_size = jarak_suara_langkah
	_audio_langkah.volume_db = volume_langkah_db
	if AudioServer.get_bus_index("SFX") != -1:
		_audio_langkah.bus = "SFX"
	_model.add_child(_audio_langkah)
	var aps := _model.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		_ap = aps[0] as AnimationPlayer
	_cari_tulang_kepala()
	_zona = get_node_or_null("ZonaPicu") as Area3D
	_titik_muncul = get_node_or_null("TitikMuncul") as Node3D
	for c in get_children():
		if c is Node3D and String(c.name).begins_with("Respawn"):
			_respawn.append(c)
		elif c is Node3D and String(c.name).begins_with("Jalur"):
			_marker_jalur.append(c)
	_marker_jalur.sort_custom(func(a: Node3D, b: Node3D): return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)

	_siap = kertas_syarat == null
	if kertas_syarat != null:
		if kertas_syarat.has_signal(sinyal_syarat):
			kertas_syarat.connect(sinyal_syarat, _syarat_terpenuhi)
		else:
			push_warning("EventMusuhKejar: Kertas Syarat tidak punya sinyal '%s'." % sinyal_syarat)
	if pengakhir != null and pengakhir.has_signal(sinyal_pengakhir):
		pengakhir.connect(sinyal_pengakhir, hentikan)
	if _zona == null and not mulai_otomatis:
		push_warning("EventMusuhKejar: tambahkan child Area3D bernama 'ZonaPicu' (atau centang Mulai Otomatis).")
	if mulai_otomatis:
		_siap = true
		_mulai_sorot.call_deferred()
	set_process(false)
	print("EventMusuhKejar: siap. Model=%s, ZonaPicu=%s, TitikMuncul=%s, Respawn=%d, MarkerJalur=%d, SyaratSudahTerpenuhi=%s" % [
		_model.name, _zona != null, _titik_muncul != null, _respawn.size(), _marker_jalur.size(), _siap])


func _syarat_terpenuhi(_a = null) -> void:
	_siap = true
	print("EventMusuhKejar: syarat (kertas lantai 3) terpenuhi, menunggu pemain masuk ZonaPicu.")


func _physics_process(delta: float) -> void:
	match _fase:
		TUNGGU:
			if _siap and _zona != null and _pemain_di(_zona):
				_mulai_sorot()
		KEJAR:
			_kejar(delta)


func _process(dt: float) -> void:
	if _ikuti:
		_ikuti_kamera(dt)


# =====================================================
# SOROT KAMERA
# =====================================================

func _mulai_sorot() -> void:
	if _fase != TUNGGU:
		return
	_fase = SOROT
	mulai.emit()
	print("EventMusuhKejar: DIPICU, kamera menyorot musuh.")
	_kunci(true)
	if _titik_muncul != null:
		_model.global_position = _titik_muncul.global_position
	var rig := _ambil_rig()
	if not rig.is_empty():
		_hadap((rig["body"] as Node3D).global_position)
	_model.visible = true
	_putar(animasi_diam if animasi_diam != "" else animasi_jalan, false)
	_bunyi(sfx_sorot, vol_sorot)
	for e in sfx_tambahan:
		_bunyi(e)
	_ikuti = true
	set_process(true)
	await get_tree().create_timer(lama_sorot).timeout
	await _mainkan_dialog(dialog_sorot)
	_ikuti = false
	set_process(false)
	_kunci(false)

	var hp := PhoneUI.instance
	if hp != null:
		if tugas_selesai.strip_edges() != "":
			hp.complete_task(tugas_selesai)
		if tugas_baru.strip_edges() != "":
			hp.add_task(tugas_baru)
	sorot_selesai.emit()
	_fase = KEJAR
	_t_jalur = 0.0


# =====================================================
# MENGEJAR
# =====================================================

func _kejar(delta: float) -> void:
	if _tertahan:
		_hentikan_langkah()
		return
	var rig := _ambil_rig()
	if rig.is_empty():
		return
	var body: CharacterBody3D = rig["body"]

	if _dilihat(rig):
		_bekukan(true)
		_hentikan_langkah()
		return
	_bekukan(false)

	var p := body.global_position
	_t_jalur -= delta
	if _t_jalur <= 0.0:
		_t_jalur = 0.3
		_hitung_jalur(p)

	var pos := _model.global_position
	var tujuan := p
	while _idx < _jalur.size() and Vector2(_jalur[_idx].x - pos.x, _jalur[_idx].z - pos.z).length() < 0.3:
		_idx += 1
	var pakai_jalur := _idx < _jalur.size()
	if pakai_jalur:
		tujuan = _jalur[_idx]
	elif _jalur.is_empty() and not jalan_lurus_jika_tanpa_jalur:
		# Tidak ada jalur sama sekali: diam di tempat (jangan menembus tembok / lapangan)
		_hentikan_langkah()
		return
	var d := tujuan - pos
	if not pakai_jalur:
		d.y = 0.0
	var langkah := d.normalized() * minf(kecepatan * delta, d.length()) if d.length() > 0.001 else Vector3.ZERO
	if cegah_tembus and langkah.length() > 0.0001:
		var hit := _terhalang(body, pos, langkah)
		if not hit.is_empty():
			if buka_pintu_otomatis:
				_coba_buka_pintu(hit.get("collider"))
			_hadap(p)
			_hentikan_langkah()
			return
	_model.global_position = pos + langkah
	_hadap(tujuan if pakai_jalur else p)
	_bunyi_langkah(delta, langkah)

	var jarak := Vector2(p.x - _model.global_position.x, p.z - _model.global_position.z).length()
	if jarak <= jarak_serang and absf(p.y - _model.global_position.y) <= 2.0:
		_kena(body)


# Suara langkah langsung dihentikan (juga yang sedang berbunyi) saat musuh berhenti.
func _hentikan_langkah() -> void:
	_waktu_langkah = 0.0
	if _audio_langkah != null and _audio_langkah.playing:
		_audio_langkah.stop()


func _bunyi_langkah(delta: float, langkah: Vector3) -> void:
	if sfx_langkah.is_empty() or langkah.length() < 0.0001:
		return
	_waktu_langkah -= delta
	if _waktu_langkah > 0.0:
		return
	_waktu_langkah = jeda_langkah
	var s: AudioStream = sfx_langkah[randi() % sfx_langkah.size()]
	if s != null:
		_audio_langkah.stream = s
		_audio_langkah.play()


# Ada tembok/pintu tepat di depan langkah musuh? (kosong = bebas, selain itu hasil sinar)
func _terhalang(body: CharacterBody3D, pos: Vector3, langkah: Vector3) -> Dictionary:
	var naik := Vector3.UP * tinggi_cek_tembok
	var arah := Vector3(langkah.x, 0.0, langkah.z)
	if arah.length() < 0.0001:
		return {}
	var ujung := pos + naik + arah.normalized() * (arah.length() + 0.4)
	var q := PhysicsRayQueryParameters3D.create(pos + naik, ujung)
	q.exclude = [body.get_rid()]
	q.collide_with_areas = false
	return get_world_3d().direct_space_state.intersect_ray(q)


# Kalau yang menghalangi adalah pintu (script punya open_door / is_open), buka pintunya.
func _coba_buka_pintu(penghalang: Object) -> void:
	var n := penghalang as Node
	var naik := 0
	while n != null and naik < 6:
		if n.has_method("open_door"):
			var terbuka: Variant = n.get("is_open")
			if terbuka == null or terbuka == false:
				n.call("open_door")
			return
		n = n.get_parent()
		naik += 1


func _hitung_jalur(p: Vector3) -> void:
	_jalur = PackedVector3Array()
	_idx = 0
	# 1) Navmesh
	var peta := get_world_3d().navigation_map
	if peta.is_valid():
		var j := NavigationServer3D.map_get_path(peta, _model.global_position, p, true)
		if j.size() >= 2 and j[j.size() - 1].distance_to(p) <= toleransi_jalur:
			_jalur = j
			return
	# 2) Marker Jalur1, Jalur2, ...
	if not _marker_jalur.is_empty():
		_jalur = _jalur_dari_marker(p)
		return
	if not _sudah_lapor_jalur:
		_sudah_lapor_jalur = true
		push_warning("EventMusuhKejar: TIDAK ADA JALUR ke pemain. Bake NavigationRegion3D sampai mencakup balkon/tangga, atau buat Marker3D Jalur1, Jalur2, ... di dalam node ini. Musuh sementara diam.")
		print("EventMusuhKejar: TIDAK ADA JALUR (navmesh kosong/tidak sampai & tidak ada Marker3D 'Jalur'). Musuh diam.")


func _jalur_dari_marker(p: Vector3) -> PackedVector3Array:
	var hasil := PackedVector3Array()
	var n := _marker_jalur.size()
	if n == 1:
		hasil.append(_marker_jalur[0].global_position)
		hasil.append(p)
		return hasil
	# Posisi musuh & pemain di sepanjang rantai marker (nomor segmen + pecahan)
	var s_m := _posisi_di_rantai(_model.global_position)
	var s_p := _posisi_di_rantai(p)
	if s_p >= s_m:
		var k := int(floor(s_m)) + 1
		while k <= int(floor(s_p)) and k < n:
			hasil.append(_marker_jalur[k].global_position)
			k += 1
	else:
		var k := int(ceil(s_m)) - 1
		while k >= int(ceil(s_p)) and k >= 0:
			hasil.append(_marker_jalur[k].global_position)
			k -= 1
	hasil.append(p)
	return hasil


# Titik terdekat pada garis yang menghubungkan marker berurutan -> angka (indeks segmen + pecahan)
func _posisi_di_rantai(titik: Vector3) -> float:
	var terbaik := 0.0
	var jarak := INF
	for i in _marker_jalur.size() - 1:
		var a := _marker_jalur[i].global_position
		var b := _marker_jalur[i + 1].global_position
		var ab := b - a
		var panjang2 := ab.length_squared()
		var f := 0.0
		if panjang2 > 0.0001:
			f = clampf((titik - a).dot(ab) / panjang2, 0.0, 1.0)
		var d := titik.distance_to(a + ab * f)
		if d < jarak:
			jarak = d
			terbaik = i + f
	return terbaik


func _dilihat(rig: Dictionary) -> bool:
	var cam: Camera3D = rig["cam"]
	var maju := -cam.global_transform.basis.z
	for titik in [_titik_wajah(), _model.global_position + Vector3.UP * 1.0]:
		var ke: Vector3 = titik - cam.global_position
		var jarak := ke.length()
		if jarak > jarak_lihat_maks or jarak < 0.05:
			continue
		if rad_to_deg(maju.angle_to(ke.normalized())) > sudut_lihat:
			continue
		if cek_halangan:
			var q := PhysicsRayQueryParameters3D.create(cam.global_position, titik)
			q.exclude = [(rig["body"] as CollisionObject3D).get_rid()]
			q.collide_with_areas = false
			if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				continue
		return true
	return false


func _bekukan(on: bool) -> void:
	if on == _beku:
		return
	_beku = on
	if _ap == null:
		return
	if on:
		if bekukan_animasi:
			_ap.pause()
		elif animasi_diam != "":
			_putar(animasi_diam, false)
	else:
		_putar(animasi_jalan, true)


# =====================================================
# KENA
# =====================================================

func _kena(body: CharacterBody3D) -> void:
	_tertahan = true
	pemain_kena.emit(damage)
	_beri_damage(body)
	_bunyi(sfx_kena, vol_kena)
	if guncang_kamera:
		_efek_kamera()
	_kilat_merah()

	# Musuh menghilang sebentar lalu muncul di titik lain
	_hentikan_langkah()
	_hilang_debu()
	await get_tree().create_timer(jeda_setelah_kena).timeout
	if _fase != KEJAR:
		_tertahan = false
		return
	_model.global_position = _pilih_respawn(body.global_position)
	_model.visible = true
	_jalur = PackedVector3Array()
	_idx = 0
	_beku = false
	_tertahan = false


func _beri_damage(body: Node) -> void:
	for nama in ["terima_damage", "take_damage", "kena_damage", "damage_pemain"]:
		if body.has_method(nama):
			body.call(nama, damage)
			return
	print("EventMusuhKejar: pemain kena %.1f damage. (Belum ada health: nanti buat fungsi terima_damage(jumlah) di script pemain.)" % damage)


func _pilih_respawn(dari: Vector3) -> Vector3:
	if _respawn.is_empty():
		if _titik_muncul != null:
			return _titik_muncul.global_position
		return _model.global_position
	var terjauh := _respawn[0]
	var jarak := -1.0
	for r in _respawn:
		var d := r.global_position.distance_to(dari)
		if d > jarak:
			jarak = d
			terjauh = r
	return terjauh.global_position


func _kilat_merah() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 96
	var kotak := ColorRect.new()
	kotak.color = Color(0.7, 0.0, 0.0, 0.5)
	kotak.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	kotak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(kotak)
	add_child(layer)
	var tw := create_tween()
	tw.tween_property(kotak, "color:a", 0.0, 0.6)
	tw.tween_callback(layer.queue_free)


# =====================================================
# BERHENTI
# =====================================================

func hentikan(_a = null) -> void:
	if _fase == BERES:
		return
	_fase = BERES
	_ikuti = false
	set_process(false)
	_hentikan_langkah()
	_hilang_debu()
	selesai.emit()
	print("EventMusuhKejar: dihentikan.")


# =====================================================
# KAMERA, ANIMASI, PEMAIN
# =====================================================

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
	var tw := create_tween()
	tw.tween_method(func(t: float):
		var k := kekuatan_guncang * (1.0 - t)
		cam.h_offset = randf_range(-k, k)
		cam.v_offset = randf_range(-k, k), 0.0, 1.0, 0.6)
	tw.tween_callback(func():
		cam.h_offset = 0.0
		cam.v_offset = 0.0)


func _putar(nama: String, ulang: bool) -> void:
	if nama == "" or _ap == null:
		return
	if not _ap.has_animation(nama):
		push_warning("EventMusuhKejar: animasi '%s' tidak ada. Yang tersedia: %s" % [nama, _ap.get_animation_list()])
		return
	_ap.get_animation(nama).loop_mode = Animation.LOOP_LINEAR
	if _ap.current_animation != nama or not _ap.is_playing():
		_ap.play(nama)


func _hadap(titik: Vector3) -> void:
	var d := titik - _model.global_position
	if Vector2(d.x, d.z).length() < 0.01:
		return
	_model.global_rotation.y = atan2(d.x, d.z) + deg_to_rad(putar_model_derajat)


func _cari_tulang_kepala() -> void:
	_skeleton = null
	_tulang = -1
	for n in _model.find_children("*", "Skeleton3D", true, false):
		var sk := n as Skeleton3D
		for i in sk.get_bone_count():
			var nama := sk.get_bone_name(i).to_lower()
			if ":" in nama:
				nama = nama.get_slice(":", nama.get_slice_count(":") - 1)
			if nama == "head" or nama.ends_with("_head"):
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


func _pemain_di(area: Area3D) -> bool:
	var rig := _ambil_rig()
	if rig.is_empty():
		return false
	for b in area.get_overlapping_bodies():
		if b == rig["body"]:
			return true
	return false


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
		elif hp != null:
			hp.show_subtitle(teks, siapa)
			await get_tree().create_timer(1.8 + teks.length() * 0.05 + 0.9).timeout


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


# =====================================================
# EFEK DEBU SAAT MUSUH MENGHILANG
# =====================================================

func _hilang_debu() -> void:
	if _model.visible and debu_saat_hilang:
		_debu(_model.global_position + Vector3.UP * 0.9, 80, 1.4)
		_bunyi(sfx_hilang, vol_hilang)
	_model.visible = false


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
