// Material cartum (luz em degraus, como o Toon.material) que abre um buraco onde atrapalha a jogada:
// - um círculo na tela em volta da bola branca (recorte_centro / recorte_raio, globais que o view.gd
//   atualiza a cada quadro), para o corpo do adversário nunca tapar a mira;
// - tudo a menos de near_cut da câmera, para a câmera nunca "entrar" no corpo dele.
// O corte é seco (sem pontilhado): o contorno de tela (contorno.gdshader) desenha a borda do buraco
// como uma linha limpa. Pontilhado viraria um monte de pontinhos de tinta.
shader_type spatial;
render_mode diffuse_toon, specular_toon;

global uniform vec2 recorte_centro;
global uniform float recorte_raio;
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap, hint_default_white;
uniform float roughness = 0.7;
uniform float near_cut = 0.6;

void fragment() {
	vec2 off = (SCREEN_UV - recorte_centro) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
	if (length(off) < recorte_raio || -VERTEX.z < near_cut) {
		discard;
	}
	ALBEDO = albedo.rgb * texture(albedo_texture, UV).rgb;
	ROUGHNESS = roughness;
	RIM = 0.25;
	RIM_TINT = 0.6;
}
