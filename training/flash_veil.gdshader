shader_type canvas_item;
render_mode unshaded;
uniform float amount = 0.0;
uniform float brightness = 0.2;
uniform int effect = 0;
uniform vec3 hue : source_color = vec3(1.0);
uniform float aspect = 1.78;
uniform float eye_radius = 0.17;
uniform float eye_soft = 0.018;
uniform float eye_opacity = 1.0;
uniform vec3 eye_color : source_color = vec3(0.08, 0.015, 0.14);

// Selector 4 only. The source is projected once at detonation by the lane;
// it stays attached to the retina, not to the crosshair as the camera turns.
uniform vec2 kite_origin = vec2(0.5);
uniform float kite_age = 0.0;
uniform float kite_after : hint_range(0.0, 1.0) = 0.0;
uniform bool kite_detail = true;

float kite_hash(float n) {
	// No texture fetches or transcendental hash per ray.
	float p = fract(n*0.1031);
	p *= p+33.33;
	return fract(p*(p+p));
}

// Polar cells put each tapered ray at a different angle/width/reach.
// A single axis/radial calculation replaces per-pixel loops over all rays.
float kite_fan(float turn, float r, float count, float seed) {
	float sector = fract(turn) * count;
	float id = floor(sector);
	float v = kite_hash(id + seed);
	float u = fract(sector) - (0.35 + 0.30 * v);
	float reach = 0.43 + 1.45 * kite_hash(id + seed + 39.0);
	float width = (0.085 + 0.23 * kite_hash(id + seed + 73.0)) *
		(1.0 - 0.45 * smoothstep(0.04, reach, r));
	float soft = 1.0 - smoothstep(width*0.12, width, abs(u));
	float skirt = 1.0-smoothstep(width*0.08, min(0.51, width*2.55), abs(u));
	return (0.79*soft+0.43*skirt) * (1.0 - smoothstep(reach*0.52,reach,r)) * (0.42+0.58*v);
}

vec3 kite_veil(vec2 uv) {
	vec2 q = (uv-kite_origin)*vec2(aspect,1.0);
	float r = length(q);
	float turn = atan(q.y,q.x+0.000001) / 6.2831853 + 0.5;
	// Slow drift only. No random frame seeds, strobing or global TIME.
	float age = max(kite_age, 0.0);
	float flow = 0.0021*sin(3.2*r-min(age,4.0)*0.67)+0.005*sin(min(age,4.0)*0.82);
	float rays = kite_fan(turn + flow, r, 25.0, 17.0);
	if (kite_detail) {
		rays += 0.40*kite_fan(turn + 0.197 - flow, r, 44.0, 81.0);
	}
	float halo = exp(-r * 5.4);
	float core = 1.0-smoothstep(0.008,0.078,r);
	float broad = 0.5+0.5*cos(turn*6.2831853*7.0 + sin(turn*6.2831853*3.0+age*0.13));
	vec3 field = mix(vec3(0.105,0.28,0.218),vec3(0.286,0.435,0.31),broad);
	vec3 green = mix(field,vec3(0.50,0.70,0.41),exp(-r*2.3));
	green = mix(green,vec3(0.73,0.92,0.60),clamp(rays*(0.84+0.16*halo),0.0,1.0));
	green = mix(green,vec3(0.91,0.88,0.48),0.81*halo*halo);
	green = mix(green,vec3(1.0,0.975,0.79),core);
	if (kite_detail) {
		// Sparse motes drift through a fixed cell lattice, with smooth cell edges.
		vec2 grid = (q+vec2(age*0.009,age*0.018))*11.0;
		vec2 cell = floor(grid);
		float h = kite_hash(cell.x + cell.y*71.0);
		vec2 seed = vec2(kite_hash(h*87.3), kite_hash(h*16.2));
		float speck = 1.0-smoothstep(0.0,0.019+0.019*h,length(fract(grid)-0.12-0.76*seed));
		green = mix(green, vec3(0.78,0.91,0.63), 0.55*step(0.83,h)*speck);
	}
	vec3 warm = mix(vec3(0.73,0.53,0.39),vec3(1.0,0.85,0.67),0.48+0.52*exp(-r*2.7));
	// Never exceed the existing flash light setting, including low-stimulus cap.
	return mix(green,warm,clamp(kite_after,0.0,1.0))*clamp(brightness,0.0,1.0);
}

void fragment() {
	vec2 p = (UV-0.5)*vec2(aspect,1.0);
	float d = length(p);
	vec3 rgb = mix(vec3(0.87,0.91,0.93),hue,0.10)*brightness;
	float alpha = amount;
	if (effect == 4) {
		rgb = kite_veil(UV);
	} else if (effect == 1) {
		// Ink-like plasma splash.
		float rim = d+0.035*sin(p.x*23.0)*cos(p.y*32.0);
		alpha *= 1.0-0.6*smoothstep(0.17,0.53,rim);
		rgb = mix(vec3(0.02,0.13,0.24),vec3(0.04,0.49,0.57),smoothstep(0.08,0.37,rim));
	} else if (effect == 2) {
		// Nearsight: a small clear disc locked to the crosshair, solid dark outside.
		float radius = mix(1.2, eye_radius, amount);
		alpha = smoothstep(radius - eye_soft, radius + eye_soft, d) * eye_opacity * step(0.001, amount);
		rgb = eye_color;
	} else if (effect == 3) {
		float radius = mix(0.66,0.10,amount);
		alpha *= smoothstep(radius*0.64,radius+0.07,d);
		rgb = vec3(0.035,0.026,0.085);
	}
	COLOR = vec4(rgb,alpha);
}
