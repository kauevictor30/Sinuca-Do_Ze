extends RefCounted
## Discoteca: os discos da radiola.
## Junta as músicas que vêm com o jogo (as playlists de res://musicas, quando existem) com as que o
## jogador importou do aparelho. Não sabe nada de tela nem de player: o lobby pede a faixa e toca.
##
## Importar = copiar o arquivo para user://musicas/. Assim o disco continua lá mesmo que o original
## seja apagado ou movido, e no Android não dependemos da permissão do seletor de arquivos depois.

const DIR := "user://musicas/"
const SAVE_PATH := "user://discoteca.json"
const MAX_BYTES := 60 * 1024 * 1024 ## Um arquivo maior que isso não é música, é um álbum inteiro em WAV.
const FILTERS := ["*.mp3, *.ogg, *.wav ; Músicas (MP3, OGG, WAV)"]

## Resultado de importar um arquivo.
enum { ADDED, REPEATED, INVALID }

## Cada disco: {title, artist} e mais
## - file: nome do arquivo em user://musicas/ (importado pelo jogador), ou
## - stream: o AudioStream já carregado (veio com o jogo).
var discs: Array[Dictionary] = []

var _cache_index := -1 ## Só a faixa tocando fica decodificada na memória.
var _cache: AudioStream

# ---------- Carregar e salvar ----------

## Monta a lista: primeiro os discos do jogo, depois os importados (na ordem em que entraram).
func load_all(bundled_playlists := []) -> void:
	discs.clear()
	_forget_cache()
	for path in bundled_playlists:
		if _bundled_ok(path):
			_add_bundled(load(path))
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not data is Array:
		return
	for item in data:
		# Arquivo apagado por fora (limpeza do aparelho): o disco some sem quebrar a radiola.
		if item is Dictionary and item.has("file") and FileAccess.file_exists(DIR + str(item.file)):
			discs.append({"title": str(item.get("title", "")), "artist": str(item.get("artist", "")), "file": str(item.file)})

## A playlist do jogo só vale se as mp3 dela existirem: no repositório público e nas lojas elas
## não vêm, e carregar assim enche o log de erro.
static func _bundled_ok(path: String) -> bool:
	if path == "" or not ResourceLoader.exists(path):
		return false
	for dep in ResourceLoader.get_dependencies(path):
		if not ResourceLoader.exists(dep.get_slice("::", dep.get_slice_count("::") - 1)):
			return false
	return true

func _add_bundled(res: Resource) -> void:
	if res is AudioStreamPlaylist:
		for i in res.stream_count:
			var s: AudioStream = res.get_list_stream(i)
			if s:
				discs.append({"title": s.resource_path.get_file().get_basename(), "artist": "", "stream": s})
	elif res is AudioStream:
		discs.append({"title": res.resource_path.get_file().get_basename(), "artist": "", "stream": res})

func save() -> void:
	var out := []
	for d in discs:
		if d.has("file"):
			out.append({"title": d.title, "artist": d.artist, "file": d.file})
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, "\t"))

# ---------- Consultas ----------

func size() -> int:
	return discs.size()

func is_empty() -> bool:
	return discs.is_empty()

## Só o que o jogador importou pode ser tirado (os do jogo vêm no pacote).
func is_imported(i: int) -> bool:
	return i >= 0 and i < discs.size() and discs[i].has("file")

## "Artista - Título", ou só o título.
func label(i: int) -> String:
	if i < 0 or i >= discs.size():
		return ""
	var d: Dictionary = discs[i]
	return d.title if d.artist == "" else "%s - %s" % [d.artist, d.title]

## A faixa pronta pra tocar; null se o arquivo estragou.
func stream(i: int) -> AudioStream:
	if i < 0 or i >= discs.size():
		return null
	var d: Dictionary = discs[i]
	if d.has("stream"):
		return d.stream
	if i != _cache_index:
		_cache = decode(FileAccess.get_file_as_bytes(DIR + d.file), d.file.get_extension())
		_cache_index = i
	return _cache

# ---------- Importar e tirar ----------

## Importa os arquivos escolhidos no seletor. Devolve {added, repeated, invalid: [nomes]} e a
## posição do primeiro disco novo em "first" (-1 se nenhum entrou).
func import_files(paths: PackedStringArray) -> Dictionary:
	var report := {"added": 0, "repeated": 0, "invalid": [], "first": -1}
	for path in paths:
		var name := display_name(path)
		var bytes := PackedByteArray()
		var f := FileAccess.open(path, FileAccess.READ)
		if f and f.get_length() <= MAX_BYTES:
			bytes = f.get_buffer(f.get_length())
		var before := discs.size()
		match import_bytes(bytes, name):
			ADDED:
				report.added += 1
				if report.first < 0:
					report.first = before
			REPEATED:
				report.repeated += 1
			_:
				report.invalid.append(name)
	if report.added > 0:
		save()
	return report

## Valida os bytes, copia para user://musicas/ e põe o disco no fim da lista.
## O nome do arquivo na pasta é o MD5 do conteúdo: a mesma música importada duas vezes não duplica.
func import_bytes(bytes: PackedByteArray, fallback_title: String) -> int:
	var kind := sniff(bytes)
	if kind == "":
		return INVALID
	var audio := decode(bytes, kind)
	if audio == null or audio.get_length() <= 0.0:
		return INVALID # ex.: .ogg com Opus dentro (o Godot só toca Vorbis)
	var file := "%s.%s" % [_md5(bytes), kind]
	for d in discs:
		if d.get("file", "") == file:
			return REPEATED
	DirAccess.make_dir_recursive_absolute(DIR)
	var out := FileAccess.open(DIR + file, FileAccess.WRITE)
	if out == null:
		return INVALID
	out.store_buffer(bytes)
	out.close()
	var tags := read_tags(bytes, kind, audio)
	discs.append({
		"title": tags.title if tags.title != "" else fallback_title,
		"artist": tags.artist,
		"file": file,
	})
	return ADDED

func remove(i: int) -> void:
	if not is_imported(i):
		return
	DirAccess.remove_absolute(DIR + discs[i].file)
	discs.remove_at(i)
	_forget_cache()
	save()

func _forget_cache() -> void:
	_cache_index = -1
	_cache = null

# ---------- Formatos (funções puras: dá pra testar sem tela) ----------

## Descobre o formato pelos primeiros bytes, não pela extensão: no Android o seletor
## pode devolver um endereço "content://..." sem extensão nenhuma.
static func sniff(b: PackedByteArray) -> String:
	if b.size() < 12:
		return ""
	if b[0] == 0x49 and b[1] == 0x44 and b[2] == 0x33: # "ID3"
		return "mp3"
	if b[0] == 0xFF and (b[1] & 0xE0) == 0xE0: # quadro MPEG sem etiqueta
		return "mp3"
	if b.slice(0, 4).get_string_from_ascii() == "OggS":
		# Ogg é só a caixa: dentro pode ter Opus, que o Godot não toca. O Vorbis se anuncia no byte 29.
		return "ogg" if b.size() > 35 and b.slice(29, 35).get_string_from_ascii() == "vorbis" else ""
	if b.slice(0, 4).get_string_from_ascii() == "RIFF" and b.slice(8, 12).get_string_from_ascii() == "WAVE":
		return "wav"
	return ""

static func decode(b: PackedByteArray, kind: String) -> AudioStream:
	if b.is_empty():
		return null
	match kind:
		"mp3":
			return AudioStreamMP3.load_from_buffer(b)
		"ogg":
			return AudioStreamOggVorbis.load_from_buffer(b)
		"wav":
			return AudioStreamWAV.load_from_buffer(b)
	return null

## {title, artist}. O Godot lê as etiquetas de OGG e WAV; a do MP3 (ID3) lemos na mão.
static func read_tags(b: PackedByteArray, kind: String, audio: AudioStream = null) -> Dictionary:
	if kind == "mp3":
		return id3(b)
	var tags := {"title": "", "artist": ""}
	if audio and audio.has_method("get_tags"):
		var raw: Dictionary = audio.get_tags()
		for key in raw:
			var k := str(key).to_lower()
			if k in ["title", "inam"]: # INAM/IART: nomes das etiquetas dentro do WAV
				tags.title = str(raw[key]).strip_edges()
			elif k in ["artist", "iart"]:
				tags.artist = str(raw[key]).strip_edges()
	return tags

## Lê título e artista da etiqueta ID3v2 (versões 2.2, 2.3 e 2.4).
static func id3(b: PackedByteArray) -> Dictionary:
	var tags := {"title": "", "artist": ""}
	if b.size() < 10 or b.slice(0, 3).get_string_from_ascii() != "ID3":
		return tags
	var ver: int = b[3]
	var flags: int = b[5]
	var end := mini(10 + _syncsafe(b, 6), b.size())
	var pos := 10
	if flags & 0x40 and ver >= 3: # cabeçalho estendido: pula
		pos += _syncsafe(b, 10) if ver == 4 else _be32(b, 10) + 4
	var id_len := 3 if ver == 2 else 4
	var head_len := 6 if ver == 2 else 10
	var want := {"TT2": "title", "TP1": "artist"} if ver == 2 else {"TIT2": "title", "TPE1": "artist"}
	while pos + head_len <= end:
		var id := b.slice(pos, pos + id_len).get_string_from_ascii()
		if id == "" or b[pos] == 0: # chegou no enchimento de zeros
			break
		var size: int
		if ver == 2:
			size = (b[pos + 3] << 16) | (b[pos + 4] << 8) | b[pos + 5]
		elif ver == 4:
			size = _syncsafe(b, pos + 4)
		else:
			size = _be32(b, pos + 4)
		var body := pos + head_len
		if size <= 0 or body + size > end:
			break
		if want.has(id):
			tags[want[id]] = _id3_text(b.slice(body, body + size))
		pos = body + size
	return tags

## Texto de um quadro ID3: o primeiro byte diz a codificação.
static func _id3_text(f: PackedByteArray) -> String:
	if f.size() < 2:
		return ""
	var enc: int = f[0]
	var data := f.slice(1)
	var s := ""
	match enc:
		0: # Latin-1: cada byte é um caractere
			for c in data:
				if c == 0:
					break
				s += String.chr(c)
		1, 2: # UTF-16 (1 = com BOM; 2 = big-endian sem BOM)
			var big := enc == 2
			if data.size() >= 2 and data[0] == 0xFE and data[1] == 0xFF:
				big = true
				data = data.slice(2)
			elif data.size() >= 2 and data[0] == 0xFF and data[1] == 0xFE:
				data = data.slice(2)
			# O texto termina no primeiro par de zeros alinhado (corta antes de decodificar).
			for i in range(0, data.size() - 1, 2):
				if data[i] == 0 and data[i + 1] == 0:
					data = data.slice(0, i)
					break
			if big: # o Godot lê UTF-16 little-endian: troca os pares de bytes
				for i in range(0, data.size() - 1, 2):
					var t := data[i]
					data[i] = data[i + 1]
					data[i + 1] = t
			s = data.get_string_from_utf16()
		_: # 3 = UTF-8
			var zero := data.find(0)
			s = (data if zero < 0 else data.slice(0, zero)).get_string_from_utf8()
	return s.strip_edges()

static func _syncsafe(b: PackedByteArray, at: int) -> int:
	if at + 4 > b.size():
		return 0
	return ((b[at] & 0x7F) << 21) | ((b[at + 1] & 0x7F) << 14) | ((b[at + 2] & 0x7F) << 7) | (b[at + 3] & 0x7F)

static func _be32(b: PackedByteArray, at: int) -> int:
	if at + 4 > b.size():
		return 0
	return (b[at] << 24) | (b[at + 1] << 16) | (b[at + 2] << 8) | b[at + 3]

static func _md5(b: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	ctx.update(b)
	return ctx.finish().hex_encode()

## Nome legível a partir do caminho: "Minha Musica.mp3" -> "Minha Musica".
## Endereços do Android ("content://.../audio%3A1234") não têm nome bom: viram "Música sem nome".
static func display_name(path: String) -> String:
	var name := path.get_file().uri_decode().get_basename().strip_edges()
	if name == "" or name.contains(":") or name.is_valid_int():
		return "Música sem nome"
	return name
