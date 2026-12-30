shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
varying float blade_height;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	blade_height = VERTEX.y;
	// Anchor the original sprays at their roots and let the tips catch the wind.
	float breeze = sin(dot(root.xz, vec2(0.48, 0.32)) + TIME * 1.7);
	VERTEX.x += breeze * blade_height * blade_height * 0.092;
	// Lower distant plants into the turf before the tile is culled.
	VERTEX.y *= 1.0 - smoothstep(46.0, 76.0, distance(CAMERA_POSITION_WORLD, root));
	NORMAL = normalize(vec3(NORMAL.x * 0.16, 1.0, NORMAL.z * 0.16));
}

void fragment() {
	// Light both sides of a grass card like the same upward-facing clump.
	if (dot(NORMAL, VIEW_MATRIX[1].xyz) < 0.0) NORMAL = -NORMAL;
	vec4 sample_color = texture(atlas, UV);
	vec3 blade = sample_color.rgb * COLOR.rgb;
	float lift = smoothstep(0.0, 0.37, blade_height);
	ALBEDO = blade * mix(vec3(0.49, 0.61, 0.51), vec3(0.91, 0.97, 0.92), lift);
	ALPHA = sample_color.a;
	ALPHA_SCISSOR_THRESHOLD = 0.22;
	ROUGHNESS = 0.94;
}
