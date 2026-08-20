// MARK: - Shaders.metal
// PixelForge Cam — M64282FP CMOS Sensor ISP Emulation
//
// Two-stage pipeline:
// 1. isp_process: Camera BGRA8888 → processed 128×128 output
// 2. display_fragment: Output → screen with retro display effects

#include <metal_stdlib>
using namespace metal;

// MARK: - Types (must match Swift CameraRegisters.pack() layout exactly)
// Layout: 8 x UInt32 = 32 bytes, little-endian

struct CameraRegisters {
    // CR0 (bytes 0-3)
    uint8_t formatMode;     // byte 0, bits 0-3
    uint8_t mirrorMode;     // byte 1, bits 0-1
    uint16_t exposure;      // bytes 2-3
    
    // CR1 (bytes 4-7)
    uint8_t gain;           // byte 4
    uint8_t exposureMin;    // byte 5
    uint8_t exposureMax;    // byte 6
    uint8_t exposureTarget; // byte 7
    
    // CR2 (bytes 8-11)
    uint8_t threshold;      // byte 8
    uint8_t sharpness;      // byte 9
    uint8_t noiseReduction; // byte 10
    uint8_t contrast;       // byte 11
    
    // CR3 (bytes 12-15)
    uint8_t ditherA;        // byte 12
    uint8_t ditherB;        // byte 13
    uint8_t ditherC;        // byte 14
    uint8_t ditherD;        // byte 15
    
    // CR4 (bytes 16-19) — reserved
    uint8_t cr4_pad[4];
    
    // CR5 (bytes 20-23)
    uint8_t biasR;          // byte 20
    uint8_t biasG;          // byte 21
    uint8_t biasB;          // byte 22
    uint8_t biasY;          // byte 23
    
    // CR6 (bytes 24-27) — reserved
    uint8_t cr6_pad[4];
    
    // CR7 (bytes 28-31)
    uint8_t cr7_pad;        // byte 28
    uint8_t outputWidth;    // byte 29
    uint8_t outputHeight;   // byte 30
    uint8_t outputFlip;     // byte 31
};

struct VertexOut {
    float4 position [[position]];
    float2 texCoord;
};

// MARK: - Vertex Shader (fullscreen triangle)

vertex VertexOut display_vertex(uint vid [[vertex_id]]) {
    // Fullscreen triangle: covers screen with verts at (-1,-1), (3,-1), (-1,3)
    float2 pos = float2(vid == 1 ? 3.0 : -1.0, vid == 2 ? 3.0 : -1.0);
    float2 uv = pos * 0.5 + 0.5;
    uv.y = 1.0 - uv.y;  // Flip Y for texture coords
    return { float4(pos, 0, 1), uv };
}

// MARK: - M64282FP ISP Emulation (Main Kernel)
// Input: iPhone camera (BGRA8888, any resolution)
// Output: 128×128, processed image (ready for 2-bit quantization)

/// Bayer 4×4 dither lookup
float dither4x4(uint2 pos, constant CameraRegisters &reg) {
    int x = int(pos.x) & 3;
    int y = int(pos.y) & 3;
    
    float a = float(reg.ditherA) / 16.0;
    float b = float(reg.ditherB) / 16.0;
    float c = float(reg.ditherC) / 16.0;
    float d = float(reg.ditherD) / 16.0;
    
    float4 rowA = float4(a, b, a, b);
    float4 rowB = float4(c, d, c, d);
    
    if (y == 0 || y == 2) return rowA[x];
    return rowB[x];
}

/// Mirror UV coordinates
float2 applyMirror(float2 uv, uint8_t mode) {
    switch (mode & 0x03) {
        case 1: uv.x = 1.0 - uv.x; break;
        case 2: uv.y = 1.0 - uv.y; break;
        case 3: uv = 1.0 - uv; break;
        default: break;
    }
    return uv;
}

/// Main ISP kernel — emulates M64282FP DSP pipeline
kernel void isp_process(
    texture2d<float, access::sample> camera [[texture(0)]],
    texture2d<float, access::write> output [[texture(1)]],
    constant CameraRegisters &reg [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    const uint16_t outW = max(uint16_t(reg.outputWidth), uint16_t(1));
    const uint16_t outH = max(uint16_t(reg.outputHeight), uint16_t(1));
    
    if (gid.x >= outW || gid.y >= outH) return;
    
    // Map output pixel to camera UV
    float2 uv = float2(float(gid.x) / float(outW), float(gid.y) / float(outH));
    
    // Apply mirror from CR0
    uv = applyMirror(uv, reg.mirrorMode);
    
    // Sample camera (linear for smooth downsampling)
    constexpr sampler camSamp(filter::linear, address::clamp_to_edge);
    float4 bgra = camera.sample(camSamp, uv);
    float3 rgb = float3(bgra.b, bgra.g, bgra.r);  // BGRA → RGB
    
    // Stage 1: Exposure adjustment
    float exposure = float(reg.exposure) / 65535.0;
    rgb *= (1.0 + exposure);
    
    // Stage 2: Gain
    float gain = float(reg.gain) / 128.0;
    rgb *= gain;
    
    // Stage 3: Color bias
    rgb.r *= float(reg.biasR) / 128.0;
    rgb.g *= float(reg.biasG) / 128.0;
    rgb.b *= float(reg.biasB) / 128.0;
    
    // Stage 4: Luminance
    float lum = dot(rgb, float3(0.299, 0.587, 0.114));
    
    // Stage 5: Contrast
    float contrast = float(reg.contrast) / 128.0;
    lum = (lum - 0.5) * contrast + 0.5;
    lum = saturate(lum);
    
    // Stage 6: Format mode processing
    float finalGray = lum;
    switch (reg.formatMode & 0x03) {
        case 0: break;  // Normal
        case 1: finalGray = step(0.5, lum); break;  // 2-shade
        case 2: finalGray = saturate(lum * 1.5 - 0.25); break;  // High contrast
        case 3: finalGray = 1.0 - lum; break;  // Negative
    }
    
    // Stage 7: Bayer dithering
    float dither = dither4x4(gid, reg);
    float dithered = finalGray + (dither - 0.5) * 0.25;
    dithered = saturate(dithered);
    
    // Stage 8: Quantize to 4 levels (2-bit)
    // Retro green palette (original, NOT Nintendo's exact values)
    float4 palette[4];
    palette[0] = float4(0.10, 0.22, 0.10, 1.0);   // Darkest
    palette[1] = float4(0.28, 0.45, 0.22, 1.0);   // Dark
    palette[2] = float4(0.50, 0.70, 0.30, 1.0);   // Light
    palette[3] = float4(0.75, 0.90, 0.40, 1.0);   // Lightest
    
    float index = dithered * 3.0;
    float3 color;
    if (index < 0.5) color = palette[0].rgb;
    else if (index < 1.5) color = palette[1].rgb;
    else if (index < 2.5) color = palette[2].rgb;
    else color = palette[3].rgb;
    
    output.write(float4(color, 1.0), gid);
}

// MARK: - Display Shader
// Renders the 128×128 camera output to screen with retro display effects

fragment float4 display_fragment(
    VertexOut in [[stage_in]],
    texture2d<float> frame [[texture(0)]]
) {
    constexpr sampler s(filter::nearest);  // Nearest-neighbor for pixelated look
    
    float2 uv = in.texCoord;
    
    // Barrel distortion (subtle CRT curvature)
    float2 c = uv * 2.0 - 1.0;
    float r2 = dot(c, c);
    float2 distorted = c / (1.0 + r2 * 0.015) * 0.5 + 0.5;
    
    // Bounds check
    if (distorted.x < 0 || distorted.x > 1 || distorted.y < 0 || distorted.y > 1) {
        return float4(0, 0, 0, 1);
    }
    
    // Chromatic aberration
    float ca = 0.0006;
    float3 color;
    color.r = frame.sample(s, distorted + float2(ca, 0)).r;
    color.g = frame.sample(s, distorted).g;
    color.b = frame.sample(s, distorted - float2(ca, 0)).b;
    
    // Scanline darkening
    float sl = sin(distorted.y * 128.0 * M_PI_F) * 0.08 + 0.92;
    color *= sl;
    
    // Vignette
    color *= max(1.0 - r2 * 0.25, 0.0);
    
    return float4(color, 1.0);
}
