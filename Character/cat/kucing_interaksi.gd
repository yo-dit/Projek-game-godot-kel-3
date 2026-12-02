class_name KucingInteraksi
extends Node3D

# Kucing yang bisa di-interact (tekan E, sama seperti pintu).
#   Klik 1, 2, 3 : bunyi + kucing melompat kecil ke atas
#   Klik 4       : memutar animasi kucing + bunyi
#
# Pasang script ini di node ROOT kucing (node "cat" di scene, yang punya child
# model .glb dan AnimationPlayer). Kalau kucing belum punya collider, script
# membuatnya otomatis (supaya raycast pemain bisa mengenainya).

signal diklik(nomor: int)
signal animasi_mulai
signal animasi_selesai

@export_group("Klik 1-3 (bunyi + lompat kecil)")
# Suara tiap klik. Elemen 1 = klik pertama, elemen 2 = klik kedua, elemen 3 = klik ketiga.
# Kalau cuma diisi satu, suara itu dipakai untuk ketiga klik.
@export var sfx_klik: Array[AudioStream] = []
# Teks yang tampil di bawah layar tiap klik (subtitle). Isi sendiri sesukamu:
# Elemen 1 = klik pertama, elemen 2 = klik kedua, elemen 3 = klik ketiga.
# Format bebas: "Meong..." atau dengan nama pembicara "Sinta: Lucu banget kucingnya."
# Elemen kosong = klik itu tanpa teks.
@export var teks_klik: Array[String] = []
# Nama yang tampil kecil di atas teks kalau teksnya tidak memakai format "Nama: teks". Kosong = tanpa nama.
@export var nama_pembicara := ""
# Tinggi lompatan kecil (meter) dan lamanya (detik). 0 = tanpa lompat.
@export_range(0.0, 1.0) var tinggi_lompat := 0.12
@export_range(0.05, 1.0) var durasi_lompat := 0.25

@export_group("Klik 4 (animasi + bunyi)")
# Nama animasi di AnimationPlayer kucing. Kosong / tidak ketemu = animasi pertama yang ada.
@export var nama_animasi := "Take 001"
@export var sfx_animasi: AudioStream
# Teks yang tampil saat animasi diputar (opsional). Boleh pakai format "Nama: teks".
@export var teks_animasi := ""
# Jumlah klik sampai animasi diputar.
@export_range(1, 10) var klik_untuk_animasi := 4
# true = setelah animasi selesai, kucing kembali ke posisi awal dan hitungan klik mulai
# dari 1 lagi, jadi bisa dimainkan berulang. false = setelah animasi kucing tidak bereaksi lagi.
@export var ulang_siklus := true

@export_group("Suara & collider")
@export var bus_suara := "SFX"
@export_range(1.0, 40.0) var jarak_suara := 10.0
# Buat collider kotak otomatis kalau kucing belum punya.
@export var buat_collider_otomatis := true

var _jumlah_klik := 0
var _sibuk := false
var _selesai := false
var _y_awal := 0.0
var _tween: Tween
var _anim: AnimationPlayer
var _audio: AudioStreamPlayer3D


func _ready() -> void:
	_y_awal = position.y
	# Cari AnimationPlayer di dalam kucing (nama apa pun)
	var pemain_anim := find_children("*", "AnimationPlayer", true, false)
	if not pemain_anim.is_empty():
		_anim = pemain_anim[0] as AnimationPlayer
	_audio = AudioStreamPlayer3D.new()
	_audio.unit_size = jarak_suara
	if AudioServer.get_bus_index(bus_suara) != -1:
		_audio.bus = bus_suara
	add_child(_audio)
	if buat_collider_otomatis:
		_siapkan_collider()


# Dipanggil pemain lewat raycast (tekan E)
func interact() -> void:
	if _sibuk or _selesai:
		return
	_jumlah_klik += 1
	diklik.emit(_jumlah_klik)

	if _jumlah_klik >= klik_untuk_animasi:
		_tampil_teks(teks_animasi)
		_putar_animasi()
	else:
		_bunyi_klik(_jumlah_klik)
		_tampil_teks(teks_klik[_jumlah_klik - 1] if _jumlah_klik <= teks_klik.size() else "")
		_lompat()


# Subtitle di bawah layar. Format "Nama: teks" atau teks biasa.
func _tampil_teks(isi: String) -> void:
	var teks := isi.strip_edges()
	if teks == "":
		return
	var siapa := nama_pembicara
	var i := teks.find(": ")
	if i > 0 and i <= 20:
		siapa = teks.left(i)
		teks = teks.substr(i + 2)
	var hp := PhoneUI.instance
	if hp != null and hp.has_method("show_subtitle"):
		hp.show_subtitle(teks, siapa)
	else:
		print("%s: %s" % [siapa, teks])


func _bunyi_klik(nomor: int) -> void:
	if sfx_klik.is_empty():
		return
	var idx := mini(nomor - 1, sfx_klik.size() - 1)
	_putar_suara(sfx_klik[idx])


func _putar_suara(s: AudioStream) -> void:
	if s == null or _audio == null:
		return
	_audio.stream = s
	_audio.play()


# Naik sedikit lalu turun lagi, seperti kucing bergerak
func _lompat() -> void:
	if tinggi_lompat <= 0.0:
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	position.y = _y_awal
	_tween = create_tween()
	_tween.tween_property(self, "position:y", _y_awal + tinggi_lompat, durasi_lompat * 0.45) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "position:y", _y_awal, durasi_lompat * 0.55) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _putar_animasi() -> void:
	_sibuk = true
	_putar_suara(sfx_animasi)
	animasi_mulai.emit()

	var durasi := 0.0
	if _anim != null:
		var nama := _cari_nama_animasi()
		if nama != "":
			var a := _anim.get_animation(nama)
			durasi = a.length
			_anim.play(nama)
			_anim.seek(0.0, true)
		else:
			push_warning("KucingInteraksi: animasi '%s' tidak ditemukan. Yang ada: %s" % [nama_animasi, _anim.get_animation_list()])
	else:
		push_warning("KucingInteraksi: AnimationPlayer tidak ditemukan di dalam kucing.")

	# Pakai timer, bukan sinyal animation_finished, supaya tidak macet kalau game patah-patah
	await get_tree().create_timer(durasi + 0.05).timeout
	animasi_selesai.emit()
	_sibuk = false
	if ulang_siklus:
		# Kucing kembali ke pose awal (frame pertama animasi), hitungan klik mulai lagi
		if _anim != null:
			_anim.stop()
			_anim.seek(0.0, true)
		position.y = _y_awal
		_jumlah_klik = 0
	else:
		_selesai = true


func _cari_nama_animasi() -> String:
	if _anim.has_animation(nama_animasi):
		return nama_animasi
	for n in _anim.get_animation_list():
		if n != "RESET":
			return n
	return ""


# Collider kotak sebesar model kucing, supaya raycast pemain mengenainya
func _siapkan_collider() -> void:
	if find_children("*", "CollisionObject3D", true, false).size() > 0:
		return
	var kotak := AABB()
	var ada := false
	var ke_lokal := global_transform.affine_inverse()
	for n in find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var b := (ke_lokal * mi.global_transform) * mi.get_aabb()
		kotak = b if not ada else kotak.merge(b)
		ada = true
	if not ada:
		return
	var body := StaticBody3D.new()
	body.name = "KolisiKucing"
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = kotak.size
	cs.shape = shape
	cs.position = kotak.get_center()
	body.add_child(cs)
	add_child(body)
