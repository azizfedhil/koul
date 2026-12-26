shader_type canvas_item;
// Leans a whole card toward the pointer. Every part of the card shares this material,
// so it works in table coordinates around the card's centre.
uniform vec2 centre;
uniform vec2 tilt; // -1 to 1 each way

void vertex() {
	if (tilt != vec2(0.0)) {
		vec2 world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
		vec2 from_centre = world - centre;
		world = centre + from_centre / (1.0 + dot(from_centre, tilt) * 0.0009);
		VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 0.0, 1.0)).xy;
	}
}
