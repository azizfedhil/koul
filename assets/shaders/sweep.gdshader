shader_type canvas_item;
// One band of light across a card as it is revealed.
uniform float progress = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 0.85, 0.45, 1.0);

void fragment() {
	float band = UV.x * 0.7 + UV.y * 0.3;
	float at = mix(-0.25, 1.25, progress);
	COLOR = vec4(tint.rgb, 0.65 * (1.0 - smoothstep(0.0, 0.2, abs(band - at))));
}
