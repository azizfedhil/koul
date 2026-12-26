shader_type canvas_item;
// Tiles behind the menus: eight-pointed stars in the colour of the chosen mode, drifting slowly.
uniform vec4 tint : source_color = vec4(0.22, 0.53, 0.35, 1.0);

varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float alpha = COLOR.a;
	vec2 p = floor((at + TIME * vec2(5.0, 2.5)) / 3.0) * 3.0;
	vec2 cell = abs(mod(p, 72.0) - 36.0);
	// a square and the same square turned 45 degrees make the star
	float d = min(max(cell.x, cell.y), (cell.x + cell.y) * 0.7071) - 23.0;
	vec3 base = mix(vec3(0.047, 0.035, 0.04), tint.rgb, 0.1);
	vec3 colour = base;
	if (abs(d) < 2.0) {
		colour = mix(base, tint.rgb, 0.3);
	} else if (d < 0.0) {
		colour = mix(base, tint.rgb, 0.08);
	}
	vec2 corner = vec2(36.0) - cell;
	if (corner.x + corner.y < 10.0) {
		colour = mix(base, vec3(0.94, 0.72, 0.29), 0.22);
	}
	colour *= 1.0 - 0.6 * smoothstep(0.15, 0.85, length(UV - 0.5));
	COLOR = vec4(colour, alpha);
}
