shader_type canvas_item;
// Thin steam rising off a glass of tea.

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = floor(UV * vec2(14.0, 22.0)) / vec2(14.0, 22.0);
	float sway = sin(p.y * 6.0 + TIME * 1.6) * 0.16 * (1.0 - p.y);
	float column = 1.0 - smoothstep(0.05, 0.4, abs(p.x - 0.5 - sway));
	float wisp = noise(vec2(p.x * 4.0, p.y * 5.0 + TIME * 1.3));
	float fade = smoothstep(0.0, 0.45, p.y) * (1.0 - smoothstep(0.85, 1.0, p.y));
	COLOR = vec4(0.95, 0.92, 0.86, column * fade * smoothstep(0.25, 0.8, wisp) * 0.55);
}
