extends RefCounted
## Catálogo da loja de tacos. Skin nova = uma linha aqui + o modelo em view.gd (_build_skin).

const RARITY := {
	"comum": {"name": "Comum", "color": Color("adb5bd")},
	"mitica": {"name": "Mítica", "color": Color("c77dff")},
	"lendaria": {"name": "Lendária", "color": Color("ffe066")},
}

const LIST := {
	"classico": {"name": "Taco do Bar", "rarity": "comum", "price": 0,
		"desc": "O taco de sempre. Foi a única coisa que o Zé não perdeu."},
	"vassoura": {"name": "Cabo de Vassoura", "rarity": "comum", "price": 50,
		"desc": "Quebrou o taco? Serve o da vassoura."},
	"brasil": {"name": "Taco Verde-Amarelo", "rarity": "comum", "price": 80,
		"desc": "Pintado pra Copa e nunca mais lavado."},
	"neon": {"name": "Taco Neon", "rarity": "comum", "price": 100,
		"desc": "Brilha mais que a placa do bar."},
	"espingarda": {"name": "Espingarda de Um Cano", "rarity": "mitica", "price": 500,
		"desc": "Engatilha, mira e... POW! A tacada sai no tiro."},
	"ouro": {"name": "Taco de Ouro do Zé", "rarity": "lendaria", "price": 1000,
		"desc": "O troféu do título dos anos 70, ouro maciço (dizem). Faz chover faísca e deixa rastro dourado."},
}
