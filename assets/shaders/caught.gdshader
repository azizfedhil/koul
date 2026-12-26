shader_type canvas_item;
// A caught bluff: a comic burst slams open behind the shout.
uniform float progress = 0.0;
uniform vec2 centre = vec2(510.0, 215.0);
uniform vec4 tint : source_color = vec4(0.72, 0.2, 0.16, 1.0);

varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec2 p = (floor(at / 4.0) * 4.0 - centre) * vec2(1.0, 1.45);
	float r = length(p);
	float a = atan(p.y, p.x);
	vec3 colour = mix(tint.rgb, tint.rgb * 0.25, smoothstep(100.0, 640.0, r));
	colour += step(0.0, sin(a * 20.0 + TIME * 2.4)) * 0.08 * smoothstep(200.0, 320.0, r);
	// jagged edge, like a shout in a comic
	float point = 1.0 - abs(fract(a / TAU * 16.0 + TIME * 0.15) * 2.0 - 1.0);
	float edge = (250.0 + 80.0 * point) * progress;
	if (r < edge) {
		colour = r > edge - 14.0 ? vec3(0.94, 0.72, 0.29) : vec3(0.08, 0.047, 0.04);
	}
	COLOR = vec4(colour, r < progress * 1400.0 ? 0.97 * COLOR.a : 0.0);
}
