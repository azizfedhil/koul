shader_type canvas_item;
// An uneasy shimmer round a claim that can still be called a bluff.
uniform vec2 box = vec2(148.0, 166.0);

void fragment() {
	vec2 p = floor(UV * box / 3.0) * 3.0 + 1.5;
	vec2 c = p - box / 2.0;
	float d = length(max(abs(c) - (box / 2.0 - 16.0), 0.0));
	float wobble = sin(atan(c.y, c.x) * 7.0 + TIME * 2.2) * 4.0;
	float glow = 1.0 - smoothstep(0.0, 11.0 + wobble, d);
	COLOR = vec4(1.0, 0.34, 0.22, glow * (0.55 + 0.2 * sin(TIME * 1.8)));
}
