class_name CutsceneAdegan
extends Resource
# Satu "klik" cutscene: satu gambar + satu teks subtitle.
# Gambar yang sama boleh dipakai di beberapa adegan berturut-turut (tidak di-fade ulang).

@export var gambar: Texture2D
@export var siapa := ""                      # nama pembicara (kecil, di atas teks). Boleh kosong.
@export_multiline var teks := ""
@export var sfx: AudioStream                 # opsional, diputar sekali saat adegan ini muncul
