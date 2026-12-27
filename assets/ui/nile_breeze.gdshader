shader_type canvas_item;
render_mode unshaded;

// Positions in the 1672 x 941 artwork, independent of the window crop.
float oval(vec2 point, vec2 center, vec2 radius) {
	vec2 d = (point - center) / radius;
	return 1.0 - smoothstep(0.35, 1.0, dot(d, d));
}

// A puff expands, drifts to the left, then disperses above the roofs.
float puff(vec2 p, float age) {
	float h = age * 78.0;
	vec2 center = vec2(-h * 0.23 + sin(h * 0.13 + TIME) * age * 6.0, -h);
	return oval(p, center, vec2(5.0, 8.0) + age * 13.0)
		* smoothstep(0.0, 0.18, age) * (1.0 - age);
}

void fragment() {
	vec2 p = UV * vec2(1672.0, 941.0);
	vec3 base = texture(TEXTURE, UV).rgb;
	vec3 col = base;
	float t = TIME;

	// Intersect the channel and the colour of the water to protect boats and quays.
	if (p.y > 112.0 && p.x > 240.0 && p.x < 1300.0) {
		float near_bank = smoothstep(112.0, 795.0, p.y);
		float wet = smoothstep(0.025, 0.18, min(base.g, base.b) - base.r)
			* smoothstep(112.0, 185.0, p.y) * smoothstep(0.10, 0.32, base.g);
		float left = max(263.0, 645.0 - 0.57 * (p.y - 155.0));
		float right = 1010.0 + 0.67 * max(0.0, p.y - 600.0);
		wet *= smoothstep(left - 40.0, left + 40.0, p.x) * (1.0 - smoothstep(right, right + 60.0, p.x));
		wet = max(wet, oval(p, vec2(891.0, 163.0), vec2(58.0, 47.0)));
		// Two wave trains and a travelling, broken specular highlight.
		float wave = sin(p.y * 0.61 + t * 1.55 + 1.8 * sin(p.x * 0.037 - t * 0.48));
		float cross_wave = sin(p.y * 0.97 - t * 1.2 + sin(p.x * 0.095 + t * 0.6));
		float glint = smoothstep(1.48, 1.99, wave + cross_wave);
		col += wet * (vec3(0.018, 0.032, 0.035) * wave + vec3(1.0, 0.90, 0.60) * glint * (0.18 - near_bank * 0.075));
	}

	// Wind bends the tips more than the crown. The two banks move out of phase.
	if (p.x < 530.0 || p.x > 1010.0) {
		float far = oval(p, vec2(206.0, 272.0), vec2(44.0, 35.0))
			+ oval(p, vec2(83.0, 284.0), vec2(61.0, 37.0))
			+ oval(p, vec2(1121.0, 493.0), vec2(52.0, 46.0))
			+ oval(p, vec2(1546.0, 391.0), vec2(59.0, 37.0));
		float front = oval(p, vec2(80.0, 852.0), vec2(219.0, 144.0))
			+ oval(p, vec2(1614.0, 836.0), vec2(281.0, 147.0));
		float wind = sin(t * 1.12 + p.x * 0.012) + 0.34 * sin(t * 2.45 + p.y * 0.035);
		float flex = (front * 2.4 + far * 1.2) * wind;
		vec2 bend = vec2(flex, flex * 0.36 * sin(p.x * 0.022));
		col += texture(TEXTURE, UV + bend * TEXTURE_PIXEL_SIZE).rgb - base;
	}

	if (p.x < 240.0 && p.y < 222.0) {
		float smoke = 0.0;
		for (int i = 0; i < 6; i++) {
			float phase = float(i) / 6.0;
			smoke += puff(p - vec2(64.0, 216.0), fract(t * 0.18 + phase));
			smoke += puff(p - vec2(209.0, 125.0), fract(t * 0.15 + phase));
		}
		col = mix(col, vec3(1.0, 0.93, 0.82), smoke * 0.29);
	}
	COLOR = vec4(col, 1.0);
}
