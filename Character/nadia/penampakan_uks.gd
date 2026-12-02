class_name PenampakanUKS
extends Node3D

# Penampakan gadis tidur di kasur pojok UKS.
#
# Alur:
#   1. Pemain berjalan di depan UKS (masuk ZonaLihat) saat event aktif.
#   2. Kontrol pemain dikunci, kamera OTOMATIS berputar dan mengintip ke jendela.
#      BACKSOUND "Sfx Intip" mulai diputar.
#   3. Jeda tegang, lalu gadis muncul di kasur.
#   4. Subtitle Sinta tampil dan harus DIKLIK untuk lanjut. Kontrol kembali.
#   5. Pemain masuk UKS dan menyentuh ZonaDekat: pandangan tiba-tiba GELAP /
#      KEDIP-KEDIP (lampu ikut kedip kalau diisi), backsound "Sfx Kedip" diputar.
#      Saat gelap, gadis hilang. Lalu terang kembali dan subtitle kedua (klik).
#
# Susunan scene (taruh di scene main_world, di sekitar UKS):
#   PenampakanUKS      (Node3D + script ini)
#   ├── Gadis          (instance girl_tidur_telentang.glb, diletakkan di atas kasur pojok)
#   ├── ZonaLihat      (Area3D + CollisionShape3D) area di depan UKS tempat pemain lewat
#   ├── ZonaDekat      (Area3D + CollisionShape3D) area kecil di sekitar kasur (radius 1.5 - 2 m)
#   ├── TitikIntip     (Marker3D, OPSIONAL) titik yang dilihat kamera, mis. di kasur / di balik jendela
#   └── PosisiIntip    (Marker3D, OPSIONAL) posisi pemain berdiri di depan jendela
#
# Nama child wajib PERSIS: Gadis, ZonaLihat, ZonaDekat. Dua Marker3D boleh dilewati:
# tanpa TitikIntip, kamera melihat ke arah gadis. Tanpa PosisiIntip, pemain tidak digeser.

signal muncul
signal hilang

@export_group("Syarat")
# Penampakan HANYA aktif kalau tugas ini sedang ada di daftar tugas HP.
# Isi dengan tugas yang muncul setelah pemain sampai di tangga dan tahu
# gerbangnya terkunci (harus sama dengan "Tugas Cari Kunci" di gerbang).
# Sebelum tugas itu muncul, penampakan TIDAK akan terpicu.
# Kosong = selalu aktif (jangan dikosongkan kalau ingin menunggu pemain ke tangga).
@export var tugas_pemicu := "Cari kunci gerbang tangga lantai 1."
# Kosong = CharacterBody3D apa pun dianggap pemain. Isi "player" kalau
# player sudah dimasukkan ke group "player".
@export var grup_pemain := ""
# true = baru terpicu kalau kamera pemain sudah mengarah ke kasur. Biasanya tidak
# perlu, karena kamera sekarang berputar otomatis ke jendela.
@export var butuh_menghadap := false
# Seberapa lebar arah pandang yang dianggap "menghadap" (derajat dari tengah layar).
@export_range(5.0, 90.0) var sudut_pandang := 35.0

@export_group("Mengintip (kamera otomatis)")
# Lama kamera berputar ke jendela (detik). Makin kecil makin cepat / langsung menoleh.
@export var durasi_intip := 0.25
# Jeda setelah kamera berhenti, sebelum gadis muncul (detik). Makin kecil makin cepat.
@export var jeda_sebelum_muncul := 0.1
# Jeda setelah gadis muncul, sebelum dialog tampil (detik).
@export var jeda_setelah_muncul := 0.3
# Seberapa banyak FOV dipersempit selama mengintip (derajat). 0 = tanpa zoom.
@export var zoom_intip := 8.0

@export_group("Kedip-kedip (saat mendekati kasur)")
# Berapa kali layar berkedip gelap-terang sebelum gelap total.
@export var jumlah_kedip := 6
# Rentang durasi tiap kedip, diacak di antara dua nilai ini (detik).
@export var kedip_min := 0.05
@export var kedip_maks := 0.2
# Lama layar gelap total sebelum terang kembali (gadis hilang saat gelap ini).
@export var durasi_gelap := 0.9
# Lampu UKS yang ikut berkedip bersama layar (opsional). Isi dengan node
# OmniLight3D / SpotLight3D / dst. dari scene. Kosong = hanya layar yang berkedip.
@export var lampu_kedip: Array[Light3D] = []

@export_group("Subtitle (Sinta berbicara)")
# Nama yang tampil kecil di atas teks. Kosongkan kalau tidak mau ada nama.
@export var nama_pembicara := "Sinta"
# DIALOG BEBAS: klik "Add Element" sebanyak yang kamu mau. Satu elemen = satu baris,
# format "Nama: teks" (contoh: "Sinta: Eh... ada orang di UKS?"). Tanpa "Nama:" dipakai
# Nama Pembicara di atas. Tiap baris harus DIKLIK untuk lanjut.
# Dialog yang tampil setelah gadis MUNCUL:
@export var dialog_muncul: Array[String] = []
# Dialog yang tampil setelah gadis HILANG:
@export var dialog_hilang: Array[String] = []
# Dipakai hanya kalau daftar dialog di atas kosong (satu baris saja).
@export var pesan_muncul := "Eh... ada orang di dalam UKS?"
@export var pesan_hilang := "Loh... kok dia hilang? Mungkin aku harus tanya guru di ruang guru."
# Objective sementara di kiri atas sejak gadis muncul sampai dia hilang.
# Setelah itu objective kembali ke tugas sebelumnya (mis. cari kunci).
# Kosong = objective tidak diganti.
@export var objective_saat_muncul := "Datangi penampakan di UKS."
# true = tugas pemicu (mis. "Cari kunci...") dicoret saat gadis hilang,
# digantikan tugas baru di bawah.
@export var selesaikan_tugas_pemicu := true
# Tugas baru yang muncul di HP setelah gadis hilang (opsional).
@export var tugas_setelah_hilang := "Pergi ke ruang guru."

@export_group("Suara")
# Backsound yang mulai diputar saat kamera mulai mengintip ke jendela.
# Berhenti (memudar) saat kedip-kedip dimulai. Kalau mau berulang, aktifkan Loop
# di tab Import file audionya.
@export var sfx_intip: AudioStream
@export_range(-40.0, 6.0) var volume_intip_db := 0.0
@export var fade_intip := 1.0
# Backsound yang diputar saat layar gelap / kedip-kedip.
@export var sfx_kedip: AudioStream
@export_range(-40.0, 6.0) var volume_kedip_db := 0.0
# Suara tambahan (3D, dari posisi gadis).
@export var sfx_muncul: AudioStream
@export var sfx_hilang: AudioStream
# Bus audio untuk backsound di atas (supaya ikut slider volume di Options).
@export var bus_suara := "SFX"

var _gadis: Node3D
var _zona_lihat: Area3D
var _zona_dekat: Area3D
var _di_zona_lihat := false
var _gadis_tampil := false
var _selesai := false
var _sedang_urutan := false
var _sedang_hilang := false
var _pemain_terkunci := false
var _waktu_muncul := 0

var _intip_player: AudioStreamPlayer
var _kedip_layer: CanvasLayer
var _kedip_rect: ColorRect
var _lampu_asli: Dictionary = {}


func _ready() -> void:
	_gadis = get_node_or_null("Gadis") as Node3D
	_zona_lihat = get_node_or_null("ZonaLihat") as Area3D
	_zona_dekat = get_node_or_null("ZonaDekat") as Area3D
	if _gadis == null or _zona_lihat == null or _zona_dekat == null:
		push_error("PenampakanUKS: butuh child bernama Gadis (Node3D), ZonaLihat (Area3D), dan ZonaDekat (Area3D).")
		set_physics_process(false)
		return

	_gadis.visible = false
	_zona_lihat.body_entered.connect(_on_lihat_masuk)
	_zona_lihat.body_exited.connect(_on_lihat_keluar)
	_zona_dekat.body_entered.connect(_on_dekat_masuk)


func _physics_process(_delta: float) -> void:
	if _selesai or _gadis_tampil or _sedang_urutan or not _di_zona_lihat:
		return
	if not _aktif():
		return
	if butuh_menghadap and not _menghadap_gadis():
		return
	_mulai_urutan()


func _on_lihat_masuk(body: Node3D) -> void:
	if _adalah_pemain(body):
		_di_zona_lihat = true
		if not _selesai and not _aktif():
			print("PenampakanUKS: belum aktif. Tugas pemicu: '%s' | Tugas di HP: %s" % [tugas_pemicu, PhoneUI.instance.tasks if PhoneUI.instance != null else []])


func _on_lihat_keluar(body: Node3D) -> void:
	if _adalah_pemain(body):
		_di_zona_lihat = false


func _on_dekat_masuk(body: Node3D) -> void:
	if _selesai or _sedang_urutan or not _gadis_tampil or not _adalah_pemain(body):
		return
	# Jaga-jaga kalau kedua zona saling menempel: beri jeda singkat setelah muncul
	if Time.get_ticks_msec() - _waktu_muncul < 400:
		return
	_hilangkan()


# =====================================================
# URUTAN MUNCUL: kamera mengintip -> gadis muncul -> subtitle (klik)
# =====================================================

func _mulai_urutan() -> void:
	if _sedang_urutan or _gadis_tampil or _selesai:
		return
	_sedang_urutan = true

	# Backsound saat mengintip (memudar masuk)
	_mulai_suara_intip()

	var rig := _ambil_rig()
	if rig.is_empty():
		# Kamera pemain tidak bisa diambil alih: gadis muncul saja
		_munculkan()
		await _dialog_urutan(dialog_muncul, pesan_muncul)
		_sedang_urutan = false
		return

	var cam: Camera3D = rig["cam"]
	var head: Node3D = rig["head"]
	var body: CharacterBody3D = rig["body"]

	_kunci_pemain(true)

	# Tujuan: posisi berdiri (opsional) dan arah pandang ke jendela
	var tujuan_pos := body.global_position
	var geser := false
	var pos_node := get_node_or_null("PosisiIntip") as Node3D
	if pos_node != null:
		tujuan_pos = Vector3(pos_node.global_position.x, body.global_position.y, pos_node.global_position.z)
		geser = true
	var cam_di_tujuan := cam.global_position + (tujuan_pos - body.global_position)
	var sudut := _hitung_sudut(cam, head, body, cam_di_tujuan, _titik_intip())
	var yaw_akhir := body.rotation.y + wrapf(sudut.x - body.rotation.y, -PI, PI)
	var fov_awal := cam.fov

	var tw := create_tween().set_parallel(true)
	tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(body, "rotation:y", yaw_akhir, durasi_intip)
	tw.tween_property(head, "rotation:x", sudut.y, durasi_intip)
	if zoom_intip > 0.0:
		tw.tween_property(cam, "fov", fov_awal - zoom_intip, durasi_intip)
	if geser:
		tw.tween_property(body, "global_position", tujuan_pos, durasi_intip)
	await tw.finished

	# Jeda tegang sebelum gadisnya kelihatan
	await get_tree().create_timer(jeda_sebelum_muncul).timeout
	_munculkan()
	await get_tree().create_timer(jeda_setelah_muncul).timeout

	# Dialog (tiap baris harus diklik untuk lanjut)
	await _dialog_urutan(dialog_muncul, pesan_muncul)

	# Kembalikan zoom dan kontrol
	if zoom_intip > 0.0 and is_instance_valid(cam):
		create_tween().tween_property(cam, "fov", fov_awal, 0.5)
	_kunci_pemain(false)
	_sedang_urutan = false


func _munculkan() -> void:
	_gadis.visible = true
	_gadis_tampil = true
	_waktu_muncul = Time.get_ticks_msec()
	_bunyi(sfx_muncul)
	if objective_saat_muncul != "" and PhoneUI.instance != null:
		PhoneUI.instance.set_objective_override(objective_saat_muncul)
	muncul.emit()


# =====================================================
# URUTAN HILANG: gelap / kedip-kedip -> gadis hilang -> terang -> subtitle (klik)
# =====================================================

func _hilangkan() -> void:
	if _sedang_hilang:
		return
	_sedang_hilang = true
	_selesai = true
	_sedang_urutan = true
	set_physics_process(false)

	var kunci_di_sini := not _pemain_terkunci
	if kunci_di_sini:
		_kunci_pemain(true)

	# Backsound mengintip memudar, backsound kedip masuk
	_hentikan_suara_intip(0.4)
	await _kedip_sampai_gelap()

	# Saat layar gelap total: gadis hilang begitu saja
	_gadis.visible = false
	_gadis_tampil = false
	_bunyi(sfx_hilang)
	if objective_saat_muncul != "" and PhoneUI.instance != null:
		PhoneUI.instance.clear_objective_override()
	if PhoneUI.instance != null:
		if selesaikan_tugas_pemicu and tugas_pemicu != "":
			PhoneUI.instance.complete_task(tugas_pemicu)
		if tugas_setelah_hilang != "":
			PhoneUI.instance.add_task(tugas_setelah_hilang)
	hilang.emit()

	await get_tree().create_timer(durasi_gelap).timeout
	await _terang_kembali()

	# Subtitle yang harus diklik
	await _dialog_urutan(dialog_hilang, pesan_hilang)

	if kunci_di_sini:
		_kunci_pemain(false)
	_sedang_urutan = false
	_sedang_hilang = false


# Layar langsung gelap, lalu kedip-kedip, berakhir gelap total.
func _kedip_sampai_gelap() -> void:
	_siapkan_kedip()
	_lampu_asli.clear()
	for l in lampu_kedip:
		if is_instance_valid(l):
			_lampu_asli[l] = l.visible

	_putar_2d(sfx_kedip, volume_kedip_db)

	for i in jumlah_kedip:
		_set_gelap(true)
		await get_tree().create_timer(randf_range(kedip_min, kedip_maks)).timeout
		_set_gelap(false)
		await get_tree().create_timer(randf_range(kedip_min, kedip_maks)).timeout
	_set_gelap(true)


func _terang_kembali() -> void:
	# Lampu kembali ke keadaan semula, layar memudar menjadi terang
	for l in lampu_kedip:
		if is_instance_valid(l):
			l.visible = bool(_lampu_asli.get(l, true))
	if _kedip_rect != null and is_instance_valid(_kedip_rect):
		var tw := create_tween()
		tw.tween_property(_kedip_rect, "modulate:a", 0.0, 0.4)
		await tw.finished
	_bersihkan_kedip()


func _siapkan_kedip() -> void:
	if _kedip_layer != null and is_instance_valid(_kedip_layer):
		return
	_kedip_layer = CanvasLayer.new()
	_kedip_layer.layer = 93
	_kedip_rect = ColorRect.new()
	_kedip_rect.color = Color.BLACK
	_kedip_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_kedip_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kedip_rect.modulate.a = 0.0
	_kedip_layer.add_child(_kedip_rect)
	add_child(_kedip_layer)


func _set_gelap(gelap: bool) -> void:
	if _kedip_rect == null or not is_instance_valid(_kedip_rect):
		return
	_kedip_rect.modulate.a = 1.0 if gelap else 0.0
	for l in lampu_kedip:
		if is_instance_valid(l):
			l.visible = (not gelap) and bool(_lampu_asli.get(l, true))


func _bersihkan_kedip() -> void:
	if _kedip_layer != null and is_instance_valid(_kedip_layer):
		_kedip_layer.queue_free()
	_kedip_layer = null
	_kedip_rect = null
	for l in lampu_kedip:
		if is_instance_valid(l) and _lampu_asli.has(l):
			l.visible = bool(_lampu_asli[l])


# =====================================================
# BACKSOUND
# =====================================================

func _putar_2d(s: AudioStream, db: float) -> AudioStreamPlayer:
	if s == null:
		return null
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	if AudioServer.get_bus_index(bus_suara) != -1:
		p.bus = bus_suara
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p


func _mulai_suara_intip() -> void:
	if sfx_intip == null:
		return
	_hentikan_suara_intip(0.05)
	_intip_player = _putar_2d(sfx_intip, -40.0)
	if _intip_player != null:
		create_tween().tween_property(_intip_player, "volume_db", volume_intip_db, maxf(fade_intip, 0.01))


func _hentikan_suara_intip(durasi: float) -> void:
	if _intip_player == null or not is_instance_valid(_intip_player):
		_intip_player = null
		return
	var p := _intip_player
	_intip_player = null
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -40.0, maxf(durasi, 0.01))
	tw.tween_callback(p.queue_free)


func _bunyi(s: AudioStream) -> void:
	if s == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	if AudioServer.get_bus_index("SFX") != -1:
		p.bus = "SFX"
	p.unit_size = 15.0
	add_child(p)
	p.global_position = _gadis.global_position
	p.finished.connect(p.queue_free)
	p.play()


# =====================================================
# KAMERA & KONTROL PEMAIN
# =====================================================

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


func _titik_intip() -> Vector3:
	var m := get_node_or_null("TitikIntip") as Node3D
	if m != null:
		return m.global_position
	return _gadis.global_position + Vector3(0, 0.4, 0)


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

	# Arah pandang kamera di ruang head saat pitch = 0
	var u := cam.transform.basis * Vector3(0, 0, -1)

	# Cari pitch yang membuat komponen vertikal cocok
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
	_pemain_terkunci = on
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


# Subtitle yang menunggu klik. Pemain dikunci selama subtitle tampil
# (kecuali sudah dikunci oleh urutan yang sedang berjalan).
# Memainkan daftar dialog satu per satu. Daftar kosong = pakai satu baris "cadangan".
func _dialog_urutan(baris: Array[String], cadangan: String) -> void:
	var daftar: Array[String] = []
	for b in baris:
		if b.strip_edges() != "":
			daftar.append(b.strip_edges())
	if daftar.is_empty() and cadangan.strip_edges() != "":
		daftar.append(cadangan.strip_edges())
	for b in daftar:
		var teks := b
		var siapa := nama_pembicara
		var i := teks.find(": ")
		if i > 0 and i <= 20:
			siapa = teks.left(i)
			teks = teks.substr(i + 2)
		await _dialog(teks, siapa)


func _dialog(teks: String, siapa := "") -> void:
	if teks == "":
		return
	var kunci_di_sini := not _pemain_terkunci
	if kunci_di_sini:
		_kunci_pemain(true)
	var d := DialogKlik.tampil(self, teks, siapa if siapa != "" else nama_pembicara)
	await d.selesai
	if kunci_di_sini:
		_kunci_pemain(false)


# =====================================================
# PENDUKUNG
# =====================================================

func _aktif() -> bool:
	if tugas_pemicu.strip_edges() == "":
		return true
	if PhoneUI.instance == null:
		return false
	# Dibandingkan tanpa peduli huruf besar-kecil, spasi di tepi, dan titik di akhir
	var target := _normal(tugas_pemicu)
	for t in PhoneUI.instance.tasks:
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


func _menghadap_gadis() -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var target := _gadis.global_position + Vector3(0, 0.3, 0)
	var arah := (target - cam.global_position).normalized()
	var depan := -cam.global_transform.basis.z
	return depan.dot(arah) > cos(deg_to_rad(sudut_pandang))


# =====================================================
# UNTUK TESTING (dipakai DevTools)
# =====================================================

# Memutar seluruh urutan (kamera mengintip, gadis muncul, subtitle)
func paksa_muncul() -> void:
	if _gadis == null:
		return
	_selesai = false
	set_physics_process(true)
	if not _gadis_tampil and not _sedang_urutan:
		_mulai_urutan()


# Memutar urutan kedip-kedip, gadis hilang, subtitle
func paksa_hilang() -> void:
	if _gadis == null:
		return
	_hilangkan()


# Kembalikan event seperti baru mulai (gadis disembunyikan, bisa terpicu lagi)
func reset_event() -> void:
	if _gadis == null:
		return
	_gadis.visible = false
	_gadis_tampil = false
	_selesai = false
	_sedang_urutan = false
	_sedang_hilang = false
	if _pemain_terkunci:
		_kunci_pemain(false)
	_hentikan_suara_intip(0.1)
	_bersihkan_kedip()
	_di_zona_lihat = false
	if objective_saat_muncul != "" and PhoneUI.instance != null and PhoneUI.instance.has_method("clear_objective_override"):
		PhoneUI.instance.clear_objective_override()
	for b in _zona_lihat.get_overlapping_bodies():
		if _adalah_pemain(b):
			_di_zona_lihat = true
	set_physics_process(true)
