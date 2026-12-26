shader_type canvas_item;
render_mode unshaded;

uniform sampler2D sand : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D river : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D earth : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D water_mask : repeat_disable, filter_linear;
uniform vec2 map_origin;
uniform float tile_size;
uniform float flow_time;
varying vec2 world;
varying flat int code;

void vertex() {
	world = VERTEX;
	code = int(round(COLOR.a * 255.0)) - 64;
}

vec3 landscape(vec2 p) {
	vec3 ground = texture(sand, p / 640.0).rgb;
	vec2 ripple = vec2(sin(p.y * 0.067 + p.x * 0.024), cos(p.x * 0.081 - p.y * 0.03));
	vec2 cell = (p - map_origin + ripple * 3.2 + 1.4 * sin(p.yx * 0.22)) / tile_size;
	float depth = texture(water_mask, cell / vec2(textureSize(water_mask, 0))).r;
	if (cell.x < 0.0) { depth = 1.0; }
	if (depth < 0.28) { return ground; }
	vec2 drift = vec2(sin(flow_time * 0.6 + p.y * 0.045), cos(flow_time * 0.52 + p.x * 0.048));
	vec2 current = p + drift * 1.7 + vec2(0.0, flow_time * 3.0);
	vec3 water = texture(river, current / 500.0).rgb;
	vec3 glints = texture(river, vec2(-p.x, p.y + flow_time * 1.6) / 313.0).rgb;
	water = mix(water, glints, 0.39 + 0.2 * sin(p.x * 0.012 + p.y * 0.021));
	float shore = depth + 0.014 * drift.y;
	vec3 wet = texture(earth, p / 185.0).rgb;
	ground = mix(ground, wet, 0.68 * smoothstep(0.28, 0.49, depth));
	vec3 shallows = mix(vec3(0.21, 0.54, 0.41), wet, 0.33) + water * 0.53;
	water = mix(shallows, water, smoothstep(0.48, 0.96, shore));
	water += vec3(0.21, 0.19, 0.14) * (1.0 - smoothstep(0.49, 0.53, shore));
	return mix(ground, water, smoothstep(0.47, 0.51, shore));
}

void fragment() {
	if (code == 191) {
		COLOR = vec4(landscape(world), 1.0);
	} else {
		int tier = code >> 4;
		vec2 q = (UV - 0.5) * tile_size;
		// Distance to the nearest connected half-road, including dead ends.
		float d = length(q);
		if ((code & (q.y < 0.0 ? 1 : 4)) != 0) { d = min(d, abs(q.x)); }
		if ((code & (q.x < 0.0 ? 8 : 2)) != 0) { d = min(d, abs(q.y)); }
		float period = tier == 0 ? 220.0 : (tier == 1 ? 128.0 : 112.0);
		vec3 rock = texture(TEXTURE, world / period).rgb;
		float edge = 20.5 + float(tier) - d;
		if (tier == 0) {
			edge += (rock.r - 0.6) * 22.0 + 1.2 * sin(dot(world, vec2(0.33, 0.15)));
			rock = mix(rock, vec3(0.92, 0.71, 0.46), 0.34);
			rock *= 1.0 - 0.09 * (1.0 - smoothstep(0.0, 3.0, abs(d - 9.0)));
			COLOR = vec4(rock, smoothstep(-2.8, 3.4, edge));
		} else {
			vec3 trim = tier == 1 ? rock * 0.74 : vec3(0.09, 0.42, 0.46) * rock.r;
			trim = mix(trim, tier == 1 ? rock : vec3(0.91, 0.66, 0.24), smoothstep(2.0, 3.0, edge));
			rock = mix(trim, rock, smoothstep(3.2, 4.4, edge));
			rock *= 0.6 + 0.4 * smoothstep(0.0, 1.6, edge);
			COLOR = vec4(rock, smoothstep(-1.0, 0.7, edge));
		}
	}
}
