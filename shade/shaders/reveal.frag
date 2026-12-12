#version 440
// Reveal (UiReveal.qml): a soft light under the cursor inside a rounded rect, and the
// rect's border lit near the cursor. Premultiplied output; fillStrength / edgeStrength fade each in and out.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec2 mouse;
    float radius;
    float border;
    float reach;
    float fillStrength;
    float edgeStrength;
    vec4 glow;      // fill light at the cursor
    vec4 edge;      // border light at the cursor
};

float roundedBox(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
    vec2 px = qt_TexCoord0 * size;
    float d = roundedBox(px - size * 0.5, size * 0.5, radius);
    float inside = clamp(0.5 - d, 0.0, 1.0);
    float ring = inside * clamp(d + border + 0.5, 0.0, 1.0);
    float fall = 1.0 - smoothstep(0.0, reach, length(px - mouse));
    // colours arrive straight; the fill only on the hovered item, the outline on all near ones
    float g = glow.a * fall * inside * fillStrength, e = edge.a * fall * ring * edgeStrength;
    fragColor = vec4(glow.rgb * g + edge.rgb * e, g + e) * qt_Opacity;
}
