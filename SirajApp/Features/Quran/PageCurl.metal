#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static inline bool curlInSheet(float2 c, float sheetW, float pageH) {
    return c.x >= 0.0f && c.x <= sheetW && c.y >= 0.0f && c.y <= pageH;
}

static inline float curlOutside(float2 c, float sheetW, float pageH) {
    float2 e = max(float2(-c.x, -c.y), float2(c.x - sheetW, c.y - pageH));
    return length(max(e, float2(0.0f)));
}

static inline float curlInside(float2 c, float sheetW, float pageH, float2 axisN, float stretch) {
    float gu = sqrt(axisN.x * axisN.x * stretch * stretch + axisN.y * axisN.y);
    float gv = sqrt(axisN.y * axisN.y * stretch * stretch + axisN.x * axisN.x);
    return min(min(c.x, sheetW - c.x) / max(gu, 0.0001f), min(c.y, pageH - c.y) / max(gv, 0.0001f));
}

static inline float curlCover(float x) {
    return clamp(x + 0.5f, 0.0f, 1.0f);
}

static inline float curlEdgeLine(float x) {
    return 1.0f - smoothstep(0.0f, 1.4f, x);
}

static inline half4 curlSample(SwiftUI::Layer content, float2 pt, float2 pageSize) {
    float2 clamped = clamp(pt, float2(0.0f), max(pageSize - float2(0.5f), float2(0.0f)));
    return content.sample(clamped);
}

[[ stitchable ]] half4 pageCurl(
    float2 xy,
    SwiftUI::Layer content,
    float2 pageSize,
    float spineX,
    float sheetW,
    float2 axisN,
    float axisA,
    float radius,
    float role,
    float spread,
    float strength,
    float reach,
    float glow,
    half4 paper
) {
    const float PI = 3.14159265f;
    const float3 LIGHT = float3(1.0f, 0.985f, 0.95f);

    float2 q = float2(spineX - xy.x, xy.y);
    float d = dot(q, axisN) - axisA;
    float2 q0 = q - axisN * d;
    float rim = clamp(radius - d + 0.5f, 0.0f, 1.0f);

    float2 pB = q;
    float cB = 0.0f;
    float shadeB = 1.0f;
    float lightB = 0.0f;
    float2 pF = q;
    float cF = 0.0f;
    float shadeF = 1.0f;
    float lightF = 0.0f;
    bool frontFlat = true;
    float gap = 0.0f;

    if (d < 0.0f) {
        pB = q0 + axisN * (PI * radius - d);
        float inB = curlInside(pB, sheetW, pageSize.y, axisN, 1.0f);
        cB = curlCover(inB) * rim;
        shadeB = 0.92f + 0.08f * exp(d / (1.5f * radius + 10.0f));
        lightB = 0.16f * glow * curlEdgeLine(inB);
        cF = curlInSheet(q, sheetW, pageSize.y) ? 1.0f : 0.0f;
        gap = curlOutside(pB, sheetW, pageSize.y);
    } else {
        float f = radius > 0.001f ? clamp(d / radius, 0.0f, 1.0f) : 1.0f;
        float th = asin(f);
        float facing = sqrt(max(1.0f - f * f, 0.0f));
        float stretch = 1.0f / max(facing, 0.2f);
        pB = q0 + axisN * (radius * (PI - th));
        float inB = curlInside(pB, sheetW, pageSize.y, axisN, stretch);
        cB = curlCover(inB) * rim;
        shadeB = 0.74f + 0.26f * facing;
        float sheen = exp(-((f - 0.5f) * (f - 0.5f)) / 0.035f);
        lightB = (0.05f + 0.13f * glow) * sheen
            + 0.08f * glow * smoothstep(0.82f, 1.0f, f)
            + 0.16f * glow * curlEdgeLine(inB);
        pF = q0 + axisN * (radius * th);
        float inF = curlInside(pF, sheetW, pageSize.y, axisN, stretch);
        cF = curlCover(inF) * rim;
        shadeF = 0.64f + 0.36f * facing;
        lightF = 0.16f * glow * curlEdgeLine(inF);
        frontFlat = false;
        gap = max(d - radius, 0.0f) + curlOutside(pB, sheetW, pageSize.y);
    }

    shadeB = mix(1.0f, shadeB, strength);
    shadeF = mix(1.0f, shadeF, strength);
    lightB *= strength;
    lightF *= strength;

    float shadow = strength * (0.30f * exp(-gap / (0.22f * reach + 1.0f))
        + 0.16f * (1.0f - smoothstep(0.0f, 2.0f * reach, gap)));

    float wB = cB;
    float wF = (1.0f - cB) * cF;
    float wU = (1.0f - cB) * (1.0f - cF);
    bool single = spread < 0.5f;
    bool underOnTop = !single && q.x < 0.0f;
    float top = (single ? wB : 0.0f) + wF + (underOnTop ? wU : 0.0f);

    float4 sum = float4(0.0f);
    if (role < 0.5f) {
        if (single && wB > 0.0f) {
            half4 c = curlSample(content, float2(spineX - pB.x, pB.y), pageSize);
            float3 b = mix(float3(paper.rgb), float3(c.rgb), 0.16f) * shadeB + LIGHT * lightB;
            sum += wB * float4(min(b, float3(1.0f)), 1.0f);
        }
        if (wF > 0.0f) {
            half4 c = curlSample(content, float2(spineX - pF.x, pF.y), pageSize);
            float a = float(c.a);
            float k = frontFlat ? shadeF * (1.0f - shadow) : shadeF;
            sum += wF * float4(min(float3(c.rgb) * k + LIGHT * lightF * a, float3(a)), a);
        }
        if (underOnTop && wU > 0.0f) {
            half4 c = curlSample(content, xy, pageSize);
            sum += wU * float4(float3(c.rgb) * (1.0f - shadow), float(c.a));
        }
        return half4(sum);
    }

    float rest = 1.0f - top;
    if (rest < 0.002f) {
        return half4(0.0h);
    }
    if (!single && wB > 0.0f) {
        half4 c = curlSample(content, float2(spineX + pB.x, pB.y), pageSize);
        float a = float(c.a);
        sum += wB * float4(min(float3(c.rgb) * shadeB + LIGHT * lightB * a, float3(a)), a);
    }
    if (!underOnTop && wU > 0.0f) {
        half4 c = curlSample(content, xy, pageSize);
        sum += wU * float4(float3(c.rgb) * (1.0f - shadow), float(c.a));
    }
    return half4(sum / rest);
}
