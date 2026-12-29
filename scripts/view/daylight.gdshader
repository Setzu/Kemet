shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_nearest;
uniform float night;
uniform float gold;
uniform bool evening;
uniform sampler2D clouds : repeat_enable, filter_linear;
uniform vec2 origin;
uniform vec2 span;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 base = texture(scene, uv).rgb;
	float luma = dot(base, vec3(0.25, 0.62, 0.13));
	float sun = evening ? uv.x : 1.0 - uv.x;
	vec3 amber = evening ? vec3(1.12, 0.69, 0.59) : vec3(1.08, 0.84, 0.78);
	vec3 day = base * mix(vec3(1.0), amber, gold);
	day += gold * sun * sun * vec3(0.10, 0.045, 0.025);
	// Remap warm sand into moonlit slate while retaining fine relief and turquoise water.
	vec3 moon = base * vec3(0.11, 0.24, 0.45) + luma * vec3(0.115, 0.18, 0.33);
	moon += vec3(0.012, 0.025, 0.075);
	float edge = smoothstep(0.08, 0.5, dot(uv - 0.5, uv - 0.5));
	vec2 world = (origin + uv * span) / vec2(1550.0, 950.0);
	float sky = smoothstep(0.24, 0.78, texture(clouds, world).r);
	moon *= 0.81 + 0.20 * sky - edge * 0.16;
	moon += vec3(0.022, 0.006, 0.054) * (1.0 - sky);
	moon += vec3(0.025, 0.045, 0.06) * smoothstep(0.74, 1.0, luma) * sky;
	moon += vec3(0.09, 0.045, 0.095) * gold;
	COLOR = vec4(mix(day, moon, night), 1.0);
}
