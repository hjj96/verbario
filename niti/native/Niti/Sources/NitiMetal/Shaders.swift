// Shaders.swift — ui.js BACK_FS, DRAPE_VS and DRAPE_FS in the Metal shading language, line for line, and a shader that
// lays a picture over the screen (the stage's canvas, or a back drawn with fewer pixels). Metal compiles them when the
// app starts, with fast math off, so that the GPU rounds as WebGL's highp floats do.
//
// What differs from the GLSL, and why:
// - Metal's window origin is at the top: `fc` is where gl_FragCoord would be (for the dither), and the CSS point is read
//   from the top, as the web's shaders work it out.
// - GLSL's smoothstep is written out (sstep), as WebGL computes it: the web's shaders also give its edges from high to
//   low, which Metal leaves undefined.
// - The back's beam in the haze is gone from the web's shader but its numbers were left there (bd, beamTop, grain);
//   they are not carried over. pow of 1 - n.z is kept from going below zero by rounding.
// - The uniforms are packed in float4s (BackU, DrapeU), in the order StageRenderer writes them.

#if canImport(Metal)
let SHADERS = """
#include <metal_stdlib>
using namespace metal;

constant float TAU = 6.28318531;

static inline float sstep(float a, float b, float x) { float t = clamp((x - a) / (b - a), 0.0, 1.0); return t * t * (3.0 - 2.0 * t); }
static inline float hash(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
static inline float vnoise(float2 p) {
  float2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + float2(1.0, 0.0)), f.x), mix(hash(i + float2(0.0, 1.0)), hash(i + float2(1.0, 1.0)), f.x), f.y);
}

// ---------- a picture over the whole screen ----------
struct Full { float4 pos [[position]]; };
vertex Full full_vs(uint vid [[vertex_id]]) {
  Full o;
  o.pos = float4(vid == 1 ? 3.0 : -1.0, vid == 2 ? 3.0 : -1.0, 0.0, 1.0);
  return o;
}
// k.xy: one over the target's size
fragment float4 picture_fs(Full in [[stage_in]], constant float4& k [[buffer(0)]], texture2d<float> pic [[texture(0)]], sampler smp [[sampler(0)]]) {
  return pic.sample(smp, in.pos.xy * k.xy);
}

// ---------- the back of the stage (ui.js BACK_FS) ----------
struct BackU {
  float4 view, mood, doorCol, k;          // uView; uMood, uDoorCol (rgb); uK: albedo, haze, door glow, door power
  float4 spot[4], door[4], doorB[4], dark[3];
  float4 resO;                            // uRes, uO
  float4 coShK;                           // uCO, uShK
  float4 shTPxSc;                         // uShT, uPx, uSc
  float4 tBarNsNd;                        // uT, uBar, uNS, uND
  float4 nkTop;                           // uNK, uTopCss
};
// a step from 0 to 1 where x passes a, with an edge as wide as a pixel
static inline float stp(float x, float a) { float w = max(fwidth(x), 1e-4) * 0.7; return sstep(a - w, a + w, x); }
// the map of the shadows is small: read between its pixels on a cubic B-spline (four reads)
static inline float4 cub(float v) {
  float4 n = float4(1.0, 2.0, 3.0, 4.0) - v, s = n * n * n;
  float x = s.x, y = s.y - 4.0 * s.x, z = s.z - 4.0 * s.y + 6.0 * s.x;
  return float4(x, y, z, 6.0 - x - y - z) / 6.0;
}
static inline float shTex(texture2d<float> sh, sampler smp, float2 uv, float2 uShT) {
  float2 st = uv / uShT - 0.5, f = fract(st); st -= f;
  float4 xc = cub(f.x), yc = cub(f.y), c = st.xxyy + float2(-0.5, 1.5).xyxy, s = float4(xc.xz + xc.yw, yc.xz + yc.yw);
  float4 o = (c + float4(xc.yw, yc.yw) / s) * uShT.xxyy;
  float a = sh.sample(smp, o.xz).r, b = sh.sample(smp, o.yz).r, d = sh.sample(smp, o.xw).r, e = sh.sample(smp, o.yw).r;
  float sx = s.x / (s.x + s.y), sy = s.z / (s.z + s.w);
  return mix(mix(e, d, sx), mix(b, a, sx), sy);
}
// the light on the cloth in four flat tones, as the puppets and the glove are lit
static inline float toon(float x) { return 0.08 + 0.3 * stp(x, 0.15) + 0.32 * stp(x, 0.42) + 0.3 * stp(x, 0.8); }
// the depth of the cloth across it, with its slope
static inline float2 Z(float u) {
  float b = TAU * u / 127.0 + 1.7, a1 = TAU * u / 29.0 + 1.3 * sin(b), da1 = TAU / 29.0 + 1.3 * cos(b) * TAU / 127.0;
  float q = max(0.0, 0.5 - 0.5 * sin(a1)), p7 = pow(q, 0.7);
  float c2 = TAU * u / 61.0, a2 = TAU * u / 11.3 + 0.6 + 0.9 * sin(c2), da2 = TAU / 11.3 + 0.9 * cos(c2) * TAU / 61.0;
  float a3 = TAU * u / 53.0 + 2.1;
  return float2(6.5 * (1.0 - q * p7) + 0.9 * sin(a2) + 1.9 * sin(a3),
    6.5 * 1.7 * p7 * 0.5 * cos(a1) * da1 + 0.9 * cos(a2) * da2 + 1.9 * cos(a3) * TAU / 53.0);
}
fragment float4 back_fs(Full in [[stage_in]], constant BackU& U [[buffer(0)]], texture2d<float> sh [[texture(0)]], sampler smp [[sampler(0)]]) {
  float2 uRes = U.resO.xy, uO = U.resO.zw, uCO = U.coShK.xy, uShK = U.coShK.zw, uShT = U.shTPxSc.xy;
  float uPx = U.shTPxSc.z, uSc = U.shTPxSc.w, uT = U.tBarNsNd.x, uBar = U.tBarNsNd.y, uNS = U.tBarNsNd.z, uND = U.tBarNsNd.w;
  float uNK = U.nkTop.x;
  float2 fc = float2(in.pos.x, uRes.y - in.pos.y);
  float2 css = float2(fc.x, uRes.y - fc.y) / uPx;
  float2 w = (css - uO) / uSc;
  float2 c = (css - uCO) / uSc;
  // the cloth hangs a little unevenly and breathes
  float a1 = c.y / 170.0 + 0.4, a2 = c.y / 61.0, a3 = c.y / 83.0 - uT * 0.45;
  float u = c.x + 5.0 * sin(a1) + 2.0 * sin(a2) + 1.1 * sin(a3);
  float dsw = cos(a1) * (5.0 / 170.0) + cos(a2) * (2.0 / 61.0) + cos(a3) * (1.1 / 83.0);
  float2 zz = Z(u); float z = zz.x, dz = zz.y;
  float3 n = normalize(float3(-dz, -dz * dsw, 1.0));
  float3 P = float3(w, z);
  float ao = 0.32 + 0.68 * sstep(-2.0, 7.5, z);
  // velvet: its pile catches the light where the cloth turns away from the eye
  float sheen = pow(max(1.0 - n.z, 0.0), 1.3);
  float top = 0.22 + 0.78 * clamp((c.y - (uBar - 70.0)) / 120.0, 0.0, 1.0);
  // the shadows: red is the spot's, green and blue are the doors'
  float2 uv = css * uShK;
  float3 sa = sh.sample(smp, uv).rgb * 0.3 + (sh.sample(smp, uv + float2(uShT.x, 0.0)).rgb + sh.sample(smp, uv - float2(uShT.x, 0.0)).rgb
    + sh.sample(smp, uv + float2(0.0, uShT.y)).rgb + sh.sample(smp, uv - float2(0.0, uShT.y)).rgb) * 0.175;
  float3 sb = (sh.sample(smp, uv + uShT * float2(2.4, 2.4)).rgb + sh.sample(smp, uv + uShT * float2(-2.4, 2.4)).rgb
    + sh.sample(smp, uv + uShT * float2(2.4, -2.4)).rgb + sh.sample(smp, uv + uShT * float2(-2.4, -2.4)).rgb) * 0.25;
  // the spot is small and far: the edge of its shadow is harder than the small map of it would give
  float shS = sstep(0.1, 0.7, shTex(sh, smp, uv, uShT)); float2 shD = mix(sa.gb, sb.gb, 0.55);
  float smoke = 0.5;
  // the follow-spot hangs high in front, a little to the left: the folds turn their left sides to it
  float3 ls = normalize(float3(-0.22, -0.45, 1.0));
  float dls = max(dot(n, ls), 0.0);
  float spot = 0.0, haze = 0.0, F = toon(ao * (dls * dls * 0.95 + dls * sheen * 0.7 + 0.03));
  for (int i = 0; i < 4; i++) {
    if (float(i) >= uNS) break;
    float4 s = U.spot[i];
    if (s.w < 0.004) continue;
    float d = length((w - s.xy) / float2(s.z, s.z * 1.08));
    float ee = 1.1 / (s.z * uSc * uPx), pool = 0.5 * (1.0 - sstep(1.0 - ee, 1.0 + ee, d)) + 0.5 * (1.0 - sstep(0.93 - ee, 0.93 + ee, d));
    spot = max(spot, s.w * pool);
  }
  spot *= F * (1.0 - 0.9 * shS);
  float door = 0.0, glow = 0.0;
  for (int i = 0; i < 4; i++) {
    if (float(i) >= uND) break;
    float4 d = U.door[i], e = U.doorB[i];
    if (d.w < 0.004) continue;
    float3 Ld = float3(d.xy, 22.0) - P;
    float dist = length(Ld);
    float diff = max(dot(n, Ld / dist), 0.0);
    float fall = (1.0 - sstep(0.5 * e.x, e.x, dist)) / (1.0 + dist * dist / 1500.0);
    float shd = e.z < 0.5 ? shD.x : shD.y;
    float fd = fall * (0.75 + 0.5 * diff), pd = 0.16 * stp(fd, 0.12) + 0.24 * stp(fd, 0.3) + 0.4 * stp(fd, 0.6);
    // where the light of two doors meets, the brighter one lights the cloth: lights do not add up here
    door = max(door, d.w * pd * toon(ao * (diff * diff * 0.6 + diff * 0.25 + diff * sheen * 0.8 + 0.04) / 1.1) * (1.0 - 0.95 * shd));
    // a little of the light hangs in the air around the opening
    float2 r = (w - float2(d.x, d.y + d.z * 0.12)) / float2(e.w * 0.5 + 16.0 + 14.0 * e.y, d.z * 0.5 + 16.0 + 14.0 * e.y);
    glow += e.y * exp(-dot(r, r) * 1.5) * (0.7 + 0.3 * smoke);
  }
  float dark = 0.0;
  for (int i = 0; i < 3; i++) {
    if (float(i) >= uNK) break;
    float4 k = U.dark[i];
    float d = length(w - k.xy) / k.z;
    float ek = 1.1 / (k.z * uSc * uPx);
    dark += k.w * (0.5 * (1.0 - sstep(0.71 - ek, 0.71 + ek, d)) + 0.5 * (1.0 - sstep(0.78 - ek, 0.78 + ek, d))) * toon(ao * (0.8 * max(dot(n, normalize(float3(k.xy - w, 240.0))), 0.0) + 0.2));
  }
  float alb = U.k.x * top;
  // where the light of a door and of a spot meet, the brighter of the two lights the cloth: they do not add up
  float3 col = alb * max(U.mood.rgb * (spot + dark) * U.k.w, U.doorCol.rgb * door);
  col += U.mood.rgb * haze * U.k.y + U.doorCol.rgb * glow * U.k.z;
  col += (hash(fc) - 0.5) / 255.0;
  return float4(col, 1.0);
}

// ---------- the house curtain (ui.js DRAPE_VS, DRAPE_FS) ----------
struct DrapeU {
  float4 a;                               // uView, uMir, uSeed
  float4 b;                               // uLit, uPx, uT, uWaves
  float4 c;                               // the target's pixels (for gl_FragCoord)
};
struct DOut { float4 pos [[position]]; float4 v; float2 w; };
// six floats a corner: x, y in the half's own frame (CSS px, the leading edge to the right); where on the cloth (in
// pleats) and how wide the pleat is there; where the leading edge is on this row, and how much cloth the pleat holds
vertex DOut drape_vs(uint vid [[vertex_id]], const device float* d [[buffer(0)]], constant DrapeU& U [[buffer(1)]]) {
  const device float* a = d + vid * 6;
  DOut o;
  o.v = float4(a[0], a[1], a[2], a[3]); o.w = float2(a[4], a[5]);
  float2 uView = U.a.xy;
  float x = U.a.z > 0.5 ? uView.x - a[0] : a[0];
  o.pos = float4(x / uView.x * 2.0 - 1.0, 1.0 - a[1] / uView.y * 2.0, 0.0, 1.0);
  return o;
}
fragment float4 drape_fs(DOut in [[stage_in]], constant DrapeU& U [[buffer(0)]]) {
  float2 uView = U.a.xy;
  float uMir = U.a.z, uSeed = U.a.w, uLit = U.b.x, uPx = U.b.y, uT = U.b.z, uWaves = U.b.w;
  float4 v = in.v; float2 w = in.w;
  float2 fc = float2(in.pos.x, U.c.y - in.pos.y);
  float x = v.x, y = v.y, g = max(v.w, 0.4), yn = clamp(y / uView.y, 0.0, 1.0), s = v.z / uWaves;
  // beyond the leading edge: the shadow the cloth leaves on the stage
  float past = x - w.x;
  float shade = 0.5 * pow(1.0 - clamp(past / 26.0, 0.0, 1.0), 2.0) * uLit;
  // the pleats turn at the carriers; they wander a little down the fall and breathe in the air
  float g3 = TAU * (yn * 0.7 + s * 2.1 + uSeed), g4 = uT * 0.9 + yn * 2.6 + s * 4.0 + uSeed * 9.0;
  float ph = v.z + 0.05 * sin(g3) + 0.025 * sin(g4);
  float sn = sin(TAU * ph), cs = cos(TAU * ph), q = 0.5 - 0.5 * sn, p6 = pow(q, 0.6);
  // a pleat too narrow for the pixels shows as the even shade of its folds
  float aa = sstep(0.9, 2.8, g * uPx);
  float prof = mix(0.5, 1.0 - q * p6, aa);
  // the cloth between two carriers keeps its length: the closer they are, the deeper it folds
  float A = (sqrt(max(w.y * w.y - g * g, 0.0)) + 1.5) * (0.85 + 0.25 * yn);
  float dz = A * 1.6 * p6 * 0.5 * cs * TAU * 0.5 / g * aa;
  float side = uMir > 0.5 ? -1.0 : 1.0;
  float3 n = normalize(float3(-dz * side, 0.0, 1.0));
  // gathered tight, the front of each fold is a round tube and its back has closed to a dark slit
  float f = fract(v.z), u = clamp((fract(v.z * 2.0) - 0.5) * 2.0, -1.0, 1.0);
  float tight = sstep(0.62, 0.3, g / w.y) * aa;
  float3 nt = f < 0.5 ? float3(u * 0.93 * side, 0.0, sqrt(1.0 - 0.865 * u * u)) : normalize(float3(-u * 0.9 * side, 0.0, 0.5));
  n = normalize(mix(n, nt, tight));
  prof = mix(prof, f < 0.5 ? 1.0 - 0.4 * u * u : 0.14 + 0.1 * (1.0 - u * u), tight);
  // at the leading edge the cloth rolls away toward the gap
  n = normalize(mix(n, float3(side, 0.0, 0.32), sstep(7.0, 0.5, -past)));
  float sx = uMir > 0.5 ? uView.x - x : x;
  // a spot from the front, a little to the left and above, in a soft pool in the middle
  float3 Lk = normalize(float3(-0.45, -0.25, 1.0));
  float dk = max(dot(n, Lk), 0.0);
  float2 pc = (float2(sx, y) - uView * float2(0.5, 0.44)) / float2(uView.x * 0.6, uView.y * 0.36);
  float pool = 1.0 - sstep(0.3, 1.1, length(pc));
  // footlights: from below, warm, brightest at the hem
  float3 Lf = normalize(float3(0.2, 0.8, 1.0));
  float df = max(dot(n, Lf), 0.0);
  float foot = 0.06 + 0.94 * pow(yn, 2.4);
  // up in the flies it is dark
  float flies = 0.25 + 0.75 * sstep(0.0, 0.3, yn);
  float ao = 0.12 + 0.88 * sstep(0.02, 0.92, prof);
  float sheen = pow(max(1.0 - n.z, 0.0), 1.5);
  float pile = 0.88 + 0.24 * vnoise(float2(v.z * 13.0 + uSeed * 31.0, y * 0.03));
  float key = pool * (0.1 + 0.95 * dk * dk), fill = foot * (0.08 + 1.25 * df * df);
  float3 col = float3(0.62, 0.03, 0.042) * ao * pile * flies * (key + fill * float3(1.0, 0.8, 0.7) + 0.03);
  col += float3(0.95, 0.3, 0.26) * sheen * ao * flies * (0.45 * key * dk + 0.6 * fill * df * float3(1.0, 0.85, 0.6));
  // a soft shoulder for the brightest light, as film has
  col = float3(1.0) - exp(-col * 1.7);
  // the hem has a seam a little above the floor
  float hb = uView.y - y;
  col *= mix(0.5, 1.0, sstep(0.6, 2.4, abs(hb - 17.0))) * mix(0.55, 1.0, sstep(0.0, 4.0, hb));
  col *= mix(0.45, 1.0, sstep(0.0, 1.6, -past));
  col *= uLit;
  col += (hash(fc) - 0.5) / 255.0;
  // the cloth, with a soft pixel at its edge
  float cov = 1.0 - sstep(-0.6, 0.6, past);
  return float4(col * cov, cov) + float4(0.0, 0.0, 0.0, shade * (1.0 - cov));
}
"""
#endif
