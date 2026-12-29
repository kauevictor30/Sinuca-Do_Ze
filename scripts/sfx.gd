extends Node
## Sons do jogo. Os de sinuca vêm das gravações em res://fx: cada arquivo tem várias batidas
## (taco, choque, caçapa), então tocamos só o trecho certo de cada um. Os demais são sintetizados.
## Uma fila circular de players deixa vários sons tocarem ao mesmo tempo (o estouro da saída).

const RATE := 22050
const VOICES := 16
const FADE := 0.03 ## Fade no fim do trecho: cortar o som no meio da onda dá um estalo.
## [arquivo em res://fx, início, duração] em segundos, medidos nos picos de cada gravação.
const CLIPS := {
	"cue": [
		["alex_jauk-billiard-sound-01-288421", 0.45, 0.13],
		["alex_jauk-billiard-sound-02-288423", 0.39, 0.09],
		["alex_jauk-billiard-sound-03-288424", 0.075, 0.17],
		["alex_jauk-billiard-sound-05-288416", 0.24, 0.18]],
	"clack": [
		["alex_jauk-billiard-sound-01-288421", 0.585, 0.45],
		["alex_jauk-billiard-sound-02-288423", 0.48, 0.5],
		["alex_jauk-billiard-sound-03-288424", 0.25, 0.45],
		["alex_jauk-billiard-sound-05-288416", 0.425, 0.45],
		["alex_jauk-billiard-sound-04-288422", 0.08, 0.26],
		["alex_jauk-billiard-sound-04-288422", 0.35, 0.3]],
	"pocket": [
		["alex_jauk-billiard-hole-288419", 0.07, 0.4],
		["alex_jauk-billiard-hole-2-288420", 0.17, 0.32],
		["alex_jauk-billiard-sound-03-288424", 0.79, 0.3],
		["alex_jauk-billiard-sound-05-288416", 1.265, 0.3]],
	"rack": [["alex_jauk-billiard-setup-sound-288418", 0.0, 1.25]],
	"chalk": [["freesound_community-adding-chalk-to-a-snooker-cue-102468", 2.5, 0.9]],
	"cue_down": [["freesound_community-snooker-cue-put-on-table-81295", 0.42, 1.3]],
}

var _sounds := {}
var _files := {}
var _players: Array[AudioStreamPlayer] = []
var _ends := {} ## player -> [hora de parar, volume original]
var _clock := 0.0
var _next := 0
var _clink_in := 5.0

func _ready() -> void:
	_sounds = {
		"rail": _make(0.16, _rail),
		"boom": _make(0.9, _boom),
		"magic": _make(0.75, _magic),
		"lose": _make(0.9, _lose),
		"clink": _make(0.6, _clink),
		"gulp": _make(0.2, _gulp),
		"cock": _make(0.3, _cock),
		"shot": _make(0.9, _shot),
	}
	for list in CLIPS.values():
		for clip in list:
			if not _files.has(clip[0]):
				_files[clip[0]] = load("res://fx/%s.mp3" % clip[0])
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = &"Efeitos"
		add_child(p)
		_players.append(p)

## volume de 0 a 1; o pitch varia um pouco para o som não ficar repetitivo.
func play(sound: String, volume := 1.0, pitch := 1.0) -> void:
	var p := _players[_next]
	_next = (_next + 1) % VOICES
	p.volume_db = linear_to_db(clampf(volume, 0.02, 1.0))
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	if CLIPS.has(sound):
		var clip: Array = CLIPS[sound].pick_random()
		p.stream = _files[clip[0]]
		p.play(clip[1])
		_ends[p] = [_clock + clip[2] / p.pitch_scale, p.volume_db]
	else:
		_ends.erase(p)
		p.stream = _sounds[sound]
		p.play()

func _process(delta: float) -> void:
	_clock += delta
	for p in _ends.keys():
		var left: float = _ends[p][0] - _clock
		if left <= 0.0:
			p.stop()
			_ends.erase(p)
		elif left < FADE:
			p.volume_db = _ends[p][1] + linear_to_db(left / FADE)
	# De vez em quando alguém brinda no balcão.
	_clink_in -= delta
	if _clink_in <= 0.0:
		_clink_in = randf_range(6.0, 15.0)
		play("clink", 0.12, randf_range(0.85, 1.2))

func _make(duration: float, wave: Callable) -> AudioStreamWAV:
	var n := int(duration * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var st := {"lp": 0.0, "ph": 0.0}
	for i in n:
		var s: float = wave.call(float(i) / RATE, st)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav

# ---------- Fórmulas ----------

## Ruído "abafado": cada amostra anda só um pouco em direção a um valor aleatório (filtro passa-baixa).
func _muffled(st: Dictionary, amount: float) -> float:
	st.lp += (randf_range(-1.0, 1.0) - st.lp) * amount
	return st.lp

## Tabela: nenhuma gravação tem uma batida de tabela isolada, então ela continua sintetizada.
func _rail(t: float, st: Dictionary) -> float:
	return sin(TAU * 110.0 * t) * exp(-t * 30.0) * 0.8 + _muffled(st, 0.2) * exp(-t * 50.0) * 1.2

func _boom(t: float, st: Dictionary) -> float:
	st.ph += (60.0 - 35.0 * t) / RATE
	return _muffled(st, 0.08) * exp(-t * 4.0) * 2.5 + sin(TAU * st.ph) * exp(-t * 3.0) * 0.8

func _magic(t: float, _st: Dictionary) -> float:
	var notes := [523.25, 659.25, 783.99, 1046.5] # dó-mi-sol-dó
	var i := mini(int(t / 0.11), 3)
	var since := t - i * 0.11
	return (sin(TAU * notes[i] * t) + 0.3 * sin(TAU * notes[i] * 2.0 * t)) * exp(-since * 6.0) * 0.5

func _lose(t: float, st: Dictionary) -> float:
	st.ph += (420.0 - 300.0 * t) / RATE
	return sin(TAU * st.ph + 0.4 * sin(TAU * 6.0 * t)) * maxf(0.0, 1.0 - t / 0.9) * 0.6

func _clink(t: float, _st: Dictionary) -> float:
	return (sin(TAU * 3200.0 * t) * 0.5 + sin(TAU * 4730.0 * t) * 0.3 + sin(TAU * 6100.0 * t) * 0.2) * exp(-t * 10.0)

## Gole: uma "bolha" grave cujo tom despenca rápido.
func _gulp(t: float, st: Dictionary) -> float:
	st.ph += (120.0 + 420.0 * exp(-t * 9.0)) / RATE
	return sin(TAU * st.ph) * exp(-t * 14.0) * (1.0 - exp(-t * 300.0)) * 0.9

## Engatilhar: "clec" e, um pouquinho depois, "clac" (o cão travando).
func _cock(t: float, _st: Dictionary) -> float:
	var s := 0.0
	for k in [0.0, 0.11]:
		if t >= k:
			var d: float = t - k
			s += (randf_range(-1.0, 1.0) * exp(-d * 500.0) + sin(TAU * 3400.0 * d) * exp(-d * 180.0) * 0.6) * (0.8 if k == 0.0 else 1.0)
	return s * 0.8

## Tiro: estalo de ruído bem curto + estrondo grave que vai sumindo (e um eco abafado do bar).
func _shot(t: float, st: Dictionary) -> float:
	var crack := randf_range(-1.0, 1.0) * exp(-t * 60.0) * 1.4
	var boom := _muffled(st, 0.25) * exp(-t * 7.0) * 1.8 + sin(TAU * 55.0 * t) * exp(-t * 9.0) * 0.9
	return crack + boom
