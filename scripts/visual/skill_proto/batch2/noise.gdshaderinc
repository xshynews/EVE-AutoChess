// Scalar lattice noise for deterministic, clock-driven material sampling.
float hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx)*vec3(.1031,.11369,.13787));
	q += dot(q,q.yzx+19.19);
	return fract((q.x+q.y)*q.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 u = fract(p);
	u = u*u*(3.-2.*u);
	return mix(mix(hash2(i),hash2(i+vec2(1,0)),u.x),
		mix(hash2(i+vec2(0,1)),hash2(i+1.),u.x),u.y);
}

float fbm(vec2 p) {
	mat2 m = mat2(vec2(1.66,1.26),vec2(-1.26,1.66));
	float n = .53*noise2(p);
	p = m*p+3.81;
	n += .27*noise2(p);
	p = m*p+2.56;
	n += .135*noise2(p);
	return n+.065*noise2(m*p);
}
