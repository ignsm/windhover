#include <metal_stdlib>
using namespace metal;

struct Uniforms {
    float3x3 mapping;      // display pixel -> source texel (homogeneous)
    float2 textureSize;    // texels
    int samplingMode;      // 0 nearest, 1 bilinear, 2 sharp bilinear, 3 bicubic, 4 mipmapped
    int visible;
    float4 hudRect;        // x, y, width, height in display pixels; width 0 = hidden
    float sharpness;       // 0 = off
    float backdropOpacity; // 0 = black around the monitor, 1 = camera picture
    float monitorOpacity;  // 1 = solid; lower lets the camera picture show through the monitor
    float4 backdropMap;    // xy: share of the camera picture shown, zw: display size in pixels
};

struct VertexOut {
    float4 position [[position]];
};

vertex VertexOut fullscreenVertex(uint vertexID [[vertex_id]]) {
    float2 corners[3] = { float2(-1, -1), float2(3, -1), float2(-1, 3) };
    VertexOut out;
    out.position = float4(corners[vertexID], 0, 1);
    return out;
}

static float4 sampleBicubic(texture2d<float> source, sampler linearSampler, float2 texel, float2 size) {
    float2 base = floor(texel - 0.5) + 0.5;
    float2 f = texel - base;
    float2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f));
    float2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
    float2 w2 = f * (0.5 + f * (2.0 - 1.5 * f));
    float2 w3 = f * f * (-0.5 + 0.5 * f);
    float2 w12 = w1 + w2;
    float2 p0 = (base - 1.0) / size;
    float2 p3 = (base + 2.0) / size;
    float2 p12 = (base + w2 / w12) / size;

    float4 result = float4(0);
    result += source.sample(linearSampler, float2(p0.x, p0.y), level(0)) * w0.x * w0.y;
    result += source.sample(linearSampler, float2(p12.x, p0.y), level(0)) * w12.x * w0.y;
    result += source.sample(linearSampler, float2(p3.x, p0.y), level(0)) * w3.x * w0.y;
    result += source.sample(linearSampler, float2(p0.x, p12.y), level(0)) * w0.x * w12.y;
    result += source.sample(linearSampler, float2(p12.x, p12.y), level(0)) * w12.x * w12.y;
    result += source.sample(linearSampler, float2(p3.x, p12.y), level(0)) * w3.x * w12.y;
    result += source.sample(linearSampler, float2(p0.x, p3.y), level(0)) * w0.x * w3.y;
    result += source.sample(linearSampler, float2(p12.x, p3.y), level(0)) * w12.x * w3.y;
    result += source.sample(linearSampler, float2(p3.x, p3.y), level(0)) * w3.x * w3.y;
    return saturate(result);
}

// Nearest inside a texel, a one-pixel-wide linear ramp between texels.
static float4 sampleSharpBilinear(texture2d<float> source, sampler linearSampler,
                                  float2 texel, float2 size, float2 texelsPerPixel) {
    float2 scale = max(1.0 / max(texelsPerPixel, float2(1e-6)), float2(1.0));
    float2 base = floor(texel);
    float2 centred = fract(texel) - 0.5;
    float2 range = 0.5 - 0.5 / scale;
    float2 f = (centred - clamp(centred, -range, range)) * scale + 0.5;
    return source.sample(linearSampler, (base + f) / size, level(0));
}

// Contrast-adaptive sharpening on the display grid: boosts the centre against
// its four neighbours, less where contrast is already high, and never beyond
// the local range, so letters get crisper edges without halos.
static float3 sharpen(texture2d<float> source, sampler linearSampler, float3 centre, float2 texel, float2 size,
                      float2 ddx, float2 ddy, float amount) {
    float3 a = source.sample(linearSampler, (texel - ddy) / size, level(0)).rgb;
    float3 b = source.sample(linearSampler, (texel - ddx) / size, level(0)).rgb;
    float3 c = source.sample(linearSampler, (texel + ddx) / size, level(0)).rgb;
    float3 d = source.sample(linearSampler, (texel + ddy) / size, level(0)).rgb;
    float3 low = min(centre, min(min(a, b), min(c, d)));
    float3 high = max(centre, max(max(a, b), max(c, d)));
    float3 headroom = min(low, 1.0 - high) / max(high, float3(1e-4));
    float3 weight = -sqrt(saturate(headroom)) * mix(0.125, 0.2, amount) * amount * 1.6;
    float3 result = (centre + (a + b + c + d) * weight) / (1.0 + 4.0 * weight);
    return clamp(result, low, high);
}

// Box filter over the pixel footprint: an n x n grid of bilinear taps.
static float4 sampleArea(texture2d<float> source, sampler linearSampler, float2 texel, float2 size,
                         float2 ddx, float2 ddy, float shrink) {
    int n = clamp(int(ceil(shrink - 0.05)), 2, 8);
    float4 sum = float4(0);
    for (int j = 0; j < n; j++) {
        for (int i = 0; i < n; i++) {
            float2 offset = (float2(i, j) + 0.5) / float(n) - 0.5;
            sum += source.sample(linearSampler, (texel + offset.x * ddx + offset.y * ddy) / size, level(0));
        }
    }
    return sum / float(n * n);
}

fragment float4 monitorFragment(VertexOut in [[stage_in]],
                                constant Uniforms& u [[buffer(0)]],
                                texture2d<float> source [[texture(0)]],
                                texture2d<float> hud [[texture(1)]],
                                texture2d<float> backdrop [[texture(2)]],
                                sampler linearSampler [[sampler(0)]],
                                sampler mipSampler [[sampler(1)]]) {
    float2 pixel = in.position.xy;
    float3 h = u.mapping * float3(pixel, 1.0);
    float w = h.z > 0.0 ? h.z : 1.0;
    float2 texel = h.xy / w;
    float2 ddx = dfdx(texel);
    float2 ddy = dfdy(texel);
    float2 texelsPerPixel = max(abs(ddx), abs(ddy));

    float3 color = float3(0.0);
    float covered = 0.0;
    if (u.visible != 0 && h.z > 0.0) {
        float2 edge = min(texel, u.textureSize - texel) / max(texelsPerPixel, float2(1e-6));
        float coverage = saturate(min(edge.x, edge.y) + 0.5);
        if (coverage > 0.0) {
            float2 uv = texel / u.textureSize;
            float4 sampled;
            float shrink = max(texelsPerPixel.x, texelsPerPixel.y);
            // Minification: average the whole pixel footprint, whatever the chosen filter,
            // so a pushed-back monitor stays sharp without shimmer.
            int mode = (shrink > 1.05 && u.samplingMode != 0 && u.samplingMode != 4) ? 5 : u.samplingMode;
            switch (mode) {
            case 5:
                sampled = sampleArea(source, linearSampler, texel, u.textureSize, ddx, ddy, shrink);
                break;
            case 0: {
                float2 clamped = clamp(floor(texel), float2(0.0), u.textureSize - 1.0);
                sampled = source.read(uint2(clamped));
                break;
            }
            case 2:
                sampled = sampleSharpBilinear(source, linearSampler, texel, u.textureSize, texelsPerPixel);
                break;
            case 3:
                sampled = sampleBicubic(source, linearSampler, texel, u.textureSize);
                break;
            case 4:
                sampled = source.sample(mipSampler, uv, gradient2d(ddx / u.textureSize, ddy / u.textureSize));
                break;
            default:
                sampled = source.sample(linearSampler, uv, level(0));
                break;
            }
            if (u.sharpness > 0.0) {
                sampled.rgb = sharpen(source, linearSampler, sampled.rgb, texel, u.textureSize, ddx, ddy, u.sharpness);
            }
            covered = coverage * u.monitorOpacity;
            color = sampled.rgb * covered;
        }
    }
    if (u.backdropOpacity > 0.0 && covered < 1.0) {
        float2 uv = pixel / u.backdropMap.zw * u.backdropMap.xy + (1.0 - u.backdropMap.xy) * 0.5;
        color += backdrop.sample(linearSampler, uv, level(0)).rgb * (1.0 - covered) * u.backdropOpacity;
    }

    if (u.hudRect.z > 0.0) {
        float2 local = pixel - u.hudRect.xy;
        if (local.x >= 0.0 && local.y >= 0.0 && local.x < u.hudRect.z && local.y < u.hudRect.w) {
            float4 overlay = hud.read(uint2(local));
            color = color * (1.0 - overlay.a) + overlay.rgb;  // overlay is premultiplied
        }
    }
    return float4(color, 1.0);
}
