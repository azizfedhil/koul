shader_type canvas_item;
// A short ripple when a shout slams onto the table.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float progress = 0.0;
uniform vec2 centre = vec2(0.5, 0.53);

void fragment() {
	vec2 d = SCREEN_UV - centre;
	d.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x; // a round ring on any screen shape
	float r = length(d);
	float band = 1.0 - smoothstep(0.0, 0.07, abs(r - progress * 0.7));
	vec2 dir = d / max(r, 0.001);
	dir.x *= SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y;
	vec2 push = dir * band * 0.015 * (1.0 - progress);
	COLOR = vec4(texture(screen_texture, SCREEN_UV - push).rgb, 1.0);
}
