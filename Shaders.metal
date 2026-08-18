//
//  Shaders.metal
//  PixelForge VM — GBA Display Hardware Emulation
//
//  Three-stage pipeline:
//  1. quantize_rgb555: BGRA8888 camera → RGB555 VRAM
//  2. mode3_fragment: VRAM → RGB888 framebuffer (GBA Mode 3)
//  3. crt_composite: framebuffer → screen with CRT effects
//

#include <metal_stdlib>
using namespace metal;

// MARK: - Types

struct GBARegs {
    uint16_t DISPCNT;
    uint16_t DISPSTAT;
    uint16_t VCOUNT;
    uint16_t BG0CNT;
    uint16_t BG1CNT;
    uint16_t BG2CNT;
    uint16_t BG3CNT;
    uint16_t padding[4];
};

struct VertexOut {
    float4 position [[position]];
    float2 texCoord;
};

// MARK: - Vertex Shader (fullscreen triangle)

vertex VertexOut vertex_fullscreen(uint vid [[stage_in]]) {
    // Fullscreen triangle: covers screen with verts at (-1,-1), (3,-1), (-1,3)
    float2 pos = float2(vid == 1 ? 3.0 : -1.0, vid == 2 ? 3.0 : -1.0);
    float2 uv = pos * 0.5 + 0.5;
    uv.y = 1.0 - uv.y;  // Flip Y for texture coords
    return { float4(pos, 0, 1), uv };
}

// MARK: - Stage 1: RGB555 Quantize (Compute)
// Camera BGRA8888 → RGB555 → VRAM texture
// Hardware-accurate: TRUNCATE, don't round (real GBA wire behavior)

kernel void quantize_rgb555(
    texture2d<float, access::read> camera [[texture(0)]],
    texture2d<uint16_t, access::write> vram [[texture(1)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= 240 || gid.y >= 160) return;
    
    // Sample camera at this position (camera is larger, need to scale UV)
    float2 uv = float2(float(gid.x) / 240.0, float(gid.y) / 160.0);
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float4 bgra = camera.sample(s, uv);
    
    // BGRA → RGB (camera format is BGRA)
    float r = bgra.b * 31.0;
    float g = bgra.g * 31.0;
    float b = bgra.r * 31.0;
    
    // Hardware truncation (NOT rounding — matches GBA silicon)
    uint16_t r5 = uint16_t(r);
    uint16_t g5 = uint16_t(g);
    uint16_t b5 = uint16_t(b);
    
    // Clamp to 5 bits
    r5 = min(r5, 31);
    g5 = min(g5, 31);
    b5 = min(b5, 31);
    
    // Pack: 0bbbbbgggggrrrrr
    uint16_t packed = r5 | (g5 << 5) | (b5 << 10);
    
    vram.write(packed, gid);
}

// MARK: - Stage 2: Mode 3 Fragment Shader
// VRAM RGB555 → RGB888 framebuffer
// Emulates GBA Mode 3 bitmap display (240×160, 15-bit color)

fragment float4 mode3_fragment(
    VertexOut in [[stage_in]],
    texture2d<uint16_t> vram [[texture(0)]],
    constant GBARegs &reg [[buffer(0)]]
) {
    constexpr sampler s(coord::pixel, filter::nearest);
    
    uint2 pix = uint2(in.texCoord * float2(240.0, 160.0));
    pix = clamp(pix, uint2(0,0), uint2(239,159));
    
    // Read RGB555 from VRAM
    uint16_t raw = vram.read(pix).r;
    
    // Expand to RGB888 (lower 3 bits = 0, hardware-accurate)
    float3 color;
    color.r = float((raw & 0x1F) << 3) / 255.0;
    color.g = float(((raw >> 5) & 0x1F) << 3) / 255.0;
    color.b = float(((raw >> 10) & 0x1F) << 3) / 255.0;
    
    // VBLANK check: VCOUNT >= 160 means VBLANK period
    // Real GBA outputs black during VBLANK
    if (reg.VCOUNT >= 160) {
        return float4(0.0, 0.0, 0.0, 1.0);
    }
    
    return float4(color, 1.0);
}

// MARK: - Stage 3: CRT Composite Fragment Shader
// Framebuffer → screen with authentic LCD characteristics

fragment float4 crt_composite(
    VertexOut in [[stage_in]],
    texture2d<float> frame [[texture(0)]]
) {
    constexpr sampler s(filter::linear);
    
    float2 uv = in.texCoord;
    
    // Barrel distortion (subtle CRT curvature)
    float2 c = uv * 2.0 - 1.0;
    float r2 = dot(c, c);
    float2 distorted = c / (1.0 + r2 * 0.02) * 0.5 + 0.5;
    
    // Bounds check
    if (distorted.x < 0 || distorted.x > 1 || distorted.y < 0 || distorted.y > 1) {
        return float4(0, 0, 0, 1);
    }
    
    // Chromatic aberration (subtle)
    float ca = 0.0008;
    float3 color;
    color.r = frame.sample(s, distorted + float2(ca, 0)).r;
    color.g = frame.sample(s, distorted).g;
    color.b = frame.sample(s, distorted - float2(ca, 0)).b;
    
    // Scanline darkening (LCD row structure)
    float sl = sin(distorted.y * 160.0 * M_PI_F) * 0.10 + 0.90;
    color *= sl;
    
    // Vignette (viewing angle falloff)
    color *= max(1.0 - r2 * 0.3, 0.0);
    
    // Slight warm tint (original GBA screen characteristic)
    color *= float3(1.01, 1.0, 0.97);
    
    return float4(color, 1.0);
}
