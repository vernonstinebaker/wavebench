#include <metal_stdlib>
using namespace metal;

struct WaveStepUniforms {
    uint width;
    uint height;
    float courantSquared;
    float globalAirDamping;
    float pulseX;
    float pulseY;
    float pulseAmplitude;
    float pulseSigma;
};

struct WaveRenderUniforms {
    uint width;
    uint height;
    uint visualMode;     // 0=Schlieren, 1=Interference, 2=Energy SPL, 3=Blueprint
    uint isLightMode;    // 0=Anechoic Slate (dark), 1=Drafting Vellum (light)
    float exposure;
    float gridMetersWidth;
    float gridMetersHeight;
    float timeSeconds;
    float2 sourceUV;
    float2 leftMicUV;
    float2 rightMicUV;
    float2 micCenterUV;
};

// Material reflection gains matching AcousticMaterial.swift
static inline float reflectionGain(uint mat) {
    switch (mat) {
        case 1: return 0.992f; // Concrete
        case 2: return 0.978f; // Glass
        case 3: return 0.935f; // Timber
        case 4: return 0.56f;  // Acoustic Foam
        case 5: return 0.32f;  // Velvet Drape
        default: return 1.0f;  // Air
    }
}

static inline bool isReflectiveWall(uint mat) {
    return (mat == 1 || mat == 2 || mat == 3);
}

// Compute shader advancing the 2D FDTD wave field by one CFL-stable timestep.
kernel void wave_step_kernel(
    texture2d<float, access::read> prevTex [[texture(0)]],
    texture2d<float, access::read> currTex [[texture(1)]],
    texture2d<float, access::write> nextTex [[texture(2)]],
    texture2d<uint, access::read> materialTex [[texture(3)]],
    texture2d<float, access::read> dampingTex [[texture(4)]],
    texture2d<float, access::read_write> energyTex [[texture(5)]],
    constant WaveStepUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= u.width || gid.y >= u.height) return;

    if (gid.x == 0 || gid.y == 0 || gid.x == u.width - 1 || gid.y == u.height - 1) {
        // 1st-order Mur Absorbing Boundary Condition along open perimeter
        uint ix = clamp(gid.x, 1u, u.width - 2u);
        uint iy = clamp(gid.y, 1u, u.height - 2u);
        uint2 inner = uint2(ix, iy);
        float c = sqrt(u.courantSquared);
        float coeff = (c - 1.0f) / (c + 1.0f);
        float pEdgePrev = currTex.read(gid).r;
        float pInPrev = currTex.read(inner).r;
        float pInNext = currTex.read(inner).r; // single-pass approximation smoothly exits outgoing waves
        float pMur = clamp(pInPrev + coeff * (pInNext - pEdgePrev), -6.0f, 6.0f);
        nextTex.write(float4(pMur * 0.90f, 0.0f, 0.0f, 1.0f), gid);
        return;
    }

    uint mat = materialTex.read(gid).r;
    if (isReflectiveWall(mat)) {
        nextTex.write(float4(0.0f), gid);
        return;
    }

    float pC = currTex.read(gid).r;
    float pPrev = prevTex.read(gid).r;

    uint2 offsets[4] = {
        uint2(gid.x - 1, gid.y),
        uint2(gid.x + 1, gid.y),
        uint2(gid.x, gid.y - 1),
        uint2(gid.x, gid.y + 1)
    };

    float lap = 0.0f;
    float edgeGain = 1.0f;
    for (int i = 0; i < 4; ++i) {
        uint nMat = materialTex.read(offsets[i]).r;
        if (isReflectiveWall(nMat)) {
            float g = reflectionGain(nMat);
            lap += pC * g;
            edgeGain *= g;
        } else {
            lap += currTex.read(offsets[i]).r;
        }
    }
    lap -= 4.0f * pC;

    float sigma = dampingTex.read(gid).r;
    float pNext = ((2.0f * pC - pPrev * (1.0f - sigma) + u.courantSquared * lap) / (1.0f + sigma)) * u.globalAirDamping;
    if (edgeGain < 1.0f) {
        pNext *= sqrt(edgeGain);
    }

    // Optional live Ricker / Gaussian pulse injection on GPU
    if (fabs(u.pulseAmplitude) > 1e-6f) {
        float dx = float(gid.x) - u.pulseX;
        float dy = float(gid.y) - u.pulseY;
        float s2 = 2.0f * u.pulseSigma * u.pulseSigma;
        float g = exp(-(dx * dx + dy * dy) / max(0.5f, s2));
        pNext += u.pulseAmplitude * g;
    }

    pNext = clamp(pNext, -6.0f, 6.0f);
    if (!isfinite(pNext)) pNext = 0.0f;

    nextTex.write(float4(pNext, 0.0f, 0.0f, 1.0f), gid);

    float prevE = energyTex.read(gid).r;
    float nextE = max(prevE * 0.9992f, 0.0f) + pNext * pNext * 0.25f;
    energyTex.write(float4(min(nextE, 64.0f), 0.0f, 0.0f, 1.0f), gid);
}

kernel void wave_clear_kernel(
    texture2d<float, access::write> texA [[texture(0)]],
    texture2d<float, access::write> texB [[texture(1)]],
    texture2d<float, access::write> energyTex [[texture(2)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= texA.get_width() || gid.y >= texA.get_height()) return;
    texA.write(float4(0.0f), gid);
    texB.write(float4(0.0f), gid);
    energyTex.write(float4(0.0f), gid);
}

struct VertexOut {
    float4 position [[position]];
    float2 uv;
};

vertex VertexOut wave_fullscreen_vertex(uint vid [[vertex_id]]) {
    float2 pos[4] = {
        float2(-1.0f, -1.0f),
        float2( 1.0f, -1.0f),
        float2(-1.0f,  1.0f),
        float2( 1.0f,  1.0f)
    };
    float2 uv[4] = {
        float2(0.0f, 1.0f),
        float2(1.0f, 1.0f),
        float2(0.0f, 0.0f),
        float2(1.0f, 0.0f)
    };
    VertexOut out;
    out.position = float4(pos[vid], 0.0f, 1.0f);
    out.uv = uv[vid];
    return out;
}

static inline float3 heatmapInferno(float t) {
    t = clamp(t, 0.0f, 1.0f);
    const float3 c0 = float3(0.04, 0.05, 0.09);
    const float3 c1 = float3(0.24, 0.14, 0.44);
    const float3 c2 = float3(0.72, 0.24, 0.28);
    const float3 c3 = float3(0.96, 0.62, 0.22);
    const float3 c4 = float3(0.99, 0.92, 0.68);
    if (t < 0.25f) return mix(c0, c1, t / 0.25f);
    if (t < 0.50f) return mix(c1, c2, (t - 0.25f) / 0.25f);
    if (t < 0.75f) return mix(c2, c3, (t - 0.50f) / 0.25f);
    return mix(c3, c4, (t - 0.75f) / 0.25f);
}

static inline float hash21(float2 p) {
    p = fract(p * float2(123.34f, 456.21f));
    p += dot(p, p + 45.32f);
    return fract(p.x * p.y);
}

fragment float4 wave_render_fragment(
    VertexOut in [[stage_in]],
    texture2d<float, access::sample> pressureTex [[texture(0)]],
    texture2d<uint, access::read> materialTex [[texture(1)]],
    texture2d<float, access::sample> energyTex [[texture(2)]],
    constant WaveRenderUniforms &u [[buffer(0)]]
) {
    constexpr sampler linSampler(coord::normalized, filter::linear, address::clamp_to_edge);

    float2 uv = in.uv;
    float p = pressureTex.sample(linSampler, uv).r * u.exposure;
    float e = energyTex.sample(linSampler, uv).r;
    uint2 cellCoord = uint2(
        clamp(uint(uv.x * float(u.width)), 0u, u.width - 1u),
        clamp(uint(uv.y * float(u.height)), 0u, u.height - 1u)
    );
    uint mat = materialTex.read(cellCoord).r;

    // Subtle soft compression for pleasing optical dynamic range
    float signedP = tanh(p * 1.65f);
    float mag = fabs(signedP);

    bool light = (u.isLightMode != 0u);
    float3 baseBg;
    if (u.visualMode == 3u) {
        // Blueprint drafting mode
        baseBg = light ? float3(0.92, 0.95, 0.98) : float3(0.055, 0.115, 0.195);
    } else {
        baseBg = light ? float3(0.955, 0.942, 0.912) : float3(0.058, 0.066, 0.080);
    }

    // Architectural meter gridlines
    float metersX = uv.x * u.gridMetersWidth;
    float metersY = uv.y * u.gridMetersHeight;
    float fx = fabs(fract(metersX) - 0.5f);
    float fy = fabs(fract(metersY) - 0.5f);
    float minorX = fabs(fract(metersX * 2.0f) - 0.5f);
    float minorY = fabs(fract(metersY * 2.0f) - 0.5f);

    float majorLine = (1.0f - smoothstep(0.478f, 0.495f, max(fx, fy))) * 0.0f;
    float gridMajor = max(smoothstep(0.482f, 0.498f, fx), smoothstep(0.482f, 0.498f, fy));
    float gridMinor = max(smoothstep(0.484f, 0.498f, minorX), smoothstep(0.484f, 0.498f, minorY));
    (void)majorLine;

    float3 gridColor;
    if (u.visualMode == 3u) {
        gridColor = light ? float3(0.18, 0.36, 0.58) : float3(0.42, 0.68, 0.94);
    } else {
        gridColor = light ? float3(0.32, 0.29, 0.24) : float3(0.45, 0.52, 0.62);
    }
    float3 color = mix(baseBg, gridColor, gridMajor * (light ? 0.13f : 0.12f) + gridMinor * 0.045f);

    // Subtle PML sponge border framing indicator
    float2 cellPos = float2(uv.x * float(u.width), uv.y * float(u.height));
    float edgeDist = min(min(cellPos.x, float(u.width) - cellPos.x), min(cellPos.y, float(u.height) - cellPos.y));
    if (edgeDist < 16.0f) {
        float tPml = 1.0f - edgeDist / 16.0f;
        float hatch = step(0.5f, fract((cellPos.x + cellPos.y) * 0.12f));
        color = mix(color, light ? float3(0.75, 0.72, 0.66) : float3(0.025, 0.030, 0.038), tPml * 0.34f + hatch * tPml * 0.06f);
    }

    // Compose live pressure / energy field
    float eNorm = clamp(log(1.0f + max(e, 0.0f) * 6.5f) / 2.85f, 0.0f, 1.0f);

    if (u.visualMode == 0u) {
        // Schlieren: warm amber compression (+), cool cobalt rarefaction (-)
        float3 posCol = light ? float3(0.84, 0.42, 0.08) : float3(0.97, 0.64, 0.24);
        float3 negCol = light ? float3(0.10, 0.40, 0.76) : float3(0.28, 0.64, 0.98);
        float3 crestHi = light ? float3(0.98, 0.78, 0.46) : float3(1.00, 0.91, 0.74);
        float3 waveCol = signedP >= 0.0f ? mix(posCol, crestHi, smoothstep(0.55f, 0.98f, mag)) : negCol;
        float3 bedCol = light ? float3(0.85, 0.78, 0.68) : float3(0.12, 0.16, 0.22);
        color = mix(color, bedCol, eNorm * (light ? 0.20f : 0.30f));
        color = mix(color, waveCol, clamp(pow(mag, 0.74f) * (light ? 0.92f : 0.96f), 0.0f, 1.0f));
    } else if (u.visualMode == 1u) {
        // Interference Copper/Gold harmonic contours (boosted faint-fringe sensitivity)
        float boosted = tanh(p * 2.4f);
        float bMag = fabs(boosted);
        float contour = 0.5f + 0.5f * sin(boosted * 15.0f);
        float3 warm = mix(float3(0.46, 0.21, 0.08), float3(1.00, 0.82, 0.38), pow(bMag, 0.55f));
        if (light) {
            warm = mix(float3(0.76, 0.48, 0.22), float3(0.32, 0.14, 0.06), pow(bMag, 0.72f));
        }
        float waveAmt = clamp(pow(bMag, 0.58f) * (0.72f + 0.28f * contour), 0.0f, 1.0f);
        color = mix(color, warm, waveAmt);
        float ring = smoothstep(0.06f, 0.11f, bMag) * (1.0f - smoothstep(0.11f, 0.20f, bMag));
        color = mix(color, light ? float3(0.14, 0.52, 0.56) : float3(0.28, 0.86, 0.88), ring * 0.42f);
    } else if (u.visualMode == 2u) {
        // Energy SPL time-integrated heatmap (richer dynamic curve)
        float3 splCol = heatmapInferno(pow(eNorm, 0.82f));
        if (light) {
            splCol = mix(baseBg, splCol, smoothstep(0.04f, 0.62f, eNorm));
        }
        color = mix(color, splCol, clamp(pow(eNorm, 0.76f) * 0.98f, 0.0f, 1.0f));
        color = mix(color, light ? float3(0.12, 0.14, 0.16) : float3(1.0, 0.97, 0.90), smoothstep(0.16f, 0.80f, mag) * 0.52f);
    } else {
        // Architectural Blueprint Cyanotype: crisp chalk-white (+) & luminous ice-cyan (-)
        float3 linePos = light ? float3(0.06, 0.26, 0.56) : float3(0.92, 0.97, 1.00);
        float3 lineNeg = light ? float3(0.24, 0.56, 0.86) : float3(0.36, 0.72, 0.98);
        float3 wCol = signedP >= 0.0f ? linePos : lineNeg;
        float contour = 0.78f + 0.22f * smoothstep(0.2f, 0.9f, sin(signedP * 10.0f));
        float crest = smoothstep(0.04f, 0.48f, mag) * contour;
        color = mix(color, wCol, clamp(crest * 0.92f, 0.0f, 1.0f));
    }

    // Smooth anti-aliased architectural material surface shading
    float2 cellF = float2(uv.x * float(u.width) - 0.5f, uv.y * float(u.height) - 0.5f);
    int2 c0 = int2(floor(cellF));
    float2 f = fract(cellF);
    float wallCov = 0.0f;
    uint dominantMat = mat;
    for (int dy = 0; dy <= 1; ++dy) {
        for (int dx = 0; dx <= 1; ++dx) {
            uint2 sc = uint2(
                uint(clamp(c0.x + dx, 0, int(u.width) - 1)),
                uint(clamp(c0.y + dy, 0, int(u.height) - 1))
            );
            uint sm = materialTex.read(sc).r;
            if (sm != 0u) {
                float wx = dx == 0 ? (1.0f - f.x) : f.x;
                float wy = dy == 0 ? (1.0f - f.y) : f.y;
                wallCov += wx * wy;
                if (dominantMat == 0u) dominantMat = sm;
            }
        }
    }

    if (wallCov > 0.01f && dominantMat != 0u) {
        float grain = hash21(floor(cellPos * 1.0f));
        float3 matCol;
        if (u.visualMode == 3u && !light) {
            // Cyanotype drafting wall hatches
            float hatch = step(0.5f, fract((cellPos.x - cellPos.y) * 0.28f));
            if (dominantMat == 1u) matCol = mix(float3(0.76, 0.87, 0.96), float3(0.92, 0.96, 1.0), hatch * 0.45f);
            else if (dominantMat == 2u) matCol = float3(0.45, 0.84, 0.98);
            else if (dominantMat == 3u) matCol = float3(0.84, 0.72, 0.54);
            else if (dominantMat == 4u) matCol = float3(0.32, 0.46, 0.62);
            else matCol = float3(0.82, 0.42, 0.48);
        } else if (dominantMat == 1u) {
            float3 c = light ? float3(0.28, 0.30, 0.33) : float3(0.69, 0.72, 0.76);
            matCol = c + (grain - 0.5f) * 0.05f;
        } else if (dominantMat == 2u) {
            float sheen = 0.5f + 0.5f * sin((cellPos.x - cellPos.y) * 0.35f);
            float3 g = light ? float3(0.18, 0.58, 0.72) : float3(0.42, 0.79, 0.92);
            matCol = mix(g, g + 0.16f, sheen * 0.45f);
        } else if (dominantMat == 3u) {
            float wood = 0.5f + 0.5f * sin(cellPos.x * 0.25f + cellPos.y * 0.9f + grain * 1.2f);
            float3 t = light ? float3(0.62, 0.40, 0.19) : float3(0.79, 0.57, 0.32);
            matCol = mix(t * 0.86f, t * 1.08f, wood);
        } else if (dominantMat == 4u) {
            float wedge = step(0.5f, fract(cellPos.x * 0.25f + cellPos.y * 0.25f));
            float3 fm = light ? float3(0.36, 0.40, 0.46) : float3(0.24, 0.28, 0.34);
            matCol = mix(fm * 0.78f, fm * 1.22f, wedge);
        } else {
            float fold = 0.5f + 0.5f * sin(cellPos.y * 0.65f + cellPos.x * 0.15f);
            float3 v = light ? float3(0.62, 0.19, 0.25) : float3(0.70, 0.24, 0.30);
            matCol = mix(v * 0.76f, v * 1.15f, fold);
        }

        // Crisp bevel highlight on edges facing open air
        bool adjAir =
            (cellCoord.x > 0u && materialTex.read(uint2(cellCoord.x - 1u, cellCoord.y)).r == 0u) ||
            (cellCoord.x + 1u < u.width && materialTex.read(uint2(cellCoord.x + 1u, cellCoord.y)).r == 0u) ||
            (cellCoord.y > 0u && materialTex.read(uint2(cellCoord.x, cellCoord.y - 1u)).r == 0u) ||
            (cellCoord.y + 1u < u.height && materialTex.read(uint2(cellCoord.x, cellCoord.y + 1u)).r == 0u);
        if (adjAir && mat != 0u) {
            matCol = mix(matCol, light ? float3(0.08, 0.08, 0.09) : float3(0.96, 0.93, 0.86), 0.22f);
        }

        float blend = smoothstep(0.18f, 0.62f, wallCov);
        color = mix(color, matCol, blend);
    }

    // Subtle vignette grounding edges on dark modes
    if (!light) {
        float2 d = uv - 0.5f;
        float vig = 1.0f - dot(d, d) * 0.28f;
        color *= vig;
    }

    return float4(clamp(color, 0.0f, 1.0f), 1.0f);
}
