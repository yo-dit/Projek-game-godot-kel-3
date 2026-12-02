class_name AmbilBuku
extends Node3D
# Benda yang bisa diambil (tombol E): buku Sinta.
# Setelah diambil: bunyi -> dialog (isi sendiri) -> benda hilang -> objective HP berganti.
#
# PASANG: pasang script ini di node ROOT bukunya (mis. "BukuSinta", Node3D).
# Collider dibuat otomatis dari ukuran model kalau belum ada.

signal diambil
signal selesai

@export_group("Syarat")
# Kalau diisi, buku hanya bisa diambil saat tugas ini aktif di HP. Kosong = kapan saja.
@export var tugas_syarat := ""
@export var pesan_belum_waktunya := ""      # muncul kalau syarat belum terpenuhi (kosong = tanpa pesan)

@export_group("Cutscene 2D")
# Cutscene gambar + subtitle saat buku diambil (gaya sama dengan cutscene awal).
# Tiap elemen = satu klik. Klik "Elemen" > New CutsceneAdegan, lalu isi Gambar, Siapa, Teks.
# Kosong = tanpa cutscene.
@export var adegan: Array[CutsceneAdegan] = []

@export_group("Dialog")
# Satu baris satu ucapan. Format "Nama: teks". Jumlah bebas.
@export var dialog: Array[String] = [
	"Sinta: TODO isi dialog setelah mengambil buku.",
]
@export var dialog_klik := true
@export var lama_per_baris := 0.0
@export var kunci_pemain := true
@export var jeda_sebelum_dialog := 0.3

@export_group("Objective")
@export var tugas_selesai := "Menuju kelas XII PPLG untuk mengambil buku."
@export var tugas_baru := ""                # TODO: isi objective berikutnya

@export_group("Inventori & Suara")
# Kalau diisi, buku masuk ke Inventori HP. Kosong = tidak masuk Inventori.
@export var nama_item := "Buku Sinta"
@export var deskripsi_item := ""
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
	if not _syarat_ok():
		if pesan_belum_waktunya != "" and PhoneUI.instance != null:
			PhoneUI.instance.show_toast(pesan_belum_waktunya)
		return
	_sudah = true
	_ambil()


func _ambil() -> void:
	diambil.emit()
	_bunyi()
	# Buku langsung hilang dari dunia, dialog tetap jalan
	visible = false
	for c in find_children("*", "CollisionObject3D", true, false):
		c.process_mode = Node.PROCESS_MODE_DISABLED
	var hp := PhoneUI.instance
	if hp != null and nama_item.strip_edges() != "":
		hp.add_item(nama_item, deskripsi_item)

	if kunci_pemain:
		_kunci(true)
	await get_tree().create_timer(jeda_sebelum_dialog).timeout
	if not adegan.is_empty():
		var c := CutsceneSisip.new()
		c.adegan = adegan
		get_tree().root.add_child(c)
		await c.selesai
	await _mainkan_dialog()
	if kunci_pemain:
		_kunci(false)

	if hp != null:
		if tugas_selesai.strip_edges() != "":
			hp.complete_task(tugas_selesai)
		if tugas_baru.strip_edges() != "":
			hp.add_task(tugas_baru)
	selesai.emit()
	queue_free()


func _mainkan_dialog() -> void:
	var hp := PhoneUI.instance
	for b in dialog:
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
			continue
		var tahan := lama_per_baris
		if tahan <= 0.0:
			tahan = 1.8 + teks.length() * 0.05
		if hp != null and hp.has_method("show_subtitle"):
			hp.show_subtitle(teks, siapa, tahan)
		else:
			print("%s: %s" % [siapa, teks])
		await get_tree().create_timer(tahan + 0.9).timeout


func _syarat_ok() -> bool:
	if tugas_syarat.strip_edges() == "":
		return true
	var hp := PhoneUI.instance
	if hp == null:
		return false
	var target := _norm(tugas_syarat)
	for t in hp.tasks:
		if _norm(str(t)) == target:
			return true
	return false


func _norm(teks: String) -> String:
	var r := teks.strip_edges().to_lower()
	while r.ends_with(".") or r.ends_with("!") or r.ends_with("?") or r.ends_with(" "):
		r = r.left(r.length() - 1)
	return r


func _kunci(on: bool) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.get_parent() == null:
		return
	var body := cam.get_parent().get_parent() as CharacterBody3D
	if body == null:
		return
	body.set_physics_process(not on)
	body.set_process_unhandled_input(not on)
	body.velocity = Vector3.ZERO


func _bunyi() -> void:
	if sfx_ambil == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = sfx_ambil
	p.volume_db = volume_db
	# Di root supaya suara tidak terpotong saat node ini dihapus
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
	body.name = "KolisiBuku"
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = kotak.size
	cs.shape = shape
	cs.position = kotak.get_center()
	body.add_child(cs)
	add_child(body)
