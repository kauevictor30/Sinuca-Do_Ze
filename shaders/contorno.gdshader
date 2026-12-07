// Contorno de desenho animado da cena inteira, num passe só (no lugar de uma casca preta por objeto).
// Lê a profundidade da tela: onde ela "quebra" (a borda de um objeto na frente de outro) ou dobra
// (a quina de uma caixa), pinta tinta. Um plano liso não vira linha porque 1/profundidade muda em
// linha reta na tela, e a soma dos vizinhos menos duas vezes o centro dá zero (é a segunda derivada).
// Fica num quadrado colado na câmera (view.gd) e é desenhado por cima de tudo que é opaco.
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 ink : source_color = vec4(0.114, 0.063, 0.125, 1.0);
uniform float thickness = 1.0; // em pixels numa tela de 720 de altura
uniform float sensitivity = 0.012; // quanto a profundidade tem que dobrar para virar linha
uniform float max_distance = 12.0; // longe disso a linha some (o fundo do bar não vira rabisco)

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0); // o quadrado cobre a tela, esteja a câmera onde estiver
}

// 1 / distância até a câmera: muda em linha reta ao longo de um plano visto na tela.
float inv_depth(vec2 uv, mat4 inv_proj) {
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, texture(depth_tex, uv).r, 1.0);
	return v.w / max(-v.z, 0.0001);
}

void fragment() {
	vec2 px = thickness * (VIEWPORT_SIZE.y / 720.0) / VIEWPORT_SIZE;
	float c = inv_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	float l = inv_depth(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float r = inv_depth(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float u = inv_depth(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float d = inv_depth(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	// Mede pelo mais perto dos vizinhos: a linha sai no objeto da frente, não no fundo.
	float nearest = max(max(max(c, l), max(r, u)), d);
	float bend = (abs(l + r - 2.0 * c) + abs(u + d - 2.0 * c)) / nearest;
	float fade = 1.0 - smoothstep(max_distance * 0.6, max_distance, 1.0 / nearest);
	ALBEDO = ink.rgb;
	ALPHA = step(sensitivity, bend) * fade * ink.a;
}
