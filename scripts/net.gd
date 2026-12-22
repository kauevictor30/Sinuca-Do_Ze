extends Node
## Conexão entre dois jogadores sem servidor.
## - Mesma rede: o anfitrião anuncia a sala por broadcast UDP; quem procura ouve e lista.
## - Internet: pede ao roteador (UPnP) para abrir a porta e descobre o IP público.
## O código da sala é só o IP do anfitrião embaralhado em letras (a porta é fixa).
## O jogo em si (tacadas, estado da mesa) fica no main, por RPC.

signal rooms_changed
signal internet_ready(code: String, problem: String)
signal wrong_version ## O outro lado não passou no aperto de mão (versão diferente do jogo).

const PORT := 47000
const BEACON_PORT := 47001
## Versão do "idioma" da rede: suba o número sempre que mudar algum @rpc do main.
## Vai no anúncio da sala e no aperto de mão; quem tiver outro número não entra.
const GAME_ID := "sinuca-do-ze-2"
## 32 símbolos sem 0/O e 1/I, que se confundem na hora de ditar o código.
const ALPHABET := "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"

var rooms := {} ## ip -> {"name", "seen"} salas ouvidas na rede local
var _beacon: PacketPeerUDP
var _listener: PacketPeerUDP
var _beacon_in := 0.0
var _upnp: UPNP
var _upnp_thread: Thread

## Aperto de mão antes da partida: cada lado manda o GAME_ID e só aceita o mesmo.
## Sem isto, um app desatualizado entrava e travava na primeira tacada dele
## (o RPC chegava com outros argumentos e o anfitrião descartava sem avisar).
func _ready() -> void:
	multiplayer.auth_callback = _on_auth
	multiplayer.peer_authenticating.connect(func(id: int): multiplayer.send_auth(id, GAME_ID.to_utf8_buffer()))
	# Também chega aqui quando o outro lado nem sabe apertar a mão (versão antiga): o tempo esgota.
	multiplayer.peer_authentication_failed.connect(func(_id: int): wrong_version.emit())

func _on_auth(id: int, data: PackedByteArray) -> void:
	if data.get_string_from_utf8() == GAME_ID:
		multiplayer.complete_auth(id)
	else:
		multiplayer.disconnect_peer.call_deferred(id) # vira peer_authentication_failed

func is_online() -> bool:
	return multiplayer.multiplayer_peer is ENetMultiplayerPeer

func host() -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	_beacon.set_dest_address("255.255.255.255", BEACON_PORT)
	_upnp_thread = Thread.new()
	_upnp_thread.start(_open_router_port)
	return OK

func join(ip: String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err == OK:
		multiplayer.multiplayer_peer = peer
	return err

## Fecha tudo: conexão, anúncio e a porta aberta no roteador.
func close() -> void:
	_beacon = null
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if _upnp_thread:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	if _upnp:
		_upnp.delete_port_mapping(PORT, "UDP")
		_upnp = null

## Sala cheia (já tem os dois jogadores): para de anunciar.
func stop_beacon() -> void:
	_beacon = null

func _exit_tree() -> void:
	close()

# ---------- Rede local ----------

func listen(on: bool) -> void:
	if not on:
		_listener = null
		return
	rooms = {}
	_listener = PacketPeerUDP.new()
	if _listener.bind(BEACON_PORT) != OK:
		_listener = null

func _process(delta: float) -> void:
	if _beacon:
		_beacon_in -= delta
		if _beacon_in <= 0.0:
			_beacon_in = 1.0
			_beacon.put_packet(JSON.stringify({"game": GAME_ID, "name": device_name()}).to_utf8_buffer())
	if _listener:
		var changed := false
		while _listener.get_available_packet_count() > 0:
			var data = JSON.parse_string(_listener.get_packet().get_string_from_utf8())
			var ip := _listener.get_packet_ip()
			if data is Dictionary and data.get("game") == GAME_ID and ip != "":
				changed = changed or not rooms.has(ip)
				rooms[ip] = {"name": str(data.get("name", "Sala")), "seen": Time.get_ticks_msec()}
		for ip in rooms.keys():
			if Time.get_ticks_msec() - rooms[ip].seen > 3500: # sumiu: o anfitrião fechou a sala
				rooms.erase(ip)
				changed = true
		if changed:
			rooms_changed.emit()

static func device_name() -> String:
	var model := OS.get_model_name()
	if model != "GenericDevice":
		return model
	return OS.get_environment("USER") if OS.has_environment("USER") else "Sala"

## Primeiro IPv4 de rede local (casa/escola): 192.168.x, 10.x ou 172.16-31.x.
static func lan_ip() -> String:
	for ip in IP.get_local_addresses():
		if ip.count(".") == 3 and _private(ip):
			return ip
	return ""

static func _private(ip: String) -> bool:
	var p := ip.split(".")
	var a := int(p[0])
	var b := int(p[1])
	return a == 10 or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31)

# ---------- Internet (UPnP) ----------

## Roda numa thread: a busca pelo roteador pode levar segundos e travaria a tela.
func _open_router_port() -> void:
	var upnp := UPNP.new()
	var problem := ""
	var ip := ""
	if upnp.discover(2000, 2, "InternetGatewayDevice") != UPNP.UPNP_RESULT_SUCCESS \
			or upnp.get_gateway() == null or not upnp.get_gateway().is_valid_gateway():
		problem = "Seu roteador não respondeu (UPnP desligado?)."
	elif upnp.add_port_mapping(PORT, PORT, "Sinuca do Ze", "UDP", 0) != UPNP.UPNP_RESULT_SUCCESS:
		problem = "O roteador recusou abrir a porta %d." % PORT
	else:
		ip = upnp.query_external_address()
		if ip.count(".") != 3:
			problem = "Não consegui descobrir seu IP público."
		elif _private(ip) or ip.begins_with("100."):
			# 100.64.0.0/10 é o CGNAT: a operadora divide um IP entre vários clientes.
			problem = "Sua operadora usa CGNAT: quem está fora da sua rede não alcança você."
	_upnp = upnp
	internet_ready.emit.call_deferred(encode(ip) if problem == "" else "", problem)

# ---------- Código da sala ----------

## IPv4 (32 bits) -> 7 símbolos de 5 bits, no formato "ABC-DEFG".
static func encode(ip: String) -> String:
	var p := ip.split(".")
	var n := (int(p[0]) << 24) | (int(p[1]) << 16) | (int(p[2]) << 8) | int(p[3])
	var code := ""
	for i in 7:
		code = ALPHABET[n & 31] + code
		n >>= 5
	return code.substr(0, 3) + "-" + code.substr(3)

## Devolve o IP, ou "" se o código for inválido.
static func decode(code: String) -> String:
	var clean := code.to_upper().replace("-", "").replace(" ", "")
	if clean.length() != 7:
		return ""
	var n := 0
	for ch in clean:
		var v := ALPHABET.find(ch)
		if v < 0:
			return ""
		n = (n << 5) | v
	if n >= 1 << 32:
		return ""
	return "%d.%d.%d.%d" % [(n >> 24) & 255, (n >> 16) & 255, (n >> 8) & 255, n & 255]
