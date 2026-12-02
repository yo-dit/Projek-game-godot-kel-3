extends Node3D

# Pasang script ini di node ROOT scene gerbang (bukan langsung di file .glb).
# Susunan scene:
#   GerbangTangga   (Node3D + script ini)
#   └── gerbang_tangga_2daun_160   (drag file .glb ke sini)
#
# Pemain memanggil interact() lewat raycast (tekan E), sama seperti pintu kelas.

signal dibuka
signal ditutup

# Kalau true: gerbang tidak bisa dibuka, hanya bergoyang dan gembok kelihatan.
@export var terkunci := false
# Keadaan awal gerbang.
@export var terbuka := false
@export var pesan_terkunci := "Gerbangnya dikunci."
# Opsional: suara. Kosong = tanpa suara.
@export var sfx_buka: AudioStream
@export var sfx_tutup: AudioStream
@export var sfx_goyang: AudioStream

var _anim: AnimationPlayer
var _audio: AudioStreamPlayer3D
var _sibuk := false


func _ready() -> void:
	_anim = find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim == null:
		push_error("Gerbang: AnimationPlayer tidak ditemukan. Pastikan file .glb jadi child node ini.")
		return

	_audio = AudioStreamPlayer3D.new()
	add_child(_audio)

	_atur_gembok()

	# Mulai dalam keadaan terbuka: lompat langsung ke akhir animasi "buka"
	if terbuka and not terkunci and _anim.has_animation("buka"):
		_anim.play("buka")
		_anim.seek(_anim.current_animation_length, true)
		_anim.pause()


func interact() -> void:
	if _anim == null or _sibuk:
		return

	if terkunci:
		print(pesan_terkunci)
		_putar("goyang", sfx_goyang)
		return

	terbuka = not terbuka
	if terbuka:
		_putar("buka", sfx_buka)
		dibuka.emit()
	else:
		_putar("tutup", sfx_tutup)
		ditutup.emit()


# Dipanggil dari script lain, misalnya setelah pemain menemukan kunci.
func buka_kunci() -> void:
	terkunci = false
	_atur_gembok()


# Hanya bisa mengunci saat gerbang tertutup.
func kunci() -> void:
	if terbuka:
		return
	terkunci = true
	_atur_gembok()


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
	_anim.play(nama)
	await _anim.animation_finished
	_sibuk = false
