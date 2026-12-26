shader_type canvas_item;
// Lamp light over the table: dark corners, a spotlight on whoever's turn it is, drifting smoke.
uniform vec2 spot = vec2(480.0, 270.0);
uniform float focus = 0.0;
uniform vec2 margin = vec2(0.0); // screen beyond the 960x540 table, on each side

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

vec4 over(vec4 base, vec3 colour, float a) {
	float out_a = a + base.a * (1.0 - a);
	return vec4((colour * a + base.rgb * base.a * (1.0 - a)) / max(out_a, 0.001), out_a);
}

void fragment() {
	vec2 p = floor((UV * (vec2(960.0, 540.0) + margin * 2.0) - margin) / 3.0) * 3.0;
	float flicker = 1.0 + 0.02 * sin(TIME * 7.3) * sin(TIME * 3.1);
	float edge = smoothstep(0.35, 1.1, length((p - vec2(480.0, 250.0)) / vec2(560.0, 360.0)) * flicker);
	float near = (1.0 - smoothstep(60.0, 240.0, length((p - spot) * vec2(1.0, 1.2)))) * focus;
	float dark = (0.55 * edge + 0.22 * focus) * (1.0 - 0.8 * near);
	float smoke = noise(p / 140.0 + vec2(TIME * 0.03, 0.0)) * 0.65 + noise(p / 55.0 - vec2(TIME * 0.045, TIME * 0.012)) * 0.35;
	vec4 look = vec4(0.03, 0.01, 0.0, dark);
	look = over(look, vec3(1.0, 0.68, 0.28), ((1.0 - edge) * 0.04 + near * 0.11) * flicker);
	COLOR = over(look, vec3(0.75, 0.7, 0.65), smoothstep(0.5, 0.85, smoke) * 0.025);
}
