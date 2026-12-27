// A trial (plan 0039): the relief of a surface from its height, with no picture and no
// tangents: the height changes from one pixel to the next, and the normal follows it.
// "place" is VERTEX in fragment() (view space, m), "height" is in m.
vec3 relief(vec3 place, vec3 normal, float height) {
	vec3 px = dFdx(place);
	vec3 py = dFdy(place);
	vec3 r1 = cross(py, normal);
	vec3 r2 = cross(normal, px);
	float det = dot(px, r1);
	vec3 gradient = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	return normalize(abs(det) * normal - gradient);
}
