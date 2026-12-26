shader_type canvas_item;
// The logo floats and sways like a hanging sign, catches the light now and then,
// and wobbles like jelly when tapped.
uniform vec2 box = vec2(264.0, 242.0);
uniform float poke = 0.0; // 1 at the moment of a tap, falling to 0

void vertex() {
	vec2 p = VERTEX - box * 0.5;
	float wobble = sin(poke * 18.0) * poke;
	p *= vec2(1.0 + wobble * 0.08, 1.0 - wobble * 0.08);
	float angle = sin(TIME * 1.1) * 0.022 + sin(poke * 12.0) * poke * 0.05;
	p = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * p;
	VERTEX = box * 0.5 + p + vec2(0.0, sin(TIME * 1.7) * 3.0);
}

void fragment() {
	// one quick band of warm light every five seconds
	float at = fract(TIME / 5.0) * 8.0 - 0.3;
	float shine = 1.0 - smoothstep(0.0, 0.14, abs(UV.x * 0.8 + UV.y * 0.4 - at));
	COLOR.rgb += vec3(1.0, 0.9, 0.65) * shine * 0.4;
}
