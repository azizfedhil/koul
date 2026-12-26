shader_type canvas_item;
// Now and then a band of light runs across gold.
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float band = mod(at.x + at.y * 0.6 - TIME * 320.0, 1100.0);
	float shine = 1.0 - smoothstep(0.0, 24.0, abs(band - 24.0));
	COLOR.rgb = mix(COLOR.rgb, vec3(1.0, 0.98, 0.85), shine * 0.85);
}
