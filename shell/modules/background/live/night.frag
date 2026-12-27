#version 440
// The night skies: the picture itself, its stars twinkling and its dust breathing a little.
// Compiled by scripts/wallpaper-make.py live
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; float turn; float wide; float high; };
layout(binding = 1) uniform sampler2D source;
const float TAU = 6.283185;
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float light(vec3 c) { return dot(c, vec3(0.3, 0.59, 0.11)); }
void main() {
    vec2 uv = qt_TexCoord0, px = vec2(1.0 / (wide * high), 1.0 / high) * 4.0;
    vec3 c = texture(source, uv).rgb;
    float round = light(texture(source, uv + vec2(px.x, 0.0)).rgb + texture(source, uv - vec2(px.x, 0.0)).rgb
                      + texture(source, uv + vec2(0.0, px.y)).rgb + texture(source, uv - vec2(0.0, px.y)).rgb) / 4.0;
    float star = smoothstep(0.03, 0.16, light(c) - round) * step(uv.y, 0.93);
    vec2 cell = floor(vec2(uv.x * wide, uv.y) * 90.0);
    float own = hash(cell);
    // whole numbers of beats in a turn, so nothing jumps when it comes round
    c *= 1.0 + star * 0.55 * sin(TAU * (turn * floor(4.0 + own * 9.0) + hash(cell + 17.0)));
    float dust = sin(TAU * (uv.x * 0.9 + turn)) * sin(TAU * (uv.y * 0.7 - turn * 2.0) + 1.3);
    c *= 1.0 + 0.10 * dust * (1.0 - star) * smoothstep(0.95, 0.75, uv.y);
    c += (hash(floor(uv * vec2(wide, 1.0) * high)) - 0.5) * 0.008;
    fragColor = vec4(clamp(c, 0.0, 1.0), 1.0) * qt_Opacity;
}
