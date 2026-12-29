// Linha da mira: uma fita sempre virada para a câmera e com a mesma espessura na tela, perto ou longe.
// É transparente e não grava profundidade: o contorno preto (contorno.gdshader) não a enxerga.
shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float thickness = 7.0; // em pixels numa tela de 720 de altura
instance uniform vec4 color : source_color = vec4(1.0);

void vertex() {
	// O nó é esticado em x ao longo do segmento; o y do quadrado vira a largura da fita.
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX.x, 0.0, 0.0, 1.0)).xyz;
	vec3 along = MODELVIEW_MATRIX[0].xyz;
	vec3 side = normalize(cross(along, at));
	float pixel = 2.0 * max(-at.z, 0.01) / (abs(PROJECTION_MATRIX[1][1]) * 720.0);
	VERTEX = at + side * VERTEX.y * thickness * pixel;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	ALBEDO = color.rgb;
	ALPHA = color.a * (1.0 - smoothstep(0.36, 0.5, abs(UV.y - 0.5))); // borda macia, sem serrilhado
}
