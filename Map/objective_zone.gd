class_name ObjectiveZone
extends Area3D

# Zona pemicu tugas. Saat pemain masuk, tugas di HP diperbarui.
#
# Pasang: buat node Area3D + CollisionShape3D (BoxShape3D) di dekat tangga,
# lalu pasang script ini di node Area3D-nya.

# Tugas yang ditandai selesai (harus sama persis dengan teks di daftar tugas).
@export var selesai_tugas := "Pergi ke tangga."
# Tugas baru yang muncul (opsional).
@export var tugas_baru := ""
# Pesan singkat di layar (opsional).
@export var pesan := ""
# Kosong = CharacterBody3D apa pun memicu. Isi "player" kalau player
# sudah dimasukkan ke group "player" (supaya NPC tidak ikut memicu).
@export var grup_pemain := ""
@export var sekali := true

var _terpakai := false


func _ready() -> void:
	monitoring = true
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if _terpakai and sekali:
		return
	if grup_pemain != "":
		if not body.is_in_group(grup_pemain):
			return
	elif not (body is CharacterBody3D):
		return

	var hp := PhoneUI.instance
	if hp == null:
		return

	_terpakai = true
	if selesai_tugas != "":
		hp.complete_task(selesai_tugas)
	if tugas_baru != "":
		hp.add_task(tugas_baru)
	if pesan != "" and hp.has_method("show_toast"):
		hp.show_toast(pesan)
