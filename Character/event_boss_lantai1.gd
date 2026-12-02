class_name EventBossLantai1
extends Node3D
# Boss lantai 1.
#
# Alur:
#   1. Syarat terpenuhi (mis. kertas lantai 2 selesai) + pemain turun & masuk ZonaPicu
#      -> cutscene 2D (isi "Adegan") -> boss muncul di TitikMuncul, kamera menyorot &
#      mendekat ke boss -> pertarungan.
#   2. Boss memanggil KEMBARAN yang mengejar & menyerang pemain.
#   3. Cara menyerang: KEJUT CAHAYA = nyalakan senter HP (dari mati ke nyala) ke arah musuh.
#      Senter yang dibiarkan menyala TIDAK melukai. Harus dimatikan lalu dinyalakan lagi.
#        - Kembaran kena kejut sekali  -> mati & hilang.
#        - Boss kena kejut             -> nyawa berkurang (ada health bar).
#   4. Nyawa boss habis -> boss & kembaran hilang, objective berganti, gerbang dibuka.
#
# SUSUNAN NODE (semua di dalam satu Node3D yang diberi script ini):
#   EventBossLantai1 (Node3D + script ini)
#   ├── ModelBoss          model boss (child Node3D pertama; disembunyikan sampai event mulai)
#   ├── ZonaPicu           Area3D + CollisionShape3D di lantai 1 (area pemicu setelah turun)
#   ├── TitikMuncul        Marker3D tempat boss berdiri
#   └── Kembaran1, Kembaran2 ...  Marker3D tempat kembaran muncul (opsional; tanpa ini
#                                 kembaran muncul melingkar di sekitar boss)
# Kembaran dibuat dengan menggandakan ModelBoss.

signal mulai
signal sorot_selesai
signal nyawa_berubah(sisa: int, total: int)
signal pemain_kena(damage: float)
signal boss_kalah
signal selesai

enum {TUNGGU, CUTSCENE, SOROT, LAWAN, BERES, CEKIK}

@export_group("Pemicu")
@export var syarat: Node                         # mis. EventMusuh2 (sinyal "selesai"). Kosong = tanpa syarat
@export var sinyal_syarat := "selesai"
@export var mulai_otomatis := false
@export var grup_pemain := ""

@export_group("Cutscene 2D")
# "Adegan" diputar DI AKHIR: setelah boss kalah, menjatuhkan barang, dan Sinta mengambilnya.
# Klik "Add Element" > New CutsceneAdegan, isi Gambar/Siapa/Teks.
@export var adegan: Array[CutsceneAdegan] = []
# Opsional: cutscene sebelum boss muncul (kosongkan kalau mau langsung menyorot boss).
@export var adegan_awal: Array[CutsceneAdegan] = []

@export_group("Barang jatuhan boss")
# Saat boss kalah: barang jatuh dari boss, kamera menyorotnya, lalu Sinta mengambilnya.
@export var barang: Node3D                       # kosong = child bernama "BarangJatuh" (disembunyikan sampai boss kalah)
@export var nama_item := ""                      # masuk ke inventori HP kalau diisi
@export var deskripsi_item := ""
@export var tinggi_jatuh := 1.4                  # barang jatuh dari setinggi ini di atas boss
@export var lama_fokus_barang := 1.8             # kamera menyorot barang sebelum diambil
@export var dialog_ambil: Array[String] = []     # "Nama: teks" setelah barang diambil
@export var sfx_jatuh: AudioStream
@export_range(-30.0, 30.0, 0.5) var vol_jatuh := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_ambil: AudioStream
@export_range(-30.0, 30.0, 0.5) var vol_ambil := 0.0   # tambah/kurangi volume suara di atas (dB)

@export_group("Boss")
@export var model: Node3D                        # kosong = child Node3D pertama
@export var putar_model_derajat := 0.0
@export var nama_boss := "???"
@export var nyawa_boss := 8                      # berapa kali kejut cahaya sampai boss kalah
@export var animasi_diam := ""
@export var animasi_panggil := ""                # saat boss memanggil kembaran
@export var animasi_kena := ""                   # saat boss terkena kejut
@export var mulai_animasi_kena := 0.0            # potong: mulai dari detik ke-berapa
@export var lama_animasi_kena := 0.6             # potong: dimainkan berapa detik, lalu kembali ke diam
@export var animasi_mati := ""
@export var lama_animasi_mati := 1.5
@export var tinggi_pandang := 1.6                # cadangan kalau tulang kepala tak ketemu
@export var pandang_ke_kepala := true
@export var naik_ke_wajah := 0.1

@export_group("Sorot kamera")
@export var lama_sorot := 3.0
@export var kecepatan_kamera := 6.0
@export var zoom_sorot := 0.8                    # FOV dikali ini selama menyorot (makin kecil = makin mendekat)
@export var maju_saat_sorot := 0.0               # pemain didorong maju sejauh ini (meter) ke arah boss
@export var dialog_sorot: Array[String] = []     # "Nama: teks" (opsional)
@export var dialog_klik := true

@export_group("Skill boss: panggil kembaran")
@export var jeda_skill_min := 6.0
@export var jeda_skill_maks := 10.0
@export var jumlah_kembaran := 2                 # sekali panggil
@export var maks_kembaran_hidup := 4
@export var waktu_panggil := 1.0                 # jeda animasi panggil sampai kembaran muncul
@export var radius_muncul := 3.0                 # kalau tanpa marker Kembaran: muncul melingkar sejauh ini dari boss
@export var kembaran_tampilan_beda := false      # true = kembaran diberi lapisan warna (warna_kembaran)
@export var warna_kembaran := Color(0.08, 0.05, 0.05, 0.45)
@export var warna_debu := Color(0.42, 0.38, 0.34, 0.85)   # warna butiran debu saat muncul/mati

@export_group("Skill boss: cekik")
@export_range(0.0, 1.0) var peluang_cekik := 0.4 # tiap skill: peluang memilih cekik (sisanya panggil kembaran)
@export var peringatan_cekik := 0.9              # boss menjerit dulu sebelum menerjang
@export var jarak_berhenti_cekik := 1.3
@export var animasi_cekik := ""
@export var waktu_cekik := 6.0                   # batas waktu tap
@export var tap_dibutuhkan := 14                 # jumlah tap untuk lepas
@export var peluruh_tap := 2.0                   # progres turun per detik kalau berhenti tap
@export var damage_cekik := 25.0                 # kalau gagal lepas
@export var animasi_stun := ""
@export var lama_stun := 5.0
@export var damage_kejut_saat_stun := 2          # saat stun, 1 kejut mengurangi segini nyawa
@export var kembali_ke_titik := true             # setelah stun boss mundur ke TitikMuncul

@export_group("Kembaran")
@export var kecepatan_kembaran := 3.4
@export var animasi_kembaran_jalan := ""
@export var jarak_serang_kembaran := 1.1
@export var damage_kembaran := 10.0
@export var jeda_serangan_kembaran := 1.5

@export_group("Kejut cahaya")
@export var kejut_saat_menyala := true           # kejut terjadi saat senter dinyalakan (dari mati)
@export var kejut_saat_mati := false             # centang juga kalau mematikan senter dihitung kejut
@export var sudut_cahaya := 30.0                 # musuh harus dalam sudut ini dari tengah layar
@export var jarak_cahaya := 14.0
@export var cooldown_kejut := 1.5                # detik: setelah satu kejut, kejut berikutnya baru dihitung setelah ini
@export var tampilkan_bar_cooldown := true       # bar kecil di bawah layar yang terisi saat cooldown
@export var cek_halangan := true
@export var kilat_layar := true                  # layar berkedip putih tipis saat kejut

@export_group("Suasana & musik")
@export var musik_boss: AudioStream              # pakai .ogg / .mp3 supaya otomatis looping
@export var volume_musik_db := -4.0
@export var lama_fade_musik := 2.5
@export var suasana_gelap := true                # redupkan cahaya + kabut merah saat bertarung
@export_range(0.0, 1.0) var redup_ambient := 0.3 # cahaya sekitar jadi segini dari aslinya
@export_range(0.0, 1.0) var redup_lampu_arah := 0.35
@export var warna_kabut := Color(0.18, 0.02, 0.02)
@export var kepadatan_kabut := 0.035
@export var vignette_merah := true               # tepi layar gelap kemerahan berdenyut
@export var lampu_berkedip := true               # lampu sesekali padam sekejap
@export var jeda_kedip_min := 3.0
@export var jeda_kedip_maks := 8.0

@export_group("Objective")
@export var tugas_selesai_saat_mulai := ""       # mis. "Turun ke lantai 1." (dicoret saat boss muncul)
@export var tugas_boss := "Kalahkan makhluk itu: nyalakan dan matikan senter HP ke arahnya."
@export var tugas_setelah := "Cari jalan keluar dari sekolah."

@export_group("Setelah boss kalah")
@export var gerbang: Array[Node] = []            # gerbang yang dibuka (buka_kunci) setelah boss kalah
@export var dialog_akhir: Array[String] = []

@export_group("Efek cekik")
@export var efek_cekik := true                   # layar memerah & bergetar saat dicekik
@export var getar_cekik := 0.02                  # kekuatan getar (0 = tanpa getar)

@export_group("Suara")
@export var sfx_sorot: AudioStream
@export_range(-30.0, 30.0, 0.5) var vol_sorot := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_panggil: AudioStream
@export_range(-30.0, 30.0, 0.5) var vol_panggil := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_kejut: AudioStream               # tiap kali senter dinyalakan sebagai kejut
@export_range(-30.0, 30.0, 0.5) var vol_kejut := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_kena_boss: AudioStream
@export_range(-30.0, 30.0, 0.5) var vol_kena_boss := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_kembaran_mati: AudioStream
@export_range(-30.0, 30.0, 0.5) var vol_kembaran_mati := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_kena_pemain: AudioStream
@export_range(-30.0, 30.0, 0.5) var vol_kena_pemain := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_boss_kalah: AudioStream
@export_range(-30.0, 30.0, 0.5) var vol_boss_kalah := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_langkah_kembaran: Array[AudioStream] = []
@export_range(-30.0, 30.0, 0.5) var vol_langkah_kembaran := 0.0
@export var sfx_kembaran_muncul: AudioStream
@export_range(-30.0, 30.0, 0.5) var vol_kembaran_muncul := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_peringatan_cekik: AudioStream    # jeritan sebelum menerjang
@export_range(-30.0, 30.0, 0.5) var vol_peringatan_cekik := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_cekik: AudioStream               # saat mencengkeram
@export_range(-30.0, 30.0, 0.5) var vol_cekik := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var sfx_lepas: AudioStream               # saat berhasil lepas / boss stun
@export var sfx_cooldown: AudioStream            # saat senter dinyalakan tapi masih cooldown (klik kosong)
@export_range(-30.0, 30.0, 0.5) var vol_cooldown := 0.0
@export_range(-30.0, 30.0, 0.5) var vol_lepas := 0.0   # tambah/kurangi volume suara di atas (dB)
@export var jeda_langkah := 0.5
@export var volume_db := 0.0

var _fase := TUNGGU
var _model: Node3D
var _ap: AnimationPlayer
var _skeleton: Skeleton3D
var _tulang := -1
var _zona: Area3D
var _titik_muncul: Node3D
var _titik_kembaran: Array[Node3D] = []
var _siap := false
var _ikuti := false
var _nyawa := 0
var _kembaran: Array[Dictionary] = []
var _waktu_kejut := 0.0
var _bar_cd: ProgressBar
var _label_cd: Label
var _wadah_cd: Control
var _tw_cd: Tween
var _lapisan_hud: CanvasLayer
var _bar: ProgressBar
var _skill_jalan := false
var _fov_awal := 0.0
var _barang: Node3D
var _fokus_barang := false
var _stun := false
var _musik: AudioStreamPlayer
var _env_asli := {}
var _lampu_asli: Array = []
var _env: Environment
var _vignette: ColorRect
var _tap_aktif := false
var _tap_progres := 0.0


func _ready() -> void:
	_model = model
	if _model == null:
		for c in get_children():
			if c is Node3D and not (c is Area3D) and not (c is Marker3D) and not String(c.name).begins_with("Barang"):
				_model = c
				break
	if _model == null:
		push_warning("EventBossLantai1: model boss tidak ada. Jadikan model child node ini atau isi kolom Model.")
		set_physics_process(false)
		return
	_model.visible = false
	_barang = barang if barang != null else get_node_or_null("BarangJatuh") as Node3D
	if _barang != null:
		_barang.visible = false
	var aps := _model.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		_ap = aps[0] as AnimationPlayer
	_cari_tulang_kepala()
	_zona = get_node_or_null("ZonaPicu") as Area3D
	_titik_muncul = get_node_or_null("TitikMuncul") as Node3D
	for c in get_children():
		if c is Node3D and String(c.name).begins_with("Kembaran"):
			_titik_kembaran.append(c)

	_siap = syarat == null
	if syarat != null:
		if syarat.has_signal(sinyal_syarat):
			syarat.connect(sinyal_syarat, _syarat_terpenuhi)
		else:
			push_warning("EventBossLantai1: Syarat tidak punya sinyal '%s'." % sinyal_syarat)
	if _zona == null and not mulai_otomatis:
		push_warning("EventBossLantai1: tambahkan child Area3D bernama 'ZonaPicu' (atau centang Mulai Otomatis).")
	if mulai_otomatis:
		_siap = true
		_mulai.call_deferred()
	set_process(false)
	print("EventBossLantai1: siap. Model=%s, ZonaPicu=%s, TitikMuncul=%s, TitikKembaran=%d, Syarat terpenuhi=%s" % [
		_model.name, _zona != null, _titik_muncul != null, _titik_kembaran.size(), _siap])


func _syarat_terpenuhi(_a = null) -> void:
	_siap = true
	print("EventBossLantai1: syarat terpenuhi, menunggu pemain masuk ZonaPicu.")


func _physics_process(delta: float) -> void:
	_waktu_kejut = maxf(_waktu_kejut - delta, 0.0)
	match _fase:
		TUNGGU:
			if _siap and _zona != null and _pemain_di(_zona):
				_mulai()
		LAWAN:
			_hadap_pelan(delta)
			_gerak_kembaran(delta)


func _process(dt: float) -> void:
	if _ikuti:
		_ikuti_kamera(dt)


# =====================================================
# MULAI: CUTSCENE -> SOROT
# =====================================================

func _mulai() -> void:
	if _fase != TUNGGU:
		return
	_fase = CUTSCENE
	mulai.emit()
	print("EventBossLantai1: DIPICU.")
	_kunci(true)

	if not adegan_awal.is_empty():
		var c := CutsceneSisip.new()
		c.adegan = adegan_awal
		get_tree().root.add_child(c)
		await c.selesai

	# Boss muncul
	_fase = SOROT
	if _titik_muncul != null:
		_model.global_position = _titik_muncul.global_position
	var rig := _ambil_rig()
	if not rig.is_empty():
		_hadap((rig["body"] as Node3D).global_position)
	_model.visible = true
	_putar(animasi_diam)
	_bunyi(sfx_sorot, vol_sorot)

	# Kamera menyorot & mendekati boss
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		_fov_awal = cam.fov
		create_tween().tween_property(cam, "fov", _fov_awal * zoom_sorot, lama_sorot).set_trans(Tween.TRANS_SINE)
	if maju_saat_sorot > 0.0 and not rig.is_empty():
		var body: Node3D = rig["body"]
		var arah := _model.global_position - body.global_position
		arah.y = 0.0
		if arah.length() > 0.01:
			create_tween().tween_property(body, "global_position", body.global_position + arah.normalized() * minf(maju_saat_sorot, maxf(arah.length() - 2.0, 0.0)), lama_sorot).set_trans(Tween.TRANS_SINE)
	_ikuti = true
	set_process(true)
	await get_tree().create_timer(lama_sorot).timeout
	await _mainkan_dialog(dialog_sorot)
	_ikuti = false
	set_process(false)
	if cam != null:
		create_tween().tween_property(cam, "fov", _fov_awal, 0.4)
	_kunci(false)

	var hp := PhoneUI.instance
	if hp != null:
		if tugas_selesai_saat_mulai.strip_edges() != "":
			hp.complete_task(tugas_selesai_saat_mulai)
		if tugas_boss.strip_edges() != "":
			hp.add_task(tugas_boss)
	sorot_selesai.emit()
	_mulai_lawan()


# =====================================================
# PERTARUNGAN
# =====================================================

func _mulai_lawan() -> void:
	_fase = LAWAN
	_nyawa = maxi(nyawa_boss, 1)
	_buat_hud()
	nyawa_berubah.emit(_nyawa, nyawa_boss)
	var hp := PhoneUI.instance
	if hp != null:
		if not hp.flashlight_changed.is_connected(_senter_berubah):
			hp.flashlight_changed.connect(_senter_berubah)
	_skill_jalan = true
	_mulai_musik()
	_suasana_mulai()
	_siklus_skill()
	_siklus_kedip()


func _siklus_skill() -> void:
	while _skill_jalan:
		await get_tree().create_timer(randf_range(minf(jeda_skill_min, jeda_skill_maks), maxf(jeda_skill_min, jeda_skill_maks))).timeout
		if not _skill_jalan:
			return
		if _fase != LAWAN or _stun:
			continue
		if randf() < peluang_cekik:
			await _skill_cekik()
		elif _kembaran.size() < maks_kembaran_hidup:
			await _skill_panggil()


func _skill_panggil() -> void:
	_putar(animasi_panggil)
	_bunyi(sfx_panggil, vol_panggil)
	await get_tree().create_timer(waktu_panggil).timeout
	if not _skill_jalan or _fase != LAWAN:
		return
	for i in jumlah_kembaran:
		if _kembaran.size() < maks_kembaran_hidup:
			_munculkan_kembaran()
	_putar(animasi_diam)


func _munculkan_kembaran() -> void:
	var k := _model.duplicate() as Node3D
	add_child(k)
	var pos := _model.global_position
	if not _titik_kembaran.is_empty():
		pos = _titik_kembaran[randi() % _titik_kembaran.size()].global_position
	else:
		var sudut := randf() * TAU
		pos += Vector3(cos(sudut), 0.0, sin(sudut)) * radius_muncul
	k.global_position = pos
	k.visible = true
	_debu(pos + Vector3.UP * 0.8, 45, 1.0)
	_bunyi_3d(sfx_kembaran_muncul, k, vol_kembaran_muncul)
	var ap: AnimationPlayer = null
	var aps := k.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		ap = aps[0] as AnimationPlayer
	if kembaran_tampilan_beda:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = warna_kembaran
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for mi in k.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_overlay = mat
	var data := {"node": k, "ap": ap, "jalur": PackedVector3Array(), "idx": 0, "t_jalur": 0.0, "cd": 0.5, "t_langkah": 0.0}
	_kembaran.append(data)
	if ap != null and animasi_kembaran_jalan != "" and ap.has_animation(animasi_kembaran_jalan):
		ap.get_animation(animasi_kembaran_jalan).loop_mode = Animation.LOOP_LINEAR
		ap.play(animasi_kembaran_jalan)
	# muncul membesar dari kecil
	var skala_asal := k.scale
	k.scale = skala_asal * 0.05
	create_tween().tween_property(k, "scale", skala_asal, 0.25)


func _gerak_kembaran(delta: float) -> void:
	var rig := _ambil_rig()
	if rig.is_empty():
		return
	var body: CharacterBody3D = rig["body"]
	var p := body.global_position
	for d in _kembaran:
		var k: Node3D = d["node"]
		if not is_instance_valid(k):
			continue
		d["cd"] = maxf(float(d["cd"]) - delta, 0.0)
		d["t_jalur"] = float(d["t_jalur"]) - delta
		if float(d["t_jalur"]) <= 0.0:
			d["t_jalur"] = 0.4
			d["jalur"] = _hitung_jalur(k.global_position, p)
			d["idx"] = 0

		var pos := k.global_position
		var jalur: PackedVector3Array = d["jalur"]
		var idx: int = d["idx"]
		while idx < jalur.size() and Vector2(jalur[idx].x - pos.x, jalur[idx].z - pos.z).length() < 0.3:
			idx += 1
		d["idx"] = idx
		var tujuan := p
		var pakai := idx < jalur.size()
		if pakai:
			tujuan = jalur[idx]
		var dir := tujuan - pos
		if not pakai:
			dir.y = 0.0
		var langkah := dir.normalized() * minf(kecepatan_kembaran * delta, dir.length()) if dir.length() > 0.001 else Vector3.ZERO
		# jangan sampai menempel / masuk ke pemain
		var selisih := Vector3(p.x - pos.x, 0.0, p.z - pos.z)
		var jh := selisih.length()
		var henti := jarak_serang_kembaran * 0.85
		if jh <= henti:
			langkah = Vector3.ZERO
			if jh < henti * 0.7 and jh > 0.001:
				langkah = -selisih.normalized() * minf(kecepatan_kembaran * delta, henti - jh)
		else:
			var lh := Vector3(langkah.x, 0.0, langkah.z).length()
			var maks := jh - henti
			if lh > maks and lh > 0.0001:
				langkah *= maks / lh
		# antar kembaran saling menjauh
		for d2 in _kembaran:
			var k2: Node3D = d2["node"]
			if k2 == k or not is_instance_valid(k2):
				continue
			var sel2 := Vector3(pos.x - k2.global_position.x, 0.0, pos.z - k2.global_position.z)
			if sel2.length() < 0.8:
				var arah2 := sel2.normalized() if sel2.length() > 0.001 else Vector3.RIGHT
				langkah += arah2 * kecepatan_kembaran * 0.5 * delta
		if langkah.length() > 0.0001 and _terhalang(body, pos, langkah):
			langkah = Vector3.ZERO
		k.global_position = pos + langkah
		var h := p - k.global_position
		if Vector2(h.x, h.z).length() > 0.01:
			k.global_rotation.y = atan2(h.x, h.z) + deg_to_rad(putar_model_derajat)

		# langkah kaki
		if langkah.length() > 0.0001 and not sfx_langkah_kembaran.is_empty():
			d["t_langkah"] = float(d["t_langkah"]) - delta
			if float(d["t_langkah"]) <= 0.0:
				d["t_langkah"] = jeda_langkah
				_bunyi_3d(sfx_langkah_kembaran[randi() % sfx_langkah_kembaran.size()], k, vol_langkah_kembaran)

		# serangan
		var jarak := Vector2(p.x - k.global_position.x, p.z - k.global_position.z).length()
		if jarak <= jarak_serang_kembaran and absf(p.y - k.global_position.y) <= 2.0 and float(d["cd"]) <= 0.0:
			d["cd"] = jeda_serangan_kembaran
			_pemain_diserang(body)


func _pemain_diserang(body: CharacterBody3D) -> void:
	pemain_kena.emit(damage_kembaran)
	_beri_damage(body)
	_bunyi(sfx_kena_pemain, vol_kena_pemain)
	_kilat_warna(Color(0.7, 0.0, 0.0, 0.45), 0.5)


func _hitung_jalur(dari: Vector3, ke: Vector3) -> PackedVector3Array:
	var peta := get_world_3d().navigation_map
	if peta.is_valid():
		var j := NavigationServer3D.map_get_path(peta, dari, ke, true)
		if j.size() >= 2 and j[j.size() - 1].distance_to(ke) <= 3.0:
			return j
	return PackedVector3Array()


func _terhalang(body: CharacterBody3D, pos: Vector3, langkah: Vector3) -> bool:
	var naik := Vector3.UP * 1.3
	var arah := Vector3(langkah.x, 0.0, langkah.z)
	if arah.length() < 0.0001:
		return false
	var q := PhysicsRayQueryParameters3D.create(pos + naik, pos + naik + arah.normalized() * (arah.length() + 0.4))
	q.exclude = [body.get_rid()]
	q.collide_with_areas = false
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


# =====================================================
# KEJUT CAHAYA (senter HP)
# =====================================================

func _senter_berubah(menyala: bool) -> void:
	if _fase != LAWAN:
		return
	if (menyala and kejut_saat_menyala) or (not menyala and kejut_saat_mati):
		_kejut()


func _kejut() -> void:
	if _waktu_kejut > 0.0:
		_bunyi(sfx_cooldown, vol_cooldown)
		_bar_cooldown_goyang()
		return
	_waktu_kejut = cooldown_kejut
	_bar_cooldown_isi()
	_bunyi(sfx_kejut, vol_kejut)
	if kilat_layar:
		_kilat_warna(Color(1, 1, 1, 0.35), 0.18)
	var rig := _ambil_rig()
	if rig.is_empty():
		return

	# Kembaran yang kena cahaya mati
	for d in _kembaran.duplicate():
		var k: Node3D = d["node"]
		if is_instance_valid(k) and _kena_cahaya(rig, k.global_position + Vector3.UP * 1.0):
			_matikan_kembaran(d)

	# Boss kena cahaya
	if _model.visible and (_kena_cahaya(rig, _titik_wajah()) or _kena_cahaya(rig, _model.global_position + Vector3.UP * 1.0)):
		_boss_kena()


func _kena_cahaya(rig: Dictionary, titik: Vector3) -> bool:
	var cam: Camera3D = rig["cam"]
	var ke: Vector3 = titik - cam.global_position
	var jarak := ke.length()
	if jarak > jarak_cahaya:
		return false
	if jarak < 1.2:
		return true   # sangat dekat (menempel): selalu kena
	var maju := -cam.global_transform.basis.z
	if rad_to_deg(maju.angle_to(ke.normalized())) > sudut_cahaya:
		return false
	if cek_halangan:
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, titik)
		q.exclude = [(rig["body"] as CollisionObject3D).get_rid()]
		q.collide_with_areas = false
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			return false
	return true


func _matikan_kembaran(d: Dictionary) -> void:
	_kembaran.erase(d)
	var k: Node3D = d["node"]
	_bunyi_3d(sfx_kembaran_mati, k, vol_kembaran_mati)
	_debu(k.global_position + Vector3.UP * 0.9, 70, 1.3)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(k, "scale", k.scale * Vector3(0.6, 0.02, 0.6), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(k.queue_free)


func _boss_kena() -> void:
	if _nyawa <= 0:
		return
	_nyawa = maxi(_nyawa - (maxi(damage_kejut_saat_stun, 1) if _stun else 1), 0)
	_bunyi(sfx_kena_boss, vol_kena_boss)
	nyawa_berubah.emit(_nyawa, nyawa_boss)
	_perbarui_hud()
	_kedip_boss()
	if animasi_kena != "" and not _stun:
		_putar(animasi_kena)
		if _ap != null and mulai_animasi_kena > 0.0 and _ap.has_animation(animasi_kena):
			_ap.seek(mulai_animasi_kena, true)
		get_tree().create_timer(maxf(lama_animasi_kena, 0.05)).timeout.connect(func():
			if _fase == LAWAN and _nyawa > 0 and not _stun:
				_putar(animasi_diam))
	if _nyawa <= 0:
		_boss_kalah()


func _kedip_boss() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 0.2, 0.2, 0.5)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var daftar := _model.find_children("*", "MeshInstance3D", true, false)
	for mi in daftar:
		(mi as MeshInstance3D).material_overlay = mat
	await get_tree().create_timer(0.15).timeout
	for mi in daftar:
		if is_instance_valid(mi):
			(mi as MeshInstance3D).material_overlay = null


# =====================================================
# BOSS KALAH
# =====================================================

func _boss_kalah() -> void:
	if _fase == BERES:
		return
	_fase = BERES
	_skill_jalan = false
	boss_kalah.emit()
	_bunyi(sfx_boss_kalah, vol_boss_kalah)
	_suasana_selesai()
	_hentikan_musik()
	var hp := PhoneUI.instance
	if hp != null and hp.flashlight_changed.is_connected(_senter_berubah):
		hp.flashlight_changed.disconnect(_senter_berubah)
	for d in _kembaran.duplicate():
		if is_instance_valid(d["node"]):
			_matikan_kembaran(d)
	_putar(animasi_mati)
	await get_tree().create_timer(lama_animasi_mati).timeout
	_debu(_model.global_position + Vector3.UP * 1.0, 90, 1.6)
	_model.visible = false
	if _lapisan_hud != null:
		_lapisan_hud.queue_free()
		_lapisan_hud = null

	await _urutan_barang()

	if hp != null:
		if tugas_boss.strip_edges() != "":
			hp.complete_task(tugas_boss)
		if tugas_setelah.strip_edges() != "":
			hp.add_task(tugas_setelah)
	for g in gerbang:
		if g != null and g.has_method("buka_kunci"):
			g.buka_kunci()
	if not dialog_akhir.is_empty():
		_kunci(true)
		await _mainkan_dialog(dialog_akhir)
		_kunci(false)
	selesai.emit()
	print("EventBossLantai1: boss kalah, event selesai.")


# =====================================================
# HEALTH BAR & EFEK LAYAR
# =====================================================

func _buat_hud() -> void:
	_lapisan_hud = CanvasLayer.new()
	_lapisan_hud.layer = 91
	add_child(_lapisan_hud)
	var kolom := VBoxContainer.new()
	kolom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	kolom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	kolom.offset_top = 40
	kolom.custom_minimum_size = Vector2(620, 0)
	kolom.add_theme_constant_override("separation", 6)
	_lapisan_hud.add_child(kolom)
	var nama := Label.new()
	nama.text = nama_boss
	nama.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nama.add_theme_font_size_override("font_size", 26)
	nama.add_theme_color_override("font_color", Color(0.95, 0.85, 0.8))
	nama.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	nama.add_theme_constant_override("outline_size", 8)
	kolom.add_child(nama)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(620, 22)
	_bar.max_value = maxi(nyawa_boss, 1)
	_bar.value = _nyawa
	_bar.show_percentage = false
	var latar := StyleBoxFlat.new()
	latar.bg_color = Color(0.05, 0.03, 0.03, 0.85)
	latar.set_corner_radius_all(4)
	latar.set_border_width_all(2)
	latar.border_color = Color(0.4, 0.1, 0.1)
	var isi := StyleBoxFlat.new()
	isi.bg_color = Color(0.75, 0.08, 0.08)
	isi.set_corner_radius_all(3)
	_bar.add_theme_stylebox_override("background", latar)
	_bar.add_theme_stylebox_override("fill", isi)
	kolom.add_child(_bar)

	# bar cooldown senter, tengah bawah layar
	if tampilkan_bar_cooldown:
		var wadah := VBoxContainer.new()
		wadah.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		wadah.grow_horizontal = Control.GROW_DIRECTION_BOTH
		wadah.grow_vertical = Control.GROW_DIRECTION_BEGIN
		wadah.offset_bottom = -50
		wadah.custom_minimum_size = Vector2(260, 0)
		wadah.add_theme_constant_override("separation", 4)
		_lapisan_hud.add_child(wadah)
		_label_cd = Label.new()
		_label_cd.text = "SENTER SIAP"
		_label_cd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label_cd.add_theme_font_size_override("font_size", 18)
		_label_cd.add_theme_color_override("font_color", Color(1, 0.95, 0.7))
		_label_cd.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		_label_cd.add_theme_constant_override("outline_size", 6)
		wadah.add_child(_label_cd)
		_bar_cd = ProgressBar.new()
		_bar_cd.custom_minimum_size = Vector2(260, 12)
		_bar_cd.max_value = 1.0
		_bar_cd.value = 1.0
		_bar_cd.show_percentage = false
		var latar_cd := StyleBoxFlat.new()
		latar_cd.bg_color = Color(0.05, 0.05, 0.05, 0.8)
		latar_cd.set_border_width_all(1)
		latar_cd.border_color = Color(0.5, 0.45, 0.2)
		var isi_cd := StyleBoxFlat.new()
		isi_cd.bg_color = Color(1.0, 0.9, 0.45)
		_bar_cd.add_theme_stylebox_override("background", latar_cd)
		_bar_cd.add_theme_stylebox_override("fill", isi_cd)
		wadah.add_child(_bar_cd)
		_wadah_cd = wadah


func _perbarui_hud() -> void:
	if _bar == null:
		return
	create_tween().tween_property(_bar, "value", float(_nyawa), 0.25)


func _kilat_warna(warna: Color, lama: float) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 96
	var kotak := ColorRect.new()
	kotak.color = warna
	kotak.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	kotak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(kotak)
	add_child(layer)
	var tw := create_tween()
	tw.tween_property(kotak, "color:a", 0.0, lama)
	tw.tween_callback(layer.queue_free)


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


func _putar(nama: String) -> void:
	if nama == "" or _ap == null:
		return
	if not _ap.has_animation(nama):
		push_warning("EventBossLantai1: animasi '%s' tidak ada. Yang tersedia: %s" % [nama, _ap.get_animation_list()])
		return
	if nama == animasi_diam:
		_ap.get_animation(nama).loop_mode = Animation.LOOP_LINEAR
	_ap.play(nama)


func _hadap(titik: Vector3) -> void:
	var d := titik - _model.global_position
	if Vector2(d.x, d.z).length() < 0.01:
		return
	_model.global_rotation.y = atan2(d.x, d.z) + deg_to_rad(putar_model_derajat)


func _hadap_pelan(dt: float) -> void:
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
	if _fokus_barang and _barang != null and is_instance_valid(_barang):
		return _barang.global_position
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


func _beri_damage(body: Node, jumlah: float = -1.0) -> void:
	if jumlah < 0.0:
		jumlah = damage_kembaran
	for nama in ["terima_damage", "take_damage", "kena_damage", "damage_pemain"]:
		if body.has_method(nama):
			body.call(nama, jumlah)
			return
	print("EventBossLantai1: pemain kena %.1f damage. (Belum ada health: nanti buat fungsi terima_damage(jumlah) di script pemain.)" % jumlah)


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


func _bunyi_3d(s: AudioStream, di: Node3D, vol: float = 0.0) -> void:
	if s == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = volume_db + vol
	p.unit_size = 15.0
	if AudioServer.get_bus_index("SFX") != -1:
		p.bus = "SFX"
	get_tree().root.add_child(p)
	p.global_position = di.global_position
	p.finished.connect(p.queue_free)
	p.play()


# =====================================================
# SKILL CEKIK + TAP TAP + STUN
# =====================================================

func _skill_cekik() -> void:
	var rig := _ambil_rig()
	if rig.is_empty():
		return
	var body: CharacterBody3D = rig["body"]
	# peringatan: boss menjerit
	_putar(animasi_panggil)
	_bunyi(sfx_peringatan_cekik, vol_peringatan_cekik)
	_kilat_warna(Color(0.5, 0.0, 0.0, 0.25), peringatan_cekik)
	await get_tree().create_timer(peringatan_cekik).timeout
	if not _skill_jalan or _fase != LAWAN:
		return

	_fase = CEKIK
	_kunci(true)
	# boss menerjang ke depan pemain
	var arah := body.global_position - _model.global_position
	arah.y = 0.0
	var tujuan := body.global_position
	if arah.length() > 0.01:
		tujuan = body.global_position - arah.normalized() * jarak_berhenti_cekik
	tujuan.y = _model.global_position.y
	_putar(animasi_cekik)
	_ikuti = true
	set_process(true)
	var tw := create_tween()
	tw.tween_property(_model, "global_position", tujuan, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	_hadap(body.global_position)
	_bunyi(sfx_cekik, vol_cekik)
	_kilat_warna(Color(0.6, 0.0, 0.0, 0.5), 0.5)

	_efek_cekik(true)
	var lepas := await _mini_tap()
	_efek_cekik(false)
	_ikuti = false
	set_process(false)
	if _fase != CEKIK:
		return
	_fase = LAWAN
	_kunci(false)
	if lepas:
		await _stun_boss()
	else:
		pemain_kena.emit(damage_cekik)
		_beri_damage(body, damage_cekik)
		_bunyi(sfx_kena_pemain, vol_kena_pemain)
		_kilat_warna(Color(0.7, 0.0, 0.0, 0.6), 0.7)
		_putar(animasi_diam)
		await _mundur_boss()


func _mini_tap() -> bool:
	_tap_progres = 0.0
	_tap_aktif = true
	var layer := CanvasLayer.new()
	layer.layer = 95
	add_child(layer)
	var kolom := VBoxContainer.new()
	kolom.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	kolom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	kolom.grow_vertical = Control.GROW_DIRECTION_BOTH
	kolom.custom_minimum_size = Vector2(420, 0)
	kolom.add_theme_constant_override("separation", 10)
	layer.add_child(kolom)
	var judul := Label.new()
	judul.text = "LEPASKAN DIRIMU!  TAP TAP TAP!"
	judul.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	judul.add_theme_font_size_override("font_size", 32)
	judul.add_theme_color_override("font_color", Color(1, 0.85, 0.8))
	judul.add_theme_color_override("font_outline_color", Color(0.3, 0, 0))
	judul.add_theme_constant_override("outline_size", 10)
	kolom.add_child(judul)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(420, 26)
	bar.max_value = maxi(tap_dibutuhkan, 1)
	bar.show_percentage = false
	var latar := StyleBoxFlat.new()
	latar.bg_color = Color(0.05, 0.02, 0.02, 0.85)
	latar.set_border_width_all(2)
	latar.border_color = Color(0.5, 0.1, 0.1)
	var isi := StyleBoxFlat.new()
	isi.bg_color = Color(0.9, 0.85, 0.7)
	bar.add_theme_stylebox_override("background", latar)
	bar.add_theme_stylebox_override("fill", isi)
	kolom.add_child(bar)

	var sisa := waktu_cekik
	var t := 0.0
	while sisa > 0.0 and _tap_progres < float(tap_dibutuhkan) and _fase == CEKIK:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		sisa -= dt
		t += dt
		_tap_progres = maxf(_tap_progres - peluruh_tap * dt, 0.0)
		bar.value = _tap_progres
		judul.position.x = sin(t * 60.0) * 3.0
	_tap_aktif = false
	var ok := _tap_progres >= float(tap_dibutuhkan)
	layer.queue_free()
	return ok


func _input(e: InputEvent) -> void:
	if not _tap_aktif:
		return
	if (e is InputEventMouseButton and e.pressed) \
			or (e is InputEventKey and e.pressed and not e.echo) \
			or (e is InputEventScreenTouch and e.pressed):
		_tap_progres += 1.0
		get_viewport().set_input_as_handled()


func _stun_boss() -> void:
	_stun = true
	_bunyi(sfx_lepas, vol_lepas)
	_kilat_warna(Color(1, 1, 1, 0.3), 0.3)
	_putar(animasi_stun)
	await get_tree().create_timer(lama_stun).timeout
	_stun = false
	if _fase != LAWAN:
		return
	_putar(animasi_diam)
	await _mundur_boss()


func _mundur_boss() -> void:
	if not kembali_ke_titik or _titik_muncul == null or _fase != LAWAN:
		return
	var tw := create_tween()
	tw.tween_property(_model, "global_position", _titik_muncul.global_position, 0.7).set_trans(Tween.TRANS_SINE)
	await tw.finished


# =====================================================
# SUASANA: MUSIK, CAHAYA, KABUT, VIGNETTE, DEBU
# =====================================================

func _mulai_musik() -> void:
	if musik_boss == null:
		return
	if "loop" in musik_boss:
		musik_boss.loop = true
	_musik = AudioStreamPlayer.new()
	_musik.stream = musik_boss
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


func _suasana_mulai() -> void:
	if vignette_merah:
		_buat_vignette()
	if not suasana_gelap:
		return
	var we := get_tree().root.find_children("*", "WorldEnvironment", true, false)
	if not we.is_empty():
		_env = (we[0] as WorldEnvironment).environment
	if _env != null:
		_env_asli = {
			"amb": _env.ambient_light_energy,
			"bg": _env.background_energy_multiplier,
			"fog": _env.fog_enabled,
			"fog_warna": _env.fog_light_color,
			"fog_pekat": _env.fog_density,
		}
		_env.fog_enabled = true
		_env.fog_light_color = warna_kabut
		_env.fog_density = 0.0
		var tw := create_tween().set_parallel(true)
		tw.tween_property(_env, "ambient_light_energy", float(_env_asli["amb"]) * redup_ambient, 2.0)
		tw.tween_property(_env, "background_energy_multiplier", float(_env_asli["bg"]) * redup_ambient, 2.0)
		tw.tween_property(_env, "fog_density", kepadatan_kabut, 2.0)
	_lampu_asli.clear()
	for n in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		var l := n as DirectionalLight3D
		_lampu_asli.append([l, l.light_energy])
		create_tween().tween_property(l, "light_energy", l.light_energy * redup_lampu_arah, 2.0)


func _suasana_selesai() -> void:
	if _vignette != null and is_instance_valid(_vignette):
		var v := _vignette
		_vignette = null
		var tw := v.create_tween()
		tw.tween_property(v, "modulate:a", 0.0, 1.5)
		tw.tween_callback(v.get_parent().queue_free)
	if _env != null and not _env_asli.is_empty():
		var tw2 := create_tween().set_parallel(true)
		tw2.tween_property(_env, "ambient_light_energy", float(_env_asli["amb"]), 2.0)
		tw2.tween_property(_env, "background_energy_multiplier", float(_env_asli["bg"]), 2.0)
		tw2.tween_property(_env, "fog_density", float(_env_asli["fog_pekat"]), 2.0)
		var env := _env
		var asli := _env_asli.duplicate()
		tw2.chain().tween_callback(func():
			env.fog_enabled = asli["fog"]
			env.fog_light_color = asli["fog_warna"])
	for d in _lampu_asli:
		if is_instance_valid(d[0]):
			create_tween().tween_property(d[0], "light_energy", d[1], 2.0)


func _siklus_kedip() -> void:
	while _skill_jalan:
		await get_tree().create_timer(randf_range(minf(jeda_kedip_min, jeda_kedip_maks), maxf(jeda_kedip_min, jeda_kedip_maks))).timeout
		if not _skill_jalan:
			return
		if not (lampu_berkedip and suasana_gelap) or _env == null or _env_asli.is_empty():
			continue
		var amb_gelap := float(_env_asli["amb"]) * redup_ambient
		for kali in 2:
			_env.ambient_light_energy = 0.0
			for d in _lampu_asli:
				if is_instance_valid(d[0]):
					d[0].light_energy = 0.0
			await get_tree().create_timer(0.07).timeout
			if not _skill_jalan:
				return
			_env.ambient_light_energy = amb_gelap
			for d in _lampu_asli:
				if is_instance_valid(d[0]):
					d[0].light_energy = float(d[1]) * redup_lampu_arah
			await get_tree().create_timer(0.09).timeout
			if not _skill_jalan:
				return


func _buat_vignette() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 89
	add_child(layer)
	var kotak := ColorRect.new()
	kotak.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	kotak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float kekuatan = 0.55;
uniform vec4 warna : source_color = vec4(0.22, 0.0, 0.0, 1.0);
void fragment() {
	float d = distance(UV, vec2(0.5));
	float v = smoothstep(0.22, 0.85, d);
	COLOR = vec4(warna.rgb, v * kekuatan);
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	kotak.material = mat
	mat.set_shader_parameter("kekuatan", 0.5)
	layer.add_child(kotak)
	_vignette = kotak
	# denyut seperti detak jantung
	var tw := kotak.create_tween().set_loops()
	tw.tween_property(mat, "shader_parameter/kekuatan", 0.85, 0.18)
	tw.tween_property(mat, "shader_parameter/kekuatan", 0.5, 0.25)
	tw.tween_property(mat, "shader_parameter/kekuatan", 0.75, 0.15)
	tw.tween_property(mat, "shader_parameter/kekuatan", 0.45, 0.6)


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
# BARANG JATUH -> DIAMBIL SINTA -> CUTSCENE 2D
# =====================================================

func _urutan_barang() -> void:
	var ada_sesuatu := _barang != null or not adegan.is_empty()
	if not ada_sesuatu:
		return
	_kunci(true)
	var hp := PhoneUI.instance
	if _barang != null:
		var dasar := _model.global_position
		_barang.global_position = dasar + Vector3.UP * tinggi_jatuh
		_barang.visible = true
		_bunyi(sfx_jatuh, vol_jatuh)
		create_tween().tween_property(_barang, "global_position:y", dasar.y + 0.1, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		_fokus_barang = true
		_ikuti = true
		set_process(true)
		await get_tree().create_timer(maxf(lama_fokus_barang, 0.5)).timeout
		# Sinta mengambil barang
		_bunyi(sfx_ambil, vol_ambil)
		var cam := get_viewport().get_camera_3d()
		var tw := create_tween().set_parallel(true)
		if cam != null:
			tw.tween_property(_barang, "global_position", cam.global_position + Vector3.DOWN * 0.3, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(_barang, "scale", _barang.scale * 0.1, 0.4)
		await tw.finished
		_barang.visible = false
		_fokus_barang = false
		_ikuti = false
		set_process(false)
		if hp != null and nama_item.strip_edges() != "":
			hp.add_item(nama_item, deskripsi_item)
		if not dialog_ambil.is_empty():
			await _mainkan_dialog(dialog_ambil)
	if not adegan.is_empty():
		var c := CutsceneSisip.new()
		c.adegan = adegan
		get_tree().root.add_child(c)
		await c.selesai
	_kunci(false)


# =====================================================
# COOLDOWN SENTER (tampilan)
# =====================================================

func _bar_cooldown_isi() -> void:
	if _bar_cd == null or not is_instance_valid(_bar_cd):
		return
	if _tw_cd != null and _tw_cd.is_valid():
		_tw_cd.kill()
	_bar_cd.value = 0.0
	_label_cd.text = "SENTER MENGISI..."
	_label_cd.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	_tw_cd = create_tween()
	_tw_cd.tween_property(_bar_cd, "value", 1.0, maxf(cooldown_kejut, 0.01))
	_tw_cd.tween_callback(func():
		if is_instance_valid(_label_cd):
			_label_cd.text = "SENTER SIAP"
			_label_cd.add_theme_color_override("font_color", Color(1, 0.95, 0.7)))


func _bar_cooldown_goyang() -> void:
	if _wadah_cd == null or not is_instance_valid(_wadah_cd):
		return
	var asal := _wadah_cd.position.x
	var tw := create_tween()
	for i in 3:
		tw.tween_property(_wadah_cd, "position:x", asal + 6.0, 0.03)
		tw.tween_property(_wadah_cd, "position:x", asal - 6.0, 0.03)
	tw.tween_property(_wadah_cd, "position:x", asal, 0.03)
