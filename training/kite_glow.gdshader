shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;

// Local halo, not a post-process: walls and the bird still depth-test normally.
// Inverse-view axes billboard the quad; the basis lengths keep real perspective.
uniform vec4 ink : source_color = vec4(1.0,0.49,0.12,0.56);
uniform float light_cap : hint_range(0.0,1.0) = 1.0;
void vertex() {
	mat4 front = mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * length(MODEL_MATRIX[0].xyz),0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * length(MODEL_MATRIX[1].xyz),0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * length(MODEL_MATRIX[2].xyz),0.0),
		MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * front;
}
void fragment() {
	vec2 q = UV*2.0-1.0;
	float d = dot(q,q);
	ALBEDO = ink.rgb*light_cap;
	ALPHA = ink.a * exp(-3.8*d) * (1.0-smoothstep(0.44,1.0,d));
}
