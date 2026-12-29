shader_type canvas_item;
render_mode unshaded;

uniform float seconds;
varying float phase;
varying float opacity;

void vertex() {
	phase = COLOR.r * TAU;
	opacity = COLOR.a;
}

void fragment() {
	// Local coordinates within each painted region. Keep the rim and fuel stationary.
	vec2 pixel = UV * 1254.0;
	bool left = pixel.x < 627.0;
	bool top = pixel.y < 568.0;
	vec4 rect;
	float base;
	if (top) {
		rect = left ? vec4(116.,14.,410.,535.) : vec4(720.,0.,410.,565.);
		base = left ? 0.54 : 0.42;
	} else {
		rect = left ? vec4(190.,596.,260.,624.) : vec4(681.,570.,470.,660.);
		base = left ? 0.49 : 0.35;
	}
	vec2 p = (pixel - rect.xy) / rect.zw;
	float h = 1.0 - smoothstep(0.0, base, p.y);
	float wave = seconds * 7.0 + phase + p.y * 10.0;
	float flutter = sin(seconds * 12.3 + phase * 3.0 + p.x * 9.0 + p.y * 15.0);
	p.x += h * (0.075 * sin(wave) + 0.036 * flutter);
	p.y -= h * (0.046 + 0.024 * sin(wave * 2.0) + 0.022 * flutter);
	vec2 uv = (rect.xy + clamp(p, vec2(0.002), vec2(0.998)) * rect.zw) / 1254.0;
	vec4 fire = textureGrad(TEXTURE, uv, dFdx(UV), dFdy(UV));
	fire.rgb *= 1.0 + h * 0.12 * flutter;
	fire.a *= opacity * smoothstep(-0.005, 0.015, p.y);
	COLOR = fire;
}
