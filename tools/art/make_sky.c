// Paints the maps' sky panoramas: ray-marched clouds lit by the map's own sun, over a graded sky.
//   gcc -O3 -march=native -ffast-math -fopenmp -o /tmp/make_sky tools/art/make_sky.c -lm
//   /tmp/make_sky foundry /tmp/sky.ppm 8192 && convert /tmp/sky.ppm -filter Box -resize 50% -quality 91 assets/sky/sky_foundry.jpg
// The sun's place comes from "sun_az" / "sun_el" in scripts/world/maps/map_layouts.gd. The bottom half is the
// light that comes up off the ground: Godot takes the ambient light from this picture too.
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef struct { float x, y, z; } V;
static inline V v(float x, float y, float z) { return (V){x, y, z}; }
static inline V add(V a, V b) { return v(a.x + b.x, a.y + b.y, a.z + b.z); }
static inline V mul(V a, float s) { return v(a.x * s, a.y * s, a.z * s); }
static inline V had(V a, V b) { return v(a.x * b.x, a.y * b.y, a.z * b.z); }
static inline float dot(V a, V b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static inline V mix(V a, V b, float t) { return add(mul(a, 1 - t), mul(b, t)); }
static inline float sat(float x) { return x < 0 ? 0 : x > 1 ? 1 : x; }
static inline float ss(float a, float b, float x) { x = sat((x - a) / (b - a)); return x * x * (3 - 2 * x); }
static V hex(int h) { float c[3] = {(h >> 16) / 255.f, (h >> 8 & 255) / 255.f, (h & 255) / 255.f}; for (int i = 0; i < 3; i++) c[i] = powf(c[i], 2.2f); return v(c[0], c[1], c[2]); }

#define S 128
static float (*vol)[S][S];      // tiling: billowy (inverted cell noise) mixed with smooth noise
static uint32_t H(int x, int y, int z, int s) { uint32_t h = x * 374761393u + y * 668265263u + z * 2147483647u + s * 1274126177u; h = (h ^ h >> 13) * 1274126177u; return h ^ h >> 16; }
static float cell(float x, float y, float z, int f, int s) {
	x *= f; y *= f; z *= f; int X = floorf(x), Y = floorf(y), Z = floorf(z); float b = 9;
	for (int i = -1; i < 2; i++) for (int j = -1; j < 2; j++) for (int k = -1; k < 2; k++) {
		uint32_t h = H((X + i + f) % f, (Y + j + f) % f, (Z + k + f) % f, s);
		float a = X + i + (h & 1023) / 1024.f - x, c = Y + j + (h >> 10 & 1023) / 1024.f - y, d = Z + k + (h >> 20 & 1023) / 1024.f - z;
		float q = a * a + c * c + d * d; if (q < b) b = q;
	}
	return 1 - sat(sqrtf(b));
}
static float val(float x, float y, float z, int f, int s) {
	x *= f; y *= f; z *= f; int X = floorf(x), Y = floorf(y), Z = floorf(z); x -= X; y -= Y; z -= Z;
	x = x * x * (3 - 2 * x); y = y * y * (3 - 2 * y); z = z * z * (3 - 2 * z); float r = 0;
	for (int i = 0; i < 8; i++) r += (H((X + (i & 1)) % f, (Y + (i >> 1 & 1)) % f, (Z + (i >> 2)) % f, s) & 65535) / 65535.f * (i & 1 ? x : 1 - x) * (i & 2 ? y : 1 - y) * (i & 4 ? z : 1 - z);
	return r;
}
static float smp(float x, float y, float z) {
	x *= S; y *= S; z *= S; int X = floorf(x), Y = floorf(y), Z = floorf(z); x -= X; y -= Y; z -= Z;
	int a = X & S - 1, b = X + 1 & S - 1, c = Y & S - 1, d = Y + 1 & S - 1, e = Z & S - 1, f = Z + 1 & S - 1;
	#define L(p, q, t) ((p) + ((q) - (p)) * (t))
	return L(L(L(vol[e][c][a], vol[e][c][b], x), L(vol[e][d][a], vol[e][d][b], x), y), L(L(vol[f][c][a], vol[f][c][b], x), L(vol[f][d][a], vol[f][d][b], x), y), z);
}

typedef struct { float az, el, base, top, cover, scale, dens, cirrus; V zen, midc, hor, glow, suncol, amb_top, amb_bot, ground; float clear_sun, sun_gain; int seed; } Look;
static Look L0;
static V sun;

static float density(V p, int fine) {             // km
	float h = (p.y - L0.base) / (L0.top - L0.base);
	if (h <= 0 || h >= 1) return 0;
	float w = smp(p.x * 0.035f * L0.scale + L0.seed * .137f, 0.31f, p.z * 0.035f * L0.scale) * .65f + smp(p.x * 0.09f * L0.scale, 0.77f, p.z * 0.09f * L0.scale + .4f) * .35f;
	float cov = L0.cover;
	if (L0.clear_sun > 0) {                       // a break in the clouds towards the sun
		float l = sqrtf(p.x * p.x + p.z * p.z) + 1e-3f; float c = (p.x * sun.x + p.z * sun.z) / l / sqrtf(1 - sun.y * sun.y);
		cov -= L0.clear_sun * ss(0.55f, 1.0f, c) * ss(1.0f, 6.0f, l);
	}
	float c = ss(1 - cov, 1 - cov + 0.22f, w);
	if (c <= 0) return 0;
	float prof = ss(0, 0.09f, h) * (1 - ss(0.25f + 0.7f * c, 0.4f + 0.75f * c, h) );
	float s = smp(p.x * 0.42f * L0.scale, p.y * 0.42f * L0.scale, p.z * 0.42f * L0.scale);
	float d = c * prof - (1 - s) * 0.72f;
	if (d <= 0) return 0;
	if (fine) { float e = smp(p.x * 1.9f, p.y * 1.9f, p.z * 1.9f), e2 = smp(p.x * 6.1f, p.y * 6.1f, p.z * 6.1f); d -= ((1 - e) * 0.2f + (1 - e2) * 0.07f) * (1 - sat(d * 1.6f)); }
	return d > 0 ? sat(d * 3.2f) * L0.dens : 0;
}

int main(int n, char **a) {
	int W = atoi(a[3]), HH = W / 2;
	if (!strcmp(a[1], "foundry"))
		L0 = (Look){58.7f, 42.0f, 1.3f, 3.0f, 0.50f, 0.8f, 9.f, 0.35f, hex(0x1c5fc4), hex(0x4f9ae8), hex(0xf3e2cc), hex(0xffd9a0), v(3.1f, 2.65f, 2.05f),
			hex(0x9dbdf0), hex(0x8f9fc9), hex(0xe0c6bd), 0, 1.0f, 3};
	else if (!strcmp(a[1], "range"))                 // Training: a clear afternoon over the city, tall white clouds
		L0 = (Look){218.0f, 46.0f, 1.4f, 3.6f, 0.44f, 0.7f, 9.f, 0.5f, hex(0x1f63b8), hex(0x5aa2e2), hex(0xe4e6e2), hex(0xffe0b0), v(3.1f, 2.8f, 2.35f),
			hex(0xa3c0e8), hex(0x93a4c4), hex(0xb9b7b6), 0, 1.0f, 29};
	else
		L0 = (Look){236.0f, 33.0f, 1.0f, 2.9f, 0.70f, 0.62f, 10.f, 0.6f, hex(0x3b5c86), hex(0x7f9dba), hex(0xf2c493), hex(0xffb765), v(3.6f, 2.35f, 1.35f),
			hex(0x76899f), hex(0x515d74), hex(0x9c948f), 0.36f, 1.12f, 11};
	float az = L0.az * M_PI / 180, el = L0.el * M_PI / 180; sun = v(sinf(az) * cosf(el), sinf(el), -cosf(az) * cosf(el));
	vol = malloc(sizeof(float) * S * S * S);
	#pragma omp parallel for
	for (int z = 0; z < S; z++) for (int y = 0; y < S; y++) for (int x = 0; x < S; x++) {
		float X = (x + .5f) / S, Y = (y + .5f) / S, Z = (z + .5f) / S;
		float w = cell(X, Y, Z, 4, 1) * .55f + cell(X, Y, Z, 9, 2) * .28f + cell(X, Y, Z, 19, 3) * .17f;
		float p = val(X, Y, Z, 4, 5) * .5f + val(X, Y, Z, 8, 6) * .27f + val(X, Y, Z, 16, 7) * .15f + val(X, Y, Z, 32, 8) * .08f;
		vol[z][y][x] = sat((w * .62f + p * .38f - .3f) / .42f);
	}
	uint8_t *out = malloc((size_t)W * HH * 3);
	#pragma omp parallel for schedule(dynamic, 8)
	for (int j = 0; j < HH; j++) for (int i = 0; i < W; i++) {
		float th = M_PI * (j + .5f) / HH, ph = 2 * M_PI * (i + .5f) / W;
		V d = v(sinf(th) * sinf(ph), cosf(th), -sinf(th) * cosf(ph));
		float up = fmaxf(d.y, 0), cs = dot(d, sun);
		V c = mix(L0.midc, L0.zen, ss(0.12f, 0.95f, up));
		c = mix(L0.hor, c, 1 - powf(1 - sat(up * 1.05f), 7.0f));
		c = add(c, mul(L0.glow, 0.16f * powf(sat(cs), 6) + 0.5f * powf(sat(cs), 40)));
		c = mix(c, L0.glow, 0.55f * powf(1 - up, 9) * powf(sat(cs * .5f + .5f), 3));
		if (d.y > 0.0f) {
			float t = 9 / (d.y + .09f);                                         // high thin streaks
			float s = smp(d.x * t * .016f + .3f, .13f, d.z * t * .05f) * .6f + smp(d.x * t * .07f, .53f, d.z * t * .19f) * .4f;
			c = mix(c, add(mul(L0.suncol, .3f), mul(L0.amb_top, .35f)), L0.cirrus * ss(.42f, .95f, s) * ss(.02f, .3f, d.y) * .8f);
		}
		if (d.y > 0.012f) {
			float R = 6371, bq = R * d.y; float t0 = -bq + sqrtf(bq * bq + 2 * R * L0.base), t1 = -bq + sqrtf(bq * bq + 2 * R * L0.top);
			float len = fminf(t1 - t0, 14); int N = 110; float dt = len / N, T = 1; V acc = v(0, 0, 0); float tw = 0, dist = 0;
			float jit = (H(i, j, 0, 9) & 1023) / 1024.f;
			float g = 0.55f, hg = (1 - g * g) / powf(1 + g * g - 2 * g * cs, 1.5f) * .32f + .5f;
			for (int k = 0; k < N && T > .01f; k++) {
				float t = t0 + (k + jit) * dt; V p = mul(d, t); p.y = d.y * t + t * t * (1 - d.y * d.y) / (2 * R);
				float den = density(p, 1); if (den <= 0) continue;
				float od = 0; for (int q = 1; q <= 6; q++) { float st = .035f * q * q; od += density(add(p, mul(sun, st)), q < 3) * .07f * q; }
				float h = (p.y - L0.base) / (L0.top - L0.base);
				float lit = expf(-od) * .75f + expf(-od * .22f) * .25f; lit *= 1 - .45f * expf(-den * .35f);
				V col = add(mul(L0.suncol, lit * hg * L0.sun_gain), mix(L0.amb_bot, L0.amb_top, h));
				float aT = expf(-den * dt * 2.2f); acc = add(acc, mul(col, T * (1 - aT))); tw += t * T * (1 - aT); T *= aT;
			}
			if (T < .999f) { dist = tw / (1 - T); float hz = 1 - expf(-dist * dist * .0011f); acc = mix(acc, mul(c, 1 - T), hz); c = add(mul(c, T), acc); }
		}
		c = mix(L0.ground, c, ss(-.12f, 0.0f, d.y));
		float *q = &c.x;
		for (int k = 0; k < 3; k++) {
			float x = q[k]; x = x < .42f ? x : .42f + .36f * (1 - expf(-(x - .42f) / .5f));      // roll the bright edges off
			float o = powf(sat(x), 1 / 2.2f) * 255 + (H(i, j, k, 4) & 255) / 255.f - .5f;
			out[((size_t)j * W + i) * 3 + k] = o < 0 ? 0 : o > 255 ? 255 : (uint8_t)(o + .5f);
		}
	}
	FILE *f = fopen(a[2], "wb"); fprintf(f, "P6\n%d %d\n255\n", W, HH); fwrite(out, 3, (size_t)W * HH, f); fclose(f);
	return 0;
}
