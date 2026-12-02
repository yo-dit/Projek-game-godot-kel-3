class_name KertasNilai
extends Node3D
# Lembar kertas nilai yang bisa diambil (tombol E).
# Pasang di node ROOT kertas (Node3D). Collider dibuat otomatis dari ukuran model.
# Daftarkan kertas ini di EventMusuhKertas (kolom "Kertas") supaya dihitung di objective.

signal diambil

# Sebelum event dimulai kertas dinonaktifkan oleh EventMusuhKertas.
@export var aktif := true
@export var pesan_belum_aktif := ""
# Nama di Inventori HP. Kosong = tidak masuk Inventori. Pakai nama BERBEDA tiap kertas.
@export var nama_item := "Lembar Nilai"
@export var deskripsi_item := ""
# Dialog setelah mengambil ("Nama: teks"). Kosong = tanpa dialog.
@export var dialog: Array[String] = []
@export var dialog_klik := true
@export var sfx_ambil: AudioStream
@export var volume_db := 0.0
@export var buat_collider_otomatis := true

var _sudah := false


func _ready() -> void:
	if buat_collider_otomatis:
		_siapkan_collider()


func interact() -> void:
	if _sudah:
		return
	if not aktif:
		if pesan_belum_aktif != "" and PhoneUI.instance != null:
			PhoneUI.instance.show_toast(pesan_belum_aktif)
		return
	_sudah = true
	visible = false
	for c in find_children("*", "CollisionObject3D", true, false):
		c.process_mode = Node.PROCESS_MODE_DISABLED
	_bunyi()
	var hp := PhoneUI.instance
	if hp != null and nama_item.strip_edges() != "":
		hp.add_item(nama_item, deskripsi_item)
	diambil.emit()
	await _mainkan_dialog()
	queue_free()


func _mainkan_dialog() -> void:
	var hp := PhoneUI.instance
	for b in dialog:
		var teks := b.strip_edges()
		if teks == "" or teks.begins_with("TODO"):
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


func _bunyi() -> void:
	if sfx_ambil == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = sfx_ambil
	p.volume_db = volume_db
	get_tree().root.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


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
	body.name = "KolisiKertas"
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	# Kertas tipis: beri ketebalan minimal supaya mudah kena raycast
	shape.size = Vector3(maxf(kotak.size.x, 0.25), maxf(kotak.size.y, 0.12), maxf(kotak.size.z, 0.25))
	cs.shape = shape
	cs.position = kotak.get_center()
	body.add_child(cs)
	add_child(body)
