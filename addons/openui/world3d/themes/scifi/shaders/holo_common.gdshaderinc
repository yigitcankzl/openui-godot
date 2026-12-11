// Shared by holo.gdshader and holo_depth.gdshader: the uniforms that shape a projection
// (reveal line, glitch) and the vertex stage, so the depth pass and the lit pass of one
// figure cover exactly the same pixels.
uniform float reveal = 1.0;         // 0 = nothing, 1 = fully projected
uniform float reveal_bottom = 0.0;  // y range the reveal climbs through (object space, or world
uniform float reveal_top = 1.0;     // space with world_reveal: a rigged model's own axes vary)
uniform bool world_reveal = false;
uniform float glitch = 0.0;         // 0..1: slices, jitter, dropout

varying vec3 obj_pos;
varying vec3 world_pos;

float hash(float n) { return fract(sin(n) * 43758.5453123); }

void vertex() {
	obj_pos = VERTEX;
	if (glitch > 0.001) {
		float frame = floor(TIME * 24.0);
		if (world_reveal) {
			// slices in world height, sized by the figure, so a rigged model's armature scale
			// does not change how far a slice jumps
			float span = max(reveal_top - reveal_bottom, 0.01);
			vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
			float band = floor((w.y - reveal_bottom) / span * 14.0 + frame * 0.37);
			float pick = step(0.45, hash(band * 1.7 + frame));
			w.x += (hash(band + frame * 3.1) - 0.5) * 0.5 * span * glitch * pick;
			w.z += (hash(band * 2.3 + frame) - 0.5) * 0.05 * span * glitch * pick;
			VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
		} else {
			float band = floor(VERTEX.y * 14.0 + frame * 0.37);
			float pick = step(0.45, hash(band * 1.7 + frame));
			VERTEX.x += (hash(band + frame * 3.1) - 0.5) * 0.5 * glitch * pick;
			VERTEX.z += (hash(band * 2.3 + frame) - 0.5) * 0.05 * glitch * pick;
		}
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Height of this fragment through the reveal (0 at the feet, 1 at the top) and the cut line.
float reveal_height() {
	float y = world_reveal ? world_pos.y : obj_pos.y;
	return (y - reveal_bottom) / max(reveal_top - reveal_bottom, 0.001);
}

float reveal_cut() { return reveal * 1.08 - 0.04; }
