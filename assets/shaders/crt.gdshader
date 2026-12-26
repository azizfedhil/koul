shader_type canvas_item;
// A quiet CRT look: soft scanlines, a faint vignette and a hint of colour fringe
// near the corners. Nothing moves or flickers, and the picture is not bent, so
// taps land exactly where things are drawn.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float scanline_strength : hint_range(0.0, 0.4) = 0.12;
uniform float vignette_strength : hint_range(0.0, 0.6) = 0.18;
uniform float fringe_pixels : hint_range(0.0, 3.0) = 1.0;

void fragment() {
	vec2 from_center = SCREEN_UV - 0.5;
	float edge = dot(from_center, from_center) * 2.0; // 0 in the middle, 1 in the corners
	// the middle stays sharp; red and blue only drift apart toward the corners
	vec2 shift = from_center * edge * fringe_pixels * 2.0 * SCREEN_PIXEL_SIZE;
	vec3 colour = vec3(
		texture(screen_texture, SCREEN_UV + shift).r,
		texture(screen_texture, SCREEN_UV).g,
		texture(screen_texture, SCREEN_UV - shift).b);

	// one scanline per game pixel row, and never finer than two screen pixels
	float period = max(2.0, floor(1.0 / (SCREEN_PIXEL_SIZE.y * 540.0) + 0.5));
	float wave = cos(TAU * floor(FRAGCOORD.y) / period);
	// brightens as much as it darkens, so the game does not look dimmer
	colour *= 1.0 + wave * scanline_strength * 0.5;
	colour *= 1.0 - vignette_strength * smoothstep(0.2, 1.0, edge);
	COLOR = vec4(colour, 1.0);
}
