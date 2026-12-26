shader_type canvas_item;
// An opponent's card crumbles into embers before its role is shown.
uniform float progress = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void fragment() {
	float n = noise(floor(UV / TEXTURE_PIXEL_SIZE) * 0.45) * 0.99;
	float t = progress * 1.15 - 0.15;
	if (n < t) {
		COLOR.a = 0.0;
	} else if (n < t + 0.15) {
		COLOR.rgb = vec3(1.0, 0.55, 0.1);
	}
}
