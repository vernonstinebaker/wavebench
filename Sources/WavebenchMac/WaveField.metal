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
        nextTex.write(float4(0.0f), gid);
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

    float damp = dampingTex.read(gid).r;
    float pNext = (2.0f * pC - pPrev + u.courantSquared * lap) * u.globalAirDamping * damp;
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
    if (edgeDist < 12.0f) {
        float tPml = 1.0f - edgeDist / 12.0f;
        float hatch = step(0.5f, fract((cellPos.x + cellPos.y) * 0.12f));
        color = mix(color, light ? float3(0.75, 0.72, 0.66) : float3(0.03, 0.035, 0.042), tPml * 0.38f + hatch * tPml * 0.08f);
    }

    // Compose live pressure / energy field
    float eNorm = clamp(log(1.0f + max(e, 0.0f) * 2.2f) / 3.2f, 0.0f, 1.0f);

    if (u.visualMode == 0u) {
        // Schlieren: warm amber compression (+), cool cobalt rarefaction (-)
        float3 posCol = light ? float3(0.84, 0.42, 0.08) : float3(0.97, 0.64, 0.24);
        float3 negCol = light ? float3(0.10, 0.40, 0.76) : float3(0.28, 0.64, 0.98);
        float3 crestHi = light ? float3(0.98, 0.78, 0.46) : float3(1.00, 0.90, 0.70);
        float3 waveCol = signedP >= 0.0f ? mix(posCol, crestHi, smoothstep(0.55f, 0.98f, mag)) : negCol;
        // Soft ambient energy bed behind wavefronts reveals room acoustics immediately
        float3 bedCol = light ? float3(0.85, 0.78, 0.68) : float3(0.12, 0.16, 0.22);
        color = mix(color, bedCol, eNorm * (light ? 0.24f : 0.34f));
        color = mix(color, waveCol, clamp(pow(mag, 0.76f) * (light ? 0.90f : 0.95f), 0.0f, 1.0f));
    } else if (u.visualMode == 1u) {
        // Interference Copper/Gold harmonic contours
        float contour = 0.5f + 0.5f * sin(signedP * 14.0f);
        float3 warm = mix(float3(0.45, 0.18, 0.08), float3(0.99, 0.78, 0.34), pow(mag, 0.65f));
        if (light) {
            warm = mix(float3(0.76, 0.48, 0.22), float3(0.32, 0.14, 0.06), pow(mag, 0.75f));
        }
        float waveAmt = clamp(pow(mag, 0.72f) * (0.70f + 0.30f * contour), 0.0f, 1.0f);
        color = mix(color, warm, waveAmt);
        // Subtle teal destructive highlight
        float ring = smoothstep(0.08f, 0.12f, mag) * (1.0f - smoothstep(0.12f, 0.19f, mag));
        color = mix(color, light ? float3(0.14, 0.52, 0.56) : float3(0.30, 0.80, 0.82), ring * 0.30f);
    } else if (u.visualMode == 2u) {
        // Energy SPL time-integrated heatmap
        float3 splCol = heatmapInferno(eNorm);
        if (light) {
            splCol = mix(baseBg, splCol, smoothstep(0.04f, 0.65f, eNorm));
        }
        color = mix(color, splCol, clamp(eNorm * 0.96f, 0.0f, 1.0f));
        // Overlay crisp white/slate live pressure crest
        color = mix(color, light ? float3(0.12, 0.14, 0.16) : float3(1.0, 0.98, 0.92), smoothstep(0.18f, 0.85f, mag) * 0.45f);
    } else {
        // Blueprint cyanotype drafting mode
        float3 lineHi = light ? float3(0.08, 0.30, 0.62) : float3(0.62, 0.84, 1.0);
        float3 lineAlt = light ? float3(0.82, 0.36, 0.14) : float3(0.98, 0.72, 0.38);
        float3 wCol = signedP >= 0.0f ? lineHi : lineAlt;
        float crest = smoothstep(0.06f, 0.52f, mag);
        color = mix(color, wCol, crest * 0.88f);
    }

    // Architectural material surface shading
    if (mat != 0u) {
        float grain = hash21(floor(cellPos * 1.0f));
        if (mat == 1u) {
            // Concrete: brushed limestone/slate aggregate stipple
            float3 c = light ? float3(0.28, 0.30, 0.33) : float3(0.68, 0.71, 0.75);
            color = c + (grain - 0.5f) * 0.06f;
        } else if (mat == 2u) {
            // Glass: crisp architectural cyan sheen
            float sheen = 0.5f + 0.5f * sin((cellPos.x - cellPos.y) * 0.35f);
            float3 g = light ? float3(0.18, 0.58, 0.72) : float3(0.42, 0.79, 0.92);
            color = mix(g, g + 0.16f, sheen * 0.45f);
        } else if (mat == 3u) {
            // Timber: warm acoustic oak grain lines
            float wood = 0.5f + 0.5f * sin(cellPos.x * 0.25f + cellPos.y * 0.9f + grain * 1.2f);
            float3 t = light ? float3(0.62, 0.40, 0.19) : float3(0.78, 0.56, 0.32);
            color = mix(t * 0.86f, t * 1.08f, wood);
        } else if (mat == 4u) {
            // Acoustic Foam: repeating wedge texture
            float wedge = step(0.5f, fract(cellPos.x * 0.25f + cellPos.y * 0.25f));
            float3 f = light ? float3(0.36, 0.40, 0.46) : float3(0.24, 0.28, 0.34);
            color = mix(f * 0.78f, f * 1.22f, wedge);
        } else if (mat == 5u) {
            // Velvet Drape: deep matte burgundy folds
            float fold = 0.5f + 0.5f * sin(cellPos.y * 0.65f + cellPos.x * 0.15f);
            float3 v = light ? float3(0.62, 0.19, 0.25) : float3(0.68, 0.23, 0.29);
            color = mix(v * 0.76f, v * 1.15f, fold);
        }

        // Subtle crisp bevel on edges adjacent to air
        bool adjAir =
            (cellCoord.x > 0u && materialTex.read(uint2(cellCoord.x - 1u, cellCoord.y)).r == 0u) ||
            (cellCoord.x + 1u < u.width && materialTex.read(uint2(cellCoord.x + 1u, cellCoord.y)).r == 0u) ||
            (cellCoord.y > 0u && materialTex.read(uint2(cellCoord.x, cellCoord.y - 1u)).r == 0u) ||
            (cellCoord.y + 1u < u.height && materialTex.read(uint2(cellCoord.x, cellCoord.y + 1u)).r == 0u);
        if (adjAir) {
            color = mix(color, light ? float3(0.08, 0.08, 0.09) : float3(0.95, 0.92, 0.85), 0.24f);
        }
    }

    // Subtle vignette grounding edges on dark modes
    if (!light) {
        float2 d = uv - 0.5f;
        float vig = 1.0f - dot(d, d) * 0.28f;
        color *= vig;
    }

    return float4(clamp(color, 0.0f, 1.0f), 1.0f);
}
