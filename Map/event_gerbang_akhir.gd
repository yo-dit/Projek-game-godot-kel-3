class_name EventGerbangAkhir
extends Node3D
# Event setelah pemain mencapai gerbang terakhir (lantai 3):
#   dialog (isi sendiri) -> objective HP berganti ke tujuan berikutnya.
#
# PASANG: Add Child Node > Node3D di scene level, beri script ini.
# Ada 2 cara pemicu (boleh dipakai salah satu atau dua-duanya, event hanya jalan sekali):
#   A) Isi "Gerbang" dengan node gerbang lantai 3. Event jalan saat gerbangnya TERBUKA.
#   B) Tambah child Area3D bernama "ZonaPicu" (+ CollisionShape3D) di node ini.
#      Event jalan saat pemain masuk zona itu (mis. di depan gerbang / di lantai 3).

signal mulai
signal selesai

@export_group("Pemicu")
@export var gerbang: Node
@export var sinyal_gerbang := "dibuka"      # atau "kunci_dibuka" = saat gembok terbuka
@export var jeda_sebelum_dialog := 0.6
@export var grup_pemain := ""               # kosong = CharacterBody3D apa saja
# Kalau diisi, event hanya jalan saat tugas ini sedang aktif di HP (opsional).
@export var tugas_syarat := ""

@export_group("Dialog")
# Satu baris satu ucapan. Format "Nama: teks" (nama boleh dikosongkan). Jumlah bebas.
@export var dialog: Array[String] = [
	"Sinta: TODO isi dialog di sini.",
]
@export var dialog_klik := true             # true = klik untuk lanjut (DialogKlik); false = otomatis
@export var lama_per_baris := 0.0           # 0 = otomatis sesuai panjang teks (mode otomatis)
@export var kunci_pemain := true            # pemain tidak bisa bergerak selama dialog

@export_group("Objective setelahnya")
# Tugas yang dicoret (kalau ada di daftar). Kosongkan kalau tidak perlu.
@export var tugas_selesai := ""
@export var tugas_baru := "Menuju kelas XII PPLG untuk mengambil buku."

@export_group("Suara")
@export var sfx_mulai: AudioStream
@export var volume_db := 0.0

var _zona: Area3D
var _sudah := false
var _jalan := false


func _ready() -> void:
	if gerbang != null:
		if gerbang.has_signal(sinyal_gerbang):
			gerbang.connect(sinyal_gerbang, _picu)
		else:
			push_warning("EventGerbangAkhir: '%s' tidak punya sinyal '%s'." % [gerbang.name, sinyal_gerbang])
	_zona = get_node_or_null("ZonaPicu") as Area3D
	if _zona == null and gerbang == null:
		push_warning("EventGerbangAkhir: isi 'Gerbang' atau tambah child Area3D 'ZonaPicu', kalau tidak event tidak akan jalan.")
	set_physics_process(_zona != null)


func _physics_process(_d: float) -> void:
	if _sudah or _jalan:
		return
	for b in _zona.get_overlapping_bodies():
		if _adalah_pemain(b):
			_picu()
			return


# Bisa juga dipanggil dari script lain: $EventGerbangAkhir.picu()
func picu() -> void:
	_picu()


func _picu() -> void:
	if _sudah or _jalan:
		return
	if not _syarat_ok():
		return
	_jalan = true
	_sudah = true
	mulai.emit()
	if kunci_pemain:
		_kunci(true)
	_bunyi()
	await get_tree().create_timer(jeda_sebelum_dialog).timeout
	await _mainkan_dialog()
	if kunci_pemain:
		_kunci(false)

	var hp := PhoneUI.instance
	if hp != null:
		if tugas_selesai.strip_edges() != "":
			hp.complete_task(tugas_selesai)
		if tugas_baru.strip_edges() != "":
			hp.add_task(tugas_baru)
	_jalan = false
	selesai.emit()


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


func _adalah_pemain(body: Node3D) -> bool:
	if grup_pemain != "":
		return body.is_in_group(grup_pemain)
	return body is CharacterBody3D


func _kunci(on: bool) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var body := cam.get_parent().get_parent() as CharacterBody3D if cam.get_parent() != null else null
	if body == null:
		return
	body.set_physics_process(not on)
	body.set_process_unhandled_input(not on)
	body.velocity = Vector3.ZERO


func _bunyi() -> void:
	if sfx_mulai == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = sfx_mulai
	p.volume_db = volume_db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
