shader_type canvas_item;
// The arched doorway the characters of a game mode stand in. Lit when the mode is chosen.
uniform vec2 box = vec2(192.0, 200.0);
uniform vec4 tint : source_color = vec4(0.22, 0.53, 0.35, 1.0);
uniform float lit = 0.0;

void fragment() {
	float alpha = COLOR.a;
	vec2 p = floor(UV * box / 3.0) * 3.0 + 1.5;
	float r = box.x * 0.5;
	vec2 c = p - vec2(r);
	float d = (c.y < 0.0 ? length(c) : abs(c.x)) - r; // below zero inside the arch
	vec3 colour = mix(tint.rgb * 0.3, tint.rgb * 0.8, UV.y);
	// slow rays of light from behind the characters
	vec2 s = p - vec2(r, box.y * 0.7);
	float ray = step(0.0, sin(atan(s.y, s.x) * 14.0 + TIME * 0.6));
	colour += vec3(1.0, 0.85, 0.5) * ray * 0.14 * lit * (1.0 - smoothstep(30.0, 160.0, length(s)));
	colour += vec3(1.0, 0.8, 0.45) * 0.25 * lit * (1.0 - smoothstep(0.0, 100.0, length(s)));
	if (d > -4.0 || p.y > box.y - 4.0) {
		colour = mix(vec3(0.48, 0.33, 0.23), vec3(0.94, 0.72, 0.29), lit);
	}
	COLOR = vec4(colour, d > 0.0 ? 0.0 : alpha);
}
