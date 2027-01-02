	// The body of vertex() of the finished forms.
	own_paint = vertex_color_in(INSTANCE_CUSTOM.rgb);
	int part = int(abs(UV2.x) + 0.03);
	int thing = int(abs(UV2.y) + 0.03);
	// A spoke is less than a pixel a few meters away, and it breaks into points. Thus it becomes wider with the distance.
	if (min(UV2.x, UV2.y) < 0.0) {
		float away = length((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD);
		float more = min(away * HALF_PIXEL, MOST_HALF_SPOKE) - HALF_SPOKE;
		vec3 wide = normalize(cross(part_axis[part].xyz, VERTEX - part_at[part].xyz));
		VERTEX += wide * max(more, 0.0) * (UV2.x < 0.0 ? 1.0 : -1.0);
	}
	// A part can ride on another one: the front wheel on the fork.
	for (int i = 0; i < 2; i++) {
		if (part > 0) {
			float angle = turn_of(part_at[part].w, INSTANCE_CUSTOM.a, COLOR);
			mat3 turn = turn_around(part_axis[part].xyz, angle);
			VERTEX = part_at[part].xyz + turn * (VERTEX - part_at[part].xyz);
			NORMAL = turn * NORMAL;
			TANGENT = turn * TANGENT;
			BINORMAL = turn * BINORMAL;
			part = int(part_axis[part].w + 0.5);
		}
	}
	// The other roof has no size.
	if (thing > 0 && thing != int(COLOR.b + 0.5)) {
		VERTEX = vec3(0.0);
	}
