shader_type canvas_item;
render_mode unshaded;
uniform float amount = 0.0;
uniform float brightness = 0.2;
uniform int effect = 0;
uniform vec3 hue : source_color = vec3(1.0);
uniform float aspect = 1.78;

void fragment() {
	vec2 p = (UV-0.5)*vec2(aspect,1.0);
	float d = length(p);
	vec3 rgb = mix(vec3(0.87,0.91,0.93),hue,0.10)*brightness;
	float alpha = amount;
	if (effect == 1) {
		// Ink-like plasma splash.
		float rim = d+0.035*sin(p.x*23.0)*cos(p.y*32.0);
		alpha *= 1.0-0.6*smoothstep(0.17,0.53,rim);
		rgb = mix(vec3(0.02,0.13,0.24),vec3(0.04,0.49,0.57),smoothstep(0.08,0.37,rim));
	} else if (effect >= 2) {
		float radius = mix(0.66,0.10,amount);
		alpha *= smoothstep(radius*0.64,radius+0.07,d);
		rgb = effect == 2 ? vec3(0.075,0.017,0.13) : vec3(0.035,0.026,0.085);
	}
	COLOR = vec4(rgb,alpha);
}
