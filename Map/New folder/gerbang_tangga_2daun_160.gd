extends Node3D

# Pasang script ini di node ROOT scene gerbang (bukan langsung di file .glb).
# Susunan scene:
#   GerbangTangga   (Node3D + script ini)
#   └── gerbang_tangga_2daun_160   (drag file .glb ke sini)
#   (di dalamnya ada node bernama "gembok" untuk model gembok)
#
# Pemain memanggil interact() lewat raycast (tekan E), sama seperti pintu kelas.
#
# CARA PAKAI SISTEM KUNCI (per gerbang, isi di Inspector):
#   Id Kunci          : nama item kunci di Inventori, harus SAMA PERSIS dengan
#                       Nama Kunci di objek kunci (mis. "Kunci Gerbang Lantai 1").
#                       Kalau diisi, gerbang OTOMATIS mulai dalam keadaan terkunci
#                       dan gembok kelihatan.
#   Tugas Cari Kunci  : tugas yang muncul di HP saat pemain pertama kali
#                       mencoba membuka gerbang yang terkunci
#   Tugas Setelah Dibuka : (opsional) tugas baru setelah gerbang berhasil dibuka
#   Tugas Selesai Saat Dicoba : tugas lama (mis. "Pergi ke tangga.") yang dicoret
#                       saat pemain pertama kali mencoba gerbang terkunci

signal dibuka
signal ditutup
signal kunci_dibuka

# Nomor lantai gerbang ini (1, 2, 3, 4). Kalau diisi (> 0), otomatis:
#   Id Kunci         = "Kunci Gerbang Lantai N"   (kalau Id Kunci dikosongkan)
#   Tugas Cari Kunci = "Cari kunci gerbang tangga lantai N."
# Gerbang lantai 2 hanya terbuka oleh kunci bernama "Kunci Gerbang Lantai 2", dst.
# Nama Kunci di objek kunci (KunciPickup) harus SAMA PERSIS dengan Id Kunci ini.
@export var nomor_lantai := 0

# Centang kalau gerbang harus terkunci tanpa memakai kunci dari Inventori
# (dibuka lewat script lain dengan buka_kunci()). Kalau Id Kunci sudah diisi,
# centang ini tidak perlu.
@export var terkunci := false
# Keadaan awal gerbang.
@export var terbuka := false

@export_group("Kunci")
# Nama item kunci di Inventori. Diisi = gerbang otomatis terkunci di awal.
@export var id_kunci := ""
@export var kunci_hilang_setelah_dipakai := true
@export var pesan_terkunci := "Gerbangnya dikunci."
@export var pesan_kunci_cocok := "Kuncinya pas."
# Muncul kalau pemain membawa kunci gerbang lain (lantai berbeda).
@export var pesan_kunci_salah := "Kunci ini bukan untuk gerbang ini."
# Awalan nama kunci gerbang di Inventori (untuk mendeteksi kunci yang salah).
@export var awalan_nama_kunci := "Kunci Gerbang"
# Jeda antara bunyi gembok dibuka dan gerbang mulai terbuka (detik).
@export var jeda_buka_kunci := 0.8

@export_group("Tugas di HP")
@export var tugas_cari_kunci := "Cari kunci gerbang tangga lantai 1."
# Tugas yang dicoret otomatis saat pemain pertama kali mencoba gerbang ini
# (pemain sudah sampai di tangga). Kosongkan kalau tidak perlu.
@export var tugas_selesai_saat_dicoba := "Pergi ke tangga."
@export var tugas_setelah_dibuka := ""

@export_group("Suara")
# Default sudah diisi, tapi tetap bisa diganti per gerbang di Inspector.
# Kalau error path tidak ditemukan, hapus isi preload(...) lalu drag file
# audionya dari FileSystem ke sini supaya path-nya terisi otomatis.
@export var sfx_buka: AudioStream = preload("res://Map/New folder/open.MP3")
@export var sfx_tutup: AudioStream = preload("res://Map/New folder/close.MP3")
@export var sfx_buka_kunci: AudioStream = preload("res://Map/New folder/gembok kebuka.MP3")
# Suara gerbang dikunci digoyang. Kosong = tanpa suara.
@export var sfx_goyang: AudioStream

var _anim: AnimationPlayer
var _audio: AudioStreamPlayer3D
var _audio_kunci: AudioStreamPlayer3D
var _sibuk := false
var _tugas_cari_ditambah := false


const TUGAS_CARI_BAWAAN := "Cari kunci gerbang tangga lantai 1."


func _ready() -> void:
	# Pasangan kunci & tugas otomatis dari nomor lantai
	if nomor_lantai > 0:
		if id_kunci == "":
			id_kunci = "%s Lantai %d" % [awalan_nama_kunci, nomor_lantai]
		if tugas_cari_kunci == TUGAS_CARI_BAWAAN:
			tugas_cari_kunci = "Cari kunci gerbang tangga lantai %d." % nomor_lantai
		if nomor_lantai > 1 and tugas_selesai_saat_dicoba == "Pergi ke tangga.":
			tugas_selesai_saat_dicoba = ""

	# Id Kunci diisi = gerbang otomatis terkunci (kecuali sengaja dimulai terbuka)
	if id_kunci != "" and not terbuka:
		terkunci = true

	# Baris cek: hapus kalau sudah tidak perlu
	print("Gerbang '%s': terkunci=%s, id_kunci='%s'" % [name, terkunci, id_kunci])

	# Gembok kelihatan selama gerbang masih terkunci
	_atur_gembok()

	_anim = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim == null:
		push_error("Gerbang: AnimationPlayer tidak ditemukan. Pastikan file .glb jadi child node ini.")
		return

	_audio = _buat_audio()
	_audio_kunci = _buat_audio()

	# Mulai dalam keadaan terbuka: lompat langsung ke akhir animasi "buka"
	if terbuka and not terkunci and _anim.has_animation("buka"):
		_anim.play("buka")
		_anim.seek(_anim.current_animation_length, true)
		_anim.pause()


func _buat_audio() -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	# Ikut slider SFX di menu Options
	if AudioServer.get_bus_index("SFX") != -1:
		p.bus = "SFX"
	add_child(p)
	# Makin besar = suara terdengar dari jarak lebih jauh
	p.unit_size = 15.0
	return p


func interact() -> void:
	if _anim == null or _sibuk:
		return

	if terkunci:
		if _punya_kunci():
			_buka_dengan_kunci()
		else:
			_coba_buka_terkunci()
		return

	terbuka = not terbuka
	if terbuka:
		_putar("buka", sfx_buka)
		dibuka.emit()
	else:
		_putar("tutup", sfx_tutup)
		ditutup.emit()


# Pemain mencoba membuka gerbang terkunci tanpa kunci.
func _coba_buka_terkunci() -> void:
	if _punya_kunci_lain():
		_pesan(pesan_kunci_salah)
		_putar("goyang", sfx_goyang)
		return
	_pesan(pesan_terkunci)
	# Tugas "cari kunci" baru muncul di HP saat pemain menyadari gerbangnya terkunci
	if tugas_cari_kunci != "" and not _tugas_cari_ditambah:
		_tugas_cari_ditambah = true
		if PhoneUI.instance != null:
			if tugas_selesai_saat_dicoba != "":
				PhoneUI.instance.complete_task(tugas_selesai_saat_dicoba)
			PhoneUI.instance.add_task(tugas_cari_kunci)
	_putar("goyang", sfx_goyang)


# Pemain punya kunci yang cocok: gembok langsung hilang (tanpa animasi) sambil
# memutar suara gembok dibuka, kunci hilang dari Inventori, lalu gerbang terbuka.
func _buka_dengan_kunci() -> void:
	_sibuk = true
	_pesan(pesan_kunci_cocok)

	# Gembok hilang begitu saja + bunyi
	terkunci = false
	_atur_gembok()
	if sfx_buka_kunci != null:
		_audio_kunci.stream = sfx_buka_kunci
		_audio_kunci.play()

	# Kunci terpakai
	var hp := PhoneUI.instance
	if hp != null:
		if kunci_hilang_setelah_dipakai:
			hp.remove_item(id_kunci)
		if tugas_cari_kunci != "":
			hp.complete_task(tugas_cari_kunci)
		if tugas_setelah_dibuka != "":
			hp.add_task(tugas_setelah_dibuka)
	kunci_dibuka.emit()

	await get_tree().create_timer(jeda_buka_kunci).timeout
	_sibuk = false

	# Lanjut membuka gerbang
	terbuka = true
	_putar("buka", sfx_buka)
	dibuka.emit()


func _punya_kunci() -> bool:
	if id_kunci == "":
		return false
	return PhoneUI.instance != null and PhoneUI.instance.has_item(id_kunci)


# Pemain membawa kunci gerbang, tapi bukan yang cocok dengan gerbang ini.
func _punya_kunci_lain() -> bool:
	var hp := PhoneUI.instance
	if hp == null or awalan_nama_kunci == "":
		return false
	for it in hp.items:
		var nama := str(it.get("name", ""))
		if nama.begins_with(awalan_nama_kunci) and nama != id_kunci:
			return true
	return false


# Tampilkan pesan singkat di layar (butuh show_toast di phone_ui.gd).
func _pesan(teks: String) -> void:
	if teks == "":
		return
	var hp := PhoneUI.instance
	if hp != null and hp.has_method("show_toast"):
		hp.show_toast(teks)
	else:
		print(teks)


# Dipanggil dari script lain untuk membuka gembok tanpa kunci.
func buka_kunci() -> void:
	terkunci = false
	_atur_gembok()


# Dipakai event: kalau gerbang sedang terbuka ia ditutup dulu (dengan animasi & suara),
# lalu dikunci. Tidak menambah tugas "cari kunci" baru di HP.
func tutup_dan_kunci() -> void:
	_tugas_cari_ditambah = true
	if _anim == null:
		terkunci = true
		_atur_gembok()
		return
	while _sibuk:
		await get_tree().process_frame
	if terbuka:
		terbuka = false
		_putar("tutup", sfx_tutup)
		ditutup.emit()
		while _sibuk:
			await get_tree().process_frame
	terkunci = true
	_atur_gembok()


# Hanya bisa mengunci saat gerbang tertutup.
func kunci() -> void:
	if terbuka:
		return
	terkunci = true
	_atur_gembok()


# Gembok kelihatan hanya selama gerbang terkunci.
func _atur_gembok() -> void:
	var gembok := find_child("gembok", true, false) as Node3D
	if gembok != null:
		gembok.visible = terkunci


func _putar(nama: String, sfx: AudioStream) -> void:
	if not _anim.has_animation(nama):
		push_error("Gerbang: animasi '%s' tidak ada. Yang tersedia: %s" % [nama, _anim.get_animation_list()])
		return
	_sibuk = true
	if sfx != null:
		_audio.stream = sfx
		_audio.play()
	var durasi := _anim.get_animation(nama).length
	_anim.play(nama)
	# Pakai timer, bukan sinyal animation_finished, supaya gerbang tidak macet
	# kalau game sempat patah-patah (hitch) tepat saat animasi selesai.
	await get_tree().create_timer(durasi + 0.05).timeout
	_sibuk = false
