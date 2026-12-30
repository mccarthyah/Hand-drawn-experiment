shader_type sky;
// A hand-drawn paper sky: warm paper at the horizon, brighter paper above,
// with fine grain and a soft wobbly band, so the sky reads as a sheet of
// sketchbook paper rather than a flat colour.

uniform vec3 paper_light : source_color = vec3(0.97, 0.945, 0.88);
uniform vec3 paper_warm : source_color = vec3(0.94, 0.89, 0.80);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, 0.0, 1.0);
	// the paper darkens slightly towards the horizon, like a watercolour wash
	float band = smoothstep(0.0, 0.55, up);
	vec3 col = mix(paper_warm, paper_light, band);
	// wobbly horizontal pencil band, low in the sky
	float wob = sin(dir.x * 5.0 + dir.z * 3.7) * 0.012 + sin(dir.x * 13.0 - dir.z * 9.0) * 0.006;
	float stripe = smoothstep(0.008, 0.0, abs(up - 0.085 - wob));
	col = mix(col, col * 0.985, stripe * 0.28);
	// paper grain
	float g = noise(dir.xz * 70.0 + dir.y * 20.0);
	col *= 0.985 + 0.03 * g;
	// below the horizon keep the paper tone rather than pure black
	if (dir.y < 0.0) {
		col = mix(paper_warm, paper_warm * 0.97, clamp(-dir.y * 2.0, 0.0, 1.0));
	}
	COLOR = col;
}
