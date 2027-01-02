// The parts of a finished model that move (plan 0040, R3): tools/finish/finish.py and FinishedModel.
//
// UV2.x has the number of the part of a point, and UV2.y the number of its thing when it does not always show (the two
// roofs of a xích lô). In the low form the metal and the roughness of the surface are after the point of these numbers.
// A spoke is a strip: UV2.x is below 0 on one side of it, and UV2.y on the other side.
// INSTANCE_CUSTOM.rgb is the paint, and INSTANCE_CUSTOM.a has how far the wheels turned (WideModel.TURNS turns are 1).
// COLOR of a copy: 1 + the turn of the front wheel, 1 + the turn of the stand (radians), and the number of the thing that shows.

// The place of each part and its kind (1: a wheel, 2: the crank, 3: the fork, 4: the stand).
uniform vec4 part_at[8];
// The line that it turns around, and the number of the part that carries it.
uniform vec4 part_axis[8];

const float TURNS = 5.0;
const float GEAR = 2.5;
// The half of a pixel at 1 m (720 lines and the field of view of the game, as street_wire.gdshader), and the half width of a
// spoke (m): its real one, and the most that it gets.
const float HALF_PIXEL = 0.0011;
const float HALF_SPOKE = 0.0015;
const float MOST_HALF_SPOKE = 0.0045;

varying vec3 own_paint;

mat3 turn_around(vec3 axis, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	vec3 a = axis * (1.0 - c);
	return mat3(a.x * axis + vec3(c, axis.z * s, -axis.y * s), a.y * axis + vec3(-axis.z * s, c, axis.x * s), a.z * axis + vec3(axis.y * s, -axis.x * s, c));
}

float turn_of(float kind, float wheels, vec4 copy) {
	if (kind < 1.5) {
		return wheels * TURNS * TAU;
	}
	if (kind < 2.5) {
		return wheels * TURNS * TAU / GEAR;
	}
	return (kind < 3.5 ? copy.r : copy.g) - 1.0;
}
