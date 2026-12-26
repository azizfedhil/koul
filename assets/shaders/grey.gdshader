shader_type canvas_item;
// Drains the colour from a player who is out.

void fragment() {
	COLOR.rgb = mix(COLOR.rgb, vec3(dot(COLOR.rgb, vec3(0.299, 0.587, 0.114))), 0.9);
}
