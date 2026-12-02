class_name PesanKunci
extends Node
# Pesan HP dari Dodit & Budi (petunjuk kunci). Notifikasi muncul di kanan bawah,
# isi chat masuk ke aplikasi Pesan di HP.
#
# Pasang: Add Child Node > Node, beri script ini. Lalu isi di Inspector:
#   - Pemicu : drag node PenampakanPakArman (pesan muncul setelah event-nya selesai)
#   - Pesan  : isi tiap baris dengan format  "Nama: isi pesan"
#              contoh  "Dodit: Kunci gerbang tangga kayaknya di ruang BK."
#   Nama bebas (Dodit, Budi, dll). Baris dengan nama = Nama Pemain jadi balasan kamu (rata kanan).

signal pesan_masuk(kontak: String, teks: String)
signal selesai

@export_group("Pemicu")
@export var pemicu: Node                      # node dengan sinyal "selesai" (mis. PenampakanPakArman)
@export var sinyal_pemicu := "selesai"
@export var mulai_otomatis := false           # true = jalan sendiri tanpa pemicu (saat game mulai)
@export var jeda_setelah_pemicu := 2.0

@export_group("Pesan")
@export var pesan: Array[String] = [
	"Dodit: TODO isi pesan Dodit di sini.",
	"Budi: TODO isi pesan Budi di sini.",
]
@export var nama_pemain := "Saya"             # nama di awal baris yang dianggap balasan pemain
@export var jeda_antar_pesan := 3.5
@export var notif_tiap_pesan := true          # false = notifikasi hanya untuk pesan pertama tiap kontak
@export var lama_notif := 4.0

@export_group("Suara")
@export var sfx_notif: AudioStream
@export var volume_db := 0.0

var _sudah := false


func _ready() -> void:
	if pemicu != null and pemicu.has_signal(sinyal_pemicu):
		pemicu.connect(sinyal_pemicu, kirim)
	elif pemicu != null:
		push_warning("PesanKunci: node pemicu tidak punya sinyal '%s'." % sinyal_pemicu)
	if mulai_otomatis:
		kirim.call_deferred()


# Bisa juga dipanggil dari script lain: $PesanKunci.kirim()
func kirim() -> void:
	if _sudah:
		return
	_sudah = true
	await get_tree().create_timer(jeda_setelah_pemicu).timeout
	var phone = _phone()
	if phone == null:
		push_warning("PesanKunci: PhoneUI tidak ditemukan.")
		return
	var sudah_notif := {}
	for baris in pesan:
		var kontak := ""
		var teks := baris
		var idx := baris.find(":")
		if idx > 0 and idx < 24:
			kontak = baris.substr(0, idx).strip_edges()
			teks = baris.substr(idx + 1).strip_edges()
		if teks == "" or teks.begins_with("TODO"):
			continue
		if kontak == "":
			kontak = "Dodit"
		var dari_saya := kontak == nama_pemain
		if dari_saya:
			# balasan pemain masuk ke chat kontak terakhir yang bicara
			kontak = _kontak_terakhir(sudah_notif)
			phone.add_message(kontak, teks, true)
		else:
			var tampil_notif: bool = notif_tiap_pesan or not sudah_notif.has(kontak)
			if tampil_notif:
				phone.add_message_notif(kontak, teks, false, lama_notif)
				_bunyi()
			else:
				phone.add_message(kontak, teks, false)
			sudah_notif[kontak] = true
		pesan_masuk.emit(kontak, teks)
		await get_tree().create_timer(jeda_antar_pesan).timeout
	selesai.emit()


func _kontak_terakhir(d: Dictionary) -> String:
	var k := ""
	for key in d:
		k = str(key)
	return k if k != "" else "Dodit"


func _bunyi() -> void:
	if sfx_notif == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = sfx_notif
	p.volume_db = volume_db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func _phone():
	return PhoneUI.instance
