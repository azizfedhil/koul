shader_type canvas_item;
// A red edge that creeps in when my time is nearly up.
uniform float strength = 0.0;

void fragment() {
	vec2 p = UV - 0.5;
	COLOR = vec4(0.85, 0.08, 0.05, smoothstep(0.3, 1.0, dot(p, p) * 2.0) * strength);
}
