class_name EventMusuhKertas
extends Node3D
# Event musuh + cari lembar nilai.
#
# Alur:
#   1. Pemicu (mis. BukuNadia selesai diambil) -> dialog awal -> gerbang DITUTUP & DIKUNCI
#      -> objective "Cari lembar nilai (0/2)".
#   2. Musuh muncul berkala. Tiap kali: bunyi peringatan (backsound) -> pemain punya
#      "Waktu Reaksi" detik.
#        - Saat waktunya habis pemain MENUNDUK (kamera menghadap ke bawah): pemain diam sebentar
#          sampai musuhnya hilang. Aman.
#        - Kalau TIDAK menunduk: musuh muncul tiba-tiba di depan pemain dan mencengkeram.
#          Mekanik tap: klik bulatan yang muncul di layar sampai cengkeraman lepas.
#   3. Tiap kertas diambil, objective berhitung (1/2) ... Kertas terakhir: objective baru,
#      musuh berhenti, gerbang dibuka kembali (bisa dimatikan).
#
# PASANG: Node3D di scene level + script ini. Musuh = child Node3D (model) di bawahnya.

signal mulai
signal peringatan
signal musuh_dihindari
signal musuh_mencengkeram
signal cengkeraman_lepas
signal tertangkap
signal pemain_kena(damage: float)
signal kertas_terkumpul(sudah: int, total: int)
signal selesai
signal _bulatan_selesai(ok: bool)

@export_group("Pemicu")
@export var pemicu: Node                         # mis. node BukuNadia
@export var sinyal_pemicu := "selesai"
@export var mulai_otomatis := false

@export_group("Musuh")
@export var model: Node3D                        # kosong = child Node3D pertama
@export var putar_model_derajat := 0.0
@export var animasi_diam := ""
@export var animasi_cengkeram := ""
@export var jarak_muncul := 1.3                  # muncul sejauh ini di depan pemain
@export var tinggi_pandang := 1.6
@export var pandang_ke_kepala := true
@export var naik_ke_wajah := 0.1
@export var kecepatan_kamera := 12.0

@export_group("Siklus musuh")
# false = tanpa musuh menunduk/cengkeram (event ini hanya menghitung kertas & objective).
# Pakai untuk lantai yang musuhnya diatur event lain (mis. musuh pengejar).
@export var musuh_menunduk_aktif := true
@export var jeda_pertama := 12.0                 # detik sampai musuh pertama kali muncul
@export var jeda_min := 25.0
@export var jeda_maks := 45.0
@export var waktu_reaksi := 3.0                  # dari bunyi peringatan sampai musuh muncul
@export var sudut_menunduk := 35.0               # derajat ke bawah dari garis datar = dianggap menunduk
@export var lama_diam_aman := 4.0                # pemain diam selama ini kalau menunduk
@export var teks_petunjuk := "Ada sesuatu yang mendekat... tundukkan pandanganmu!"
@export var petunjuk_sekali := true              # petunjuk hanya muncul pada peringatan pertama

@export_group("Tap tap")
@export var teks_tap := "Klik bulatan untuk melepaskan diri!"
@export var jumlah_tap := 6
@export var waktu_per_bulatan := 1.6
@export var radius_bulatan := 70.0
@export var damage_per_gagal := 5.0               # damage tiap bulatan terlewat (0 = tanpa)
@export var damage_tertangkap := 25.0             # damage tambahan kalau gagal lepas / tertangkap
@export var batas_gagal := 3                     # bulatan terlewat sebanyak ini = tertangkap
@export var ulang_scene_jika_kalah := false      # true = scene dimuat ulang saat tertangkap

@export_group("Gerbang")
@export var gerbang: Array[Node] = []            # gerbang yang dikunci saat event mulai
@export var buka_gerbang_setelah_kertas := true

@export_group("Kertas & objective")
@export var kertas: Array[Node] = []             # node-node KertasNilai
@export var jumlah_kertas := 2                   # dipakai kalau daftar Kertas kosong
@export var sembunyikan_sebelum_mulai := true    # false = kertas sudah kelihatan di awal (tetap baru bisa diambil setelah event mulai)
@export var tugas_cari := "Cari lembar nilai ({sudah}/{total})"
@export var tugas_semua_ketemu := "Cari jalan keluar dari sekolah."
# Objective lama yang dicoret saat event ini mulai (mis. "Turun ke lantai 2..." dari tahap sebelumnya).
@export var tugas_selesai_saat_mulai := ""

@export_group("Dialog")
@export var dialog_awal: Array[String] = []
@export var dialog_akhir: Array[String] = []
@export var dialog_klik := true

@export_group("Tekanan sebelum musuh muncul")
# Selama "waktu reaksi", layar terasa makin mencekam seolah ada yang mendekat.
@export var tekanan_aktif := true
@export var getar_kamera := 0.012                # getaran makin kuat mendekati akhir (0 = mati)
@export_range(0.5, 1.0) var zoom_fov := 0.88     # FOV mengecil pelan (makin kecil = makin sempit/menekan)
@export_range(0.0, 1.0) var kekuatan_vignette := 0.85 # tepi layar gelap kemerahan makin pekat
@export_range(0.0, 1.0) var redup_ambient := 0.55 # cahaya sekitar meredup (butuh WorldEnvironment)
@export var sfx_detak: AudioStream               # detak jantung / dengung, dimainkan saat tekanan mulai
@export_range(-30.0, 30.0, 0.5) var vol_detak := 0.0   # tambah/kurangi volume suara di atas (dB)

@export_group("Efek cekik")
@export var efek_cekik := true                   # layar memerah & bergetar saat dicekik
@export var getar_cekik := 0.02                  # kekuatan getar (0 = tanpa getar)

@export_group("Suara")
@export var sfx_awal: AudioStream
@export_range(-30.0, 30.0, 0.5) var vol_awal := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_peringatan: AudioStream          # tanda musuh muncul (backsound)
@export_range(-30.0, 30.0, 0.5) var vol_peringatan := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_muncul: AudioStream              # musuh tiba-tiba di depan pemain
@export_range(-30.0, 30.0, 0.5) var vol_muncul := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_aman: AudioStream                # saat pemain menunduk & musuh lewat
@export_range(-30.0, 30.0, 0.5) var vol_aman := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_tap: AudioStream                 # bulatan kena
@export_range(-30.0, 30.0, 0.5) var vol_tap := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_gagal: AudioStream               # bulatan terlewat
@export_range(-30.0, 30.0, 0.5) var vol_gagal := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_lepas: AudioStream               # cengkeraman lepas
@export_range(-30.0, 30.0, 0.5) var vol_lepas := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var debu_saat_hilang := true             # musuh menghilang jadi butiran debu
@export var warna_debu := Color(0.42, 0.38, 0.34, 0.85)
@export var sfx_hilang: AudioStream              # suara saat musuh menghilang
@export_range(-30.0, 30.0, 0.5) var vol_hilang := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var volume_db := 0.0
@export var musik_event: AudioStream             # backsound menegangkan, jalan dari event mulai sampai selesai (.ogg/.mp3 agar looping)
@export var volume_musik_db := -6.0
@export var musik_cengkeram: AudioStream         # backsound saat tertangkap (tap tap), berhenti saat lepas
@export var volume_cengkeram_db := -3.0
@export var redam_musik_event_db := -14.0        # musik event direndahkan segini selama tertangkap
@export var lama_fade_musik := 2.0

var _model: Node3D
var _ap: AnimationPlayer
var _skeleton: Skeleton3D
var _tulang := -1
var _mulai := false
var _selesai := false
var _musuh_jalan := false
var _dalam_kejadian := false
var _petunjuk_tampil := false
var _jumlah := 0
var _total := 0
var _tugas_sekarang := ""
var _ikuti := false
var _qte_aktif := false
var _bulatan_aktif := false
var _bulatan_pusat := Vector2.ZERO
var _bulatan_radius := 70.0
var _lapisan: CanvasLayer


class _Bulatan extends Control:
	var radius := 70.0
	var sisa := 1.0:
		set(v):
			sisa = v
			queue_redraw()

	func _draw() -> void:
		var c := Vector2(radius, radius)
		draw_circle(c, radius, Color(0.75, 0.05, 0.05, 0.35))
		draw_arc(c, radius - 3.0, -PI / 2.0, -PI / 2.0 + TAU * sisa, 64, Color(1.0, 0.3, 0.3, 0.95), 6.0, true)
		draw_arc(c, radius * 0.5, 0.0, TAU, 48, Color(1, 1, 1, 0.8), 3.0, true)


func _ready() -> void:
	_model = model
	if _model == null:
		for c in get_children():
			if c is Node3D:
				_model = c
				break
	if _model != null:
		_model.visible = false
		var aps := _model.find_children("*", "AnimationPlayer", true, false)
		if not aps.is_empty():
			_ap = aps[0] as AnimationPlayer
		_cari_tulang_kepala()
	else:
		push_warning("EventMusuhKertas: model musuh tidak ada. Jadikan model child node ini atau isi kolom Model.")

	_total = kertas.size() if not kertas.is_empty() else jumlah_kertas
	for k in kertas:
		if k == null:
			continue
		k.set("aktif", false)
		if k is Node3D and sembunyikan_sebelum_mulai:
			(k as Node3D).visible = false
		if k.has_signal("diambil"):
			k.connect("diambil", _kertas_diambil)
		else:
			push_warning("EventMusuhKertas: '%s' bukan KertasNilai (tidak ada sinyal 'diambil')." % k.name)

	if pemicu != null:
		if pemicu.has_signal(sinyal_pemicu):
			pemicu.connect(sinyal_pemicu, picu)
		else:
			push_warning("EventMusuhKertas: pemicu tidak punya sinyal '%s'." % sinyal_pemicu)
	if mulai_otomatis:
		picu.call_deferred()
	set_process(false)
	# Baris cek (hapus kalau sudah tidak perlu)
	print("EventMusuhKertas: siap. Pemicu=%s (sinyal '%s' ada=%s), Model=%s, Gerbang=%s, Kertas=%s" % [
		pemicu.name if pemicu != null else "KOSONG", sinyal_pemicu,
		pemicu != null and pemicu.has_signal(sinyal_pemicu),
		_model.name if _model != null else "KOSONG",
		gerbang.map(func(g): return g.name if g != null else "KOSONG"),
		kertas.map(func(k): return k.name if k != null else "KOSONG")])


# Bisa dipanggil dari script lain: $EventMusuhKertas.picu()
func picu() -> void:
	if _mulai:
		return
	print("EventMusuhKertas: DIPICU, event dimulai.")
	_mulai = true
	mulai.emit()
	_bunyi(sfx_awal, vol_awal)
	_mulai_musik()
	if not dialog_awal.is_empty():
		_kunci(true)
		await _mainkan_dialog(dialog_awal)
		_kunci(false)

	# Gerbang ditutup & dikunci
	for g in gerbang:
		if g == null:
			continue
		if g.has_method("tutup_dan_kunci"):
			g.tutup_dan_kunci()
		elif g.has_method("kunci"):
			g.kunci()

	# Kertas bisa diambil sekarang
	for k in kertas:
		if k == null:
			continue
		k.set("aktif", true)
		if k is Node3D:
			(k as Node3D).visible = true
	if tugas_selesai_saat_mulai.strip_edges() != "" and PhoneUI.instance != null:
		PhoneUI.instance.complete_task(tugas_selesai_saat_mulai)
	_perbarui_tugas()

	if musuh_menunduk_aktif:
		_musuh_jalan = true
		_siklus()


# =====================================================
# OBJECTIVE & KERTAS
# =====================================================

func _perbarui_tugas() -> void:
	var hp := PhoneUI.instance
	if hp == null:
		return
	var baru := tugas_cari.replace("{sudah}", str(_jumlah)).replace("{total}", str(_total))
	if _tugas_sekarang != "":
		hp.complete_task(_tugas_sekarang)
	hp.add_task(baru)
	_tugas_sekarang = baru


func _kertas_diambil(_a = null) -> void:
	if not _mulai or _selesai:
		return
	_jumlah += 1
	kertas_terkumpul.emit(_jumlah, _total)
	if _jumlah >= _total:
		_akhiri()
	else:
		_perbarui_tugas()


func _akhiri() -> void:
	_selesai = true
	_musuh_jalan = false
	while _dalam_kejadian:
		await get_tree().process_frame
	_hentikan_musik()
	var hp := PhoneUI.instance
	if hp != null:
		if _tugas_sekarang != "":
			hp.complete_task(_tugas_sekarang)
		if tugas_semua_ketemu.strip_edges() != "":
			hp.add_task(tugas_semua_ketemu)
	if buka_gerbang_setelah_kertas:
		for g in gerbang:
			if g != null and g.has_method("buka_kunci"):
				g.buka_kunci()
	if not dialog_akhir.is_empty():
		_kunci(true)
		await _mainkan_dialog(dialog_akhir)
		_kunci(false)
	selesai.emit()


# =====================================================
# SIKLUS MUSUH
# =====================================================

func _siklus() -> void:
	var tunggu := jeda_pertama
	while _musuh_jalan:
		await get_tree().create_timer(tunggu).timeout
		if not _musuh_jalan:
			break
		await _kejadian()
		tunggu = randf_range(minf(jeda_min, jeda_maks), maxf(jeda_min, jeda_maks))


func _kejadian() -> void:
	_dalam_kejadian = true
	peringatan.emit()
	_bunyi(sfx_peringatan, vol_peringatan)
	var hp := PhoneUI.instance
	if hp != null and teks_petunjuk != "" and not (petunjuk_sekali and _petunjuk_tampil):
		hp.show_toast(teks_petunjuk, waktu_reaksi)
	_petunjuk_tampil = true
	_tekanan_mulai()

	await get_tree().create_timer(waktu_reaksi).timeout
	_tekanan_selesai()
	if not _musuh_jalan:
		_dalam_kejadian = false
		return

	if _sedang_menunduk():
		_kunci(true)
		_bunyi(sfx_aman, vol_aman)
		await get_tree().create_timer(lama_diam_aman).timeout
		_kunci(false)
		musuh_dihindari.emit()
	else:
		await _cengkeram()
	_dalam_kejadian = false


func _sedang_menunduk() -> bool:
	var rig := _ambil_rig()
	if rig.is_empty():
		return false
	var cam: Camera3D = rig["cam"]
	var maju := -cam.global_transform.basis.z
	return maju.y <= -sin(deg_to_rad(sudut_menunduk))


# =====================================================
# CENGKERAMAN & TAP TAP
# =====================================================

func _cengkeram() -> void:
	var rig := _ambil_rig()
	if rig.is_empty() or _model == null:
		return
	var cam: Camera3D = rig["cam"]
	var body: CharacterBody3D = rig["body"]
	musuh_mencengkeram.emit()
	_kunci(true)

	# Muncul di depan pemain (mengikuti arah pandang, mendatar). Tembok di depan = lebih dekat.
	var maju := -cam.global_transform.basis.z
	maju.y = 0.0
	maju = maju.normalized() if maju.length() > 0.01 else Vector3.FORWARD
	var jarak := jarak_muncul
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + maju * (jarak + 0.4))
	q.exclude = [body.get_rid()]
	q.collide_with_areas = false
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	if not h.is_empty():
		jarak = maxf(cam.global_position.distance_to(h["position"]) - 0.5, 0.6)
	var pos := body.global_position + maju * jarak
	_model.global_position = pos
	_hadap(body.global_position)
	_model.visible = true
	_putar(animasi_cengkeram if animasi_cengkeram != "" else animasi_diam)
	_bunyi(sfx_muncul, vol_muncul)
	_ikuti = true
	set_process(true)
	_efek_kamera()
	await get_tree().create_timer(0.5).timeout

	_efek_cekik(true)
	_musik_cengkeram(true)
	var lepas: bool = await _qte()
	_efek_cekik(false)
	_musik_cengkeram(false)

	_ikuti = false
	set_process(false)
	_hilang_debu()
	_putar(animasi_diam)
	if lepas:
		_bunyi(sfx_lepas, vol_lepas)
		await _potong(0.15)
		_kunci(false)
		cengkeraman_lepas.emit()
	else:
		tertangkap.emit()
		_beri_damage(damage_tertangkap)
		if ulang_scene_jika_kalah:
			get_tree().reload_current_scene()
			return
		await _potong(0.3)
		_kunci(false)


func _qte() -> bool:
	var mode0 := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_lapisan = CanvasLayer.new()
	_lapisan.layer = 95
	add_child(_lapisan)

	var info := Label.new()
	info.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	info.offset_top = 60
	info.grow_horizontal = Control.GROW_DIRECTION_BOTH
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.add_theme_font_size_override("font_size", 30)
	info.add_theme_color_override("font_color", Color(0.95, 0.9, 0.85))
	info.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	info.add_theme_constant_override("outline_size", 8)
	_lapisan.add_child(info)

	var berhasil := 0
	var gagal := 0
	_qte_aktif = true
	while berhasil < jumlah_tap and gagal < batas_gagal:
		info.text = "%s\n%d / %d" % [teks_tap, berhasil, jumlah_tap]
		var ok: bool = await _satu_bulatan()
		if ok:
			berhasil += 1
			_bunyi(sfx_tap, vol_tap)
		else:
			gagal += 1
			_bunyi(sfx_gagal, vol_gagal)
			_efek_kamera()
			_beri_damage(damage_per_gagal)
			if _pemain_mati():
				break
	_qte_aktif = false
	_lapisan.queue_free()
	_lapisan = null
	Input.mouse_mode = mode0
	return berhasil >= jumlah_tap


func _satu_bulatan() -> bool:
	var ukuran := get_viewport().get_visible_rect().size
	var r := radius_bulatan
	var tepi := r + 80.0
	var pusat := Vector2(
		randf_range(tepi, maxf(ukuran.x - tepi, tepi + 1.0)),
		randf_range(tepi + 60.0, maxf(ukuran.y - tepi, tepi + 61.0)))
	var b := _Bulatan.new()
	b.radius = r
	b.size = Vector2(r * 2.0, r * 2.0)
	b.position = pusat - Vector2(r, r)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lapisan.add_child(b)
	_bulatan_pusat = pusat
	_bulatan_radius = r
	_bulatan_aktif = true

	var tw := create_tween()
	tw.tween_property(b, "sisa", 0.0, waktu_per_bulatan)
	tw.finished.connect(func():
		if _bulatan_aktif:
			_bulatan_aktif = false
			_bulatan_selesai.emit(false))
	var ok: bool = await _bulatan_selesai
	tw.kill()
	b.queue_free()
	return ok


func _input(event: InputEvent) -> void:
	if not (_qte_aktif and _bulatan_aktif):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.position.distance_to(_bulatan_pusat) <= _bulatan_radius * 1.15:
			_bulatan_aktif = false
			get_viewport().set_input_as_handled()
			_bulatan_selesai.emit(true)


# =====================================================
# KAMERA, ANIMASI, PEMAIN
# =====================================================

func _process(delta: float) -> void:
	if _ikuti:
		_ikuti_kamera(delta)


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
		var k := 0.05 * (1.0 - t)
		cam.h_offset = randf_range(-k, k)
		cam.v_offset = randf_range(-k, k), 0.0, 1.0, 0.7)
	tw.tween_callback(func():
		cam.h_offset = 0.0
		cam.v_offset = 0.0)


# Layar hitam sekejap
func _potong(lama: float) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 94
	var kotak := ColorRect.new()
	kotak.color = Color.BLACK
	kotak.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	kotak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(kotak)
	add_child(layer)
	await get_tree().create_timer(lama).timeout
	layer.queue_free()


func _putar(nama: String) -> void:
	if nama == "" or _ap == null:
		return
	if not _ap.has_animation(nama):
		push_warning("EventMusuhKertas: animasi '%s' tidak ada. Yang tersedia: %s" % [nama, _ap.get_animation_list()])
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
# TEKANAN: layar terasa mencekam sebelum musuh muncul
# =====================================================

var _tek_tw: Tween
var _tek_layer: CanvasLayer
var _tek_mat: ShaderMaterial
var _tek_fov := 0.0
var _tek_env: Environment
var _tek_amb := 0.0


func _tekanan_mulai() -> void:
	if not tekanan_aktif:
		return
	_tekanan_selesai()
	_bunyi(sfx_detak, vol_detak)
	var lama := maxf(waktu_reaksi, 0.2)

	# vignette kemerahan makin pekat + berdenyut
	_tek_layer = CanvasLayer.new()
	_tek_layer.layer = 88
	add_child(_tek_layer)
	var kotak := ColorRect.new()
	kotak.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	kotak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float kekuatan = 0.0;
uniform float denyut = 0.0;
void fragment() {
	float d = distance(UV, vec2(0.5));
	float v = smoothstep(0.2, 0.8, d);
	COLOR = vec4(0.2, 0.0, 0.0, v * (kekuatan + denyut));
}"""
	_tek_mat = ShaderMaterial.new()
	_tek_mat.shader = sh
	kotak.material = _tek_mat
	_tek_mat.set_shader_parameter("kekuatan", 0.0)
	_tek_mat.set_shader_parameter("denyut", 0.0)
	_tek_layer.add_child(kotak)

	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_tek_fov = cam.fov
	var we := get_tree().root.find_children("*", "WorldEnvironment", true, false)
	if not we.is_empty():
		_tek_env = (we[0] as WorldEnvironment).environment
		if _tek_env != null:
			_tek_amb = _tek_env.ambient_light_energy

	_tek_tw = create_tween().set_parallel(true)
	_tek_tw.tween_property(_tek_mat, "shader_parameter/kekuatan", kekuatan_vignette * 0.7, lama).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tek_tw.tween_method(func(t: float):
		# denyut makin cepat mendekati akhir
		var laju := lerpf(5.0, 14.0, t)
		_tek_mat.set_shader_parameter("denyut", (0.5 + 0.5 * sin(t * lama * laju)) * kekuatan_vignette * 0.3 * t), 0.0, 1.0, lama)
	if cam != null:
		if zoom_fov < 1.0:
			_tek_tw.tween_property(cam, "fov", _tek_fov * zoom_fov, lama).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		if getar_kamera > 0.0:
			_tek_tw.tween_method(func(t: float):
				var k := getar_kamera * t * t
				cam.h_offset = randf_range(-k, k)
				cam.v_offset = randf_range(-k, k), 0.0, 1.0, lama * 0.97)
	if _tek_env != null and redup_ambient < 1.0:
		_tek_tw.tween_property(_tek_env, "ambient_light_energy", _tek_amb * redup_ambient, lama)


func _tekanan_selesai() -> void:
	if _tek_tw != null and _tek_tw.is_valid():
		_tek_tw.kill()
	_tek_tw = null
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		cam.h_offset = 0.0
		cam.v_offset = 0.0
		if _tek_fov > 0.0:
			create_tween().tween_property(cam, "fov", _tek_fov, 0.5)
	_tek_fov = 0.0
	if _tek_env != null:
		create_tween().tween_property(_tek_env, "ambient_light_energy", _tek_amb, 0.8)
		_tek_env = null
	if _tek_layer != null and is_instance_valid(_tek_layer):
		var l := _tek_layer
		_tek_layer = null
		var kotak := l.get_child(0) as Control
		var tw := create_tween()
		tw.tween_property(_tek_mat, "shader_parameter/kekuatan", 0.0, 0.8)
		tw.parallel().tween_property(_tek_mat, "shader_parameter/denyut", 0.0, 0.3)
		tw.tween_callback(l.queue_free)


# =====================================================
# BACKSOUND EVENT
# =====================================================

var _musik: AudioStreamPlayer


func _mulai_musik() -> void:
	if musik_event == null or _musik != null:
		return
	if "loop" in musik_event:
		musik_event.loop = true
	_musik = AudioStreamPlayer.new()
	_musik.stream = musik_event
	_musik.volume_db = -40.0
	if AudioServer.get_bus_index("Music") != -1:
		_musik.bus = "Music"
	get_tree().root.add_child(_musik)
	_musik.play()
	create_tween().tween_property(_musik, "volume_db", volume_musik_db, maxf(lama_fade_musik, 0.01))


func _hentikan_musik() -> void:
	if _musik == null or not is_instance_valid(_musik):
		return
	var m := _musik
	_musik = null
	var tw := create_tween()
	tw.tween_property(m, "volume_db", -40.0, maxf(lama_fade_musik, 0.01))
	tw.tween_callback(m.queue_free)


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


# =====================================================
# EFEK SAAT DICEKIK: layar memerah & bergetar
# =====================================================

var _cek_layer: CanvasLayer
var _cek_tw: Tween
var _cek_tw2: Tween


func _efek_cekik(on: bool) -> void:
	for t in [_cek_tw, _cek_tw2]:
		if t != null and t.is_valid():
			t.kill()
	_cek_tw = null
	_cek_tw2 = null
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		cam.h_offset = 0.0
		cam.v_offset = 0.0
	if _cek_layer != null and is_instance_valid(_cek_layer):
		var l := _cek_layer
		_cek_layer = null
		var k := l.get_child(0) as Control
		var tw := create_tween()
		tw.tween_property(k, "modulate:a", 0.0, 0.4)
		tw.tween_callback(l.queue_free)
	if not on or not efek_cekik:
		return

	_cek_layer = CanvasLayer.new()
	_cek_layer.layer = 93
	add_child(_cek_layer)
	var kotak := ColorRect.new()
	kotak.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	kotak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float kekuatan = 0.4;
void fragment() {
	float d = distance(UV, vec2(0.5));
	float v = smoothstep(0.15, 0.75, d);
	COLOR = vec4(0.55, 0.0, 0.0, kekuatan * (0.35 + 0.65 * v));
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("kekuatan", 0.4)
	kotak.material = mat
	_cek_layer.add_child(kotak)
	_cek_tw = kotak.create_tween().set_loops()
	_cek_tw.tween_property(mat, "shader_parameter/kekuatan", 0.65, 0.25)
	_cek_tw.tween_property(mat, "shader_parameter/kekuatan", 0.35, 0.3)
	if cam != null and getar_cekik > 0.0:
		_cek_tw2 = create_tween().set_loops()
		_cek_tw2.tween_method(func(_t: float):
			cam.h_offset = randf_range(-getar_cekik, getar_cekik)
			cam.v_offset = randf_range(-getar_cekik, getar_cekik), 0.0, 1.0, 0.04)


# =====================================================
# BACKSOUND SAAT TERTANGKAP
# =====================================================

var _mus_ceng: AudioStreamPlayer


func _musik_cengkeram(on: bool) -> void:
	if _musik != null and is_instance_valid(_musik):
		var target := (volume_musik_db + redam_musik_event_db) if on else volume_musik_db
		create_tween().tween_property(_musik, "volume_db", target, 0.4)
	if on:
		if musik_cengkeram == null:
			return
		if "loop" in musik_cengkeram:
			musik_cengkeram.loop = true
		_mus_ceng = AudioStreamPlayer.new()
		_mus_ceng.stream = musik_cengkeram
		_mus_ceng.volume_db = volume_cengkeram_db
		if AudioServer.get_bus_index("Music") != -1:
			_mus_ceng.bus = "Music"
		get_tree().root.add_child(_mus_ceng)
		_mus_ceng.play()
	elif _mus_ceng != null and is_instance_valid(_mus_ceng):
		var m := _mus_ceng
		_mus_ceng = null
		var tw := create_tween()
		tw.tween_property(m, "volume_db", -40.0, 0.5)
		tw.tween_callback(m.queue_free)


# =====================================================
# DAMAGE KE PEMAIN
# =====================================================

func _pemain_mati() -> bool:
	var rig := _ambil_rig()
	if rig.is_empty():
		return false
	return bool(rig["body"].get("is_dead"))


func _beri_damage(jumlah: float) -> void:
	if jumlah <= 0.0:
		return
	var rig := _ambil_rig()
	if rig.is_empty():
		return
	var body: Node = rig["body"]
	pemain_kena.emit(jumlah)
	_kilat_damage()
	for nama in ["take_damage", "terima_damage", "kena_damage", "damage_pemain"]:
		if body.has_method(nama):
			body.call(nama, jumlah)
			return
	print("EventMusuhKertas: pemain kena %.1f damage, tapi script pemain tidak punya fungsi take_damage." % jumlah)


func _kilat_damage() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 96
	var kotak := ColorRect.new()
	kotak.color = Color(0.7, 0.0, 0.0, 0.4)
	kotak.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	kotak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(kotak)
	add_child(layer)
	var tw := create_tween()
	tw.tween_property(kotak, "color:a", 0.0, 0.45)
	tw.tween_callback(layer.queue_free)
