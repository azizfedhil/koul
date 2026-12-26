shader_type canvas_item;
// Laid over my card when it is lost: it chars from the bottom up behind a glowing edge.
uniform float progress = 0.0;
uniform vec2 box = vec2(144.0, 172.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = floor(UV * box / 3.0) * 3.0 / box;
	float front = noise(p * vec2(6.0, 7.0)) * 0.35 + (1.0 - p.y) * 0.65;
	float t = progress * 1.2 - 0.1;
	vec4 look = vec4(0.06, 0.02, 0.01, front < t ? 0.6 * (1.0 - smoothstep(0.8, 1.0, progress)) : 0.0);
	if (abs(front - t) < 0.05) {
		look = vec4(mix(vec3(1.0, 0.35, 0.05), vec3(1.0, 0.85, 0.35), hash(p)), 1.0);
	}
	COLOR = look;
}
