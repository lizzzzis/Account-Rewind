#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// All distances and sizes are in UI points. Pass the same origin to the
// spatial mask, the refraction on the result, and the light at the rim.
static float rbDistance(float2 d) {
    return length(d * float2(1.13, 1.0));
}
static float rbRadius(float t, float farthest) {
    float x = saturate((t - 0.025) / 0.57);
    return mix(-48.0, farthest + 126.0, x * (1.34 - 0.34*x));
}
static float rbFar(float2 size, float y) {
    return rbDistance(float2(0.5*size.x, max(y, size.y-y)));
}
static float rbBand(float s, float radius) {
    float x = s / radius;
    return exp(-x*x);
}
[[ stitchable ]] half4 rbReveal(float2 p, half4 color, float4 rect, float y, float t) {
    float2 d = p - rect.xy - float2(rect.z*0.5,y);
    float h = rbDistance(d) - rbRadius(t,rbFar(rect.zw,y));
    return color * half(1.0 - smoothstep(-34.0,34.0,h));
}

// Dim the previous rows slightly ahead of the crest. This prevents
// two rows with the same title from reading as a duplicate during a reveal.
[[ stitchable ]] half4 rbVeil(float2 p, half4 color, float4 rect, float y, float t) {
    float2 d = p - rect.xy - float2(rect.z*0.5,y);
    float h = rbDistance(d) - rbRadius(t,rbFar(rect.zw,y));
    float strength = smoothstep(0.01,0.085,t) * (1.0-smoothstep(0.50,0.61,t));
    return color * half(strength * (1.0 - smoothstep(-8.0,98.0,h)));
}

[[ stitchable ]] half4 rbLens(float2 p, SwiftUI::Layer layer, float4 rect,
                               float2 size, float localY, float y, float t) {
    float2 delta = p - rect.xy - float2(rect.z*0.5,localY);
    float dist = rbDistance(delta);
    float z = dist - rbRadius(t,rbFar(size,y));
    if (abs(z) > 102.0) return layer.sample(p);
    float2 normal = delta / max(1.0,dist);
    float crest = rbBand(z+4.0,38.0);
    float ripple = sin((z+14.0)/21.0) * rbBand(z+8.0,50.0);
    float2 q = p + normal*(13.0*ripple);
    float2 b = normal*(5.2*crest);
    float2 side = float2(-b.y,b.x)*0.63;
    half4 c = layer.sample(q)*0.24h;
    c += (layer.sample(q+b)+layer.sample(q-b))*0.16h;
    c += (layer.sample(q+side)+layer.sample(q-side))*0.13h;
    c += (layer.sample(q+b*1.8)+layer.sample(q-b*1.8))*0.09h;
    return c;
}

static float2 rbNoise(float2 p) {
    float3 q = fract(float3(p.x,p.y,p.x) * float3(0.1131,0.1039,0.0987));
    q += dot(q,q.yzx+31.83);
    return fract((q.xx+q.yz)*q.zy);
}

[[ stitchable ]] half4 rbLight(float2 p, half4 color, float4 rect, float y, float t) {
    float2 size = rect.zw;
    float2 uv = p-rect.xy;
    float2 delta = uv - float2(size.x*0.5,y);
    float dist = rbDistance(delta);
    float radius = rbRadius(t,rbFar(size,y));
    float z = dist-radius;
    float start = smoothstep(0.03,0.101,t);
    float lens = rbBand(z,36.0);
    float inner = rbBand(z+13.0,21.0);
    float veil = rbBand(z,67.0);
    float3 green = float3(0.37,0.87,0.09);
    float3 mint = float3(0.06,0.82,0.48);
    float hue = 0.50+0.5*sin(uv.y*0.018-uv.x*0.013 + t*2.7);
    float3 edgeColor = mix(green,mint,hue);
    float3 ice = float3(0.84,1.0,0.88);
    // Let the rim bloom as the crest touches each part of the display.
    float corner = min(54.0,size.x*0.14);
    float2 a = abs(uv-size*0.5)-size*0.5+corner;
    float edge = max(0.0,corner-length(max(a,0.0))-min(max(a.x,a.y),0.0));
    float after = (1.0-smoothstep(0.53,1.0,t))*(1.0-smoothstep(-18.0,28.0,z));
    float scatter = after * (0.24*exp(-edge/22.0) + 0.21*exp(-edge/4.0));
    scatter *= (0.75+0.25*cos(uv.y*0.026 + uv.x*0.033 - t*6.0));
    float3 rgb = edgeColor*(0.15*veil+0.20*lens+scatter) + ice*(0.385*inner);
    float alpha = 0.14*veil+0.21*lens+0.39*inner+scatter;
    // Tiny, deterministic flecks behind the front. No changing random seed.
    if (z < 12.0 && z > -285.0) {
        float2 grid = (uv - delta/max(dist,1.0)*t*28.0)/12.5;
        float2 n = rbNoise(floor(grid));
        float r = length((fract(grid)-0.16-n*0.68)*12.5);
        float speck = (1.0-smoothstep(0.12,0.42+n.x*0.64,r))
                    * rbBand(z+92.0,108.0) * (0.12+0.50*n.y);
        rgb += ice*speck;
        alpha += speck;
    }
    float strength = start * (1.0-smoothstep(0.96,1.0,t));
    return half4(half3(saturate(rgb)*strength), half(saturate(alpha)*strength))*color.a;
}
