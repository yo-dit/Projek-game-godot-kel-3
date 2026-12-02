class_name KunciPickup
extends Node3D

# Kunci yang bisa diambil pemain (tekan E), lalu masuk Inventori di HP.
#
# Susunan scene:
#   KunciLantai1        (Node3D + script ini)
#   ├── model kunci     (MeshInstance3D / file .glb)
#   └── StaticBody3D
#       └── CollisionShape3D    (supaya raycast tekan E mengenainya)

# Harus SAMA PERSIS dengan "Id Kunci" di gerbang yang cocok.
@export var nama_kunci := "Kunci Gerbang Lantai 1"
@export var deskripsi := "Kunci untuk gerbang tangga lantai 1."
@export var pesan := ""          # kosong = otomatis "Mengambil: <nama kunci>"
@export var sfx_ambil: AudioStream
# Tugas yang ditandai selesai saat kunci diambil (opsional).
@export var selesai_tugas := ""

var _diambil := false


func interact() -> void:
	if _diambil:
		return
	var hp := PhoneUI.instance
	if hp == null:
		push_error("KunciPickup: PhoneUI belum ada. Pastikan PhoneUI sudah dipasang di player.")
		return
	_diambil = true

	hp.add_item(nama_kunci, deskripsi)
	if selesai_tugas != "":
		hp.complete_task(selesai_tugas)

	var teks := pesan
	if teks == "":
		teks = "Mengambil: " + nama_kunci
	if hp.has_method("show_toast"):
		hp.show_toast(teks)

	_bunyi_ambil()
	queue_free()


# Suara dibuat di luar objek ini supaya tidak terputus saat kunci dibuang.
func _bunyi_ambil() -> void:
	if sfx_ambil == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = sfx_ambil
	if AudioServer.get_bus_index("SFX") != -1:
		p.bus = "SFX"
	get_tree().root.add_child(p)
	p.global_position = global_position
	p.finished.connect(p.queue_free)
	p.play()
