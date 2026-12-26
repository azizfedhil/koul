shader_type canvas_item;
// A soft glow round the silhouette of a player who can be targeted.
uniform vec4 glow : source_color = vec4(1.0, 0.42, 0.28, 1.0);
uniform float width = 2.0; // art pixels

varying vec4 tint;

void vertex() {
	tint = COLOR;
	vec2 out_from_centre = (UV * 2.0 - 1.0) * width;
	VERTEX += out_from_centre; // room for the glow outside the picture
	UV += out_from_centre * TEXTURE_PIXEL_SIZE;
}

float inside(vec2 at) {
	return step(0.0, at.x) * step(at.x, 1.0) * step(0.0, at.y) * step(at.y, 1.0);
}

void fragment() {
	vec4 base = texture(TEXTURE, UV) * tint;
	base.a *= inside(UV);
	float near = 0.0;
	for (int i = 0; i < 8; i++) {
		float angle = float(i) * TAU / 8.0;
		vec2 dir = vec2(cos(angle), sin(angle)) * TEXTURE_PIXEL_SIZE * width;
		near = max(near, texture(TEXTURE, UV + dir * 0.5).a * inside(UV + dir * 0.5));
		near = max(near, texture(TEXTURE, UV + dir).a * inside(UV + dir) * 0.55);
	}
	float breath = 0.85 + 0.15 * sin(TIME * 3.0);
	COLOR = vec4(mix(glow.rgb, base.rgb, base.a), max(base.a, near * breath));
}
