// Sculpts the seated tiger as a distance field: anatomy from smooth-blended shapes, then carved stripes and fur.
//   gcc -O3 -march=native -ffast-math -fopenmp -o /tmp/tiger tools/props/tiger_sculpt.c -lm && /tmp/tiger /tmp/tiger 0.009
// Writes <out>.grid (floats) for tiger_make.py; "/tmp/tiger <out> points" colours the points in <out>.pts.
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef struct { float x, y, z; } V;
static inline V v(float x, float y, float z) { return (V){x, y, z}; }
static inline float mx(float a, float b) { return a > b ? a : b; }
static inline float mn(float a, float b) { return a < b ? a : b; }
static inline float cl(float x) { return x < 0 ? 0 : x > 1 ? 1 : x; }
static inline float ss(float a, float b, float x) { x = cl((x - a) / (b - a)); return x * x * (3 - 2 * x); }
static inline float smin(float a, float b, float k) { float h = cl(.5f + .5f * (b - a) / k); return b * (1 - h) + a * h - k * h * (1 - h); }
static inline float smax(float a, float b, float k) { return -smin(-a, -b, k); }
static inline float ell(V p, V c, V r) {
	float x = (p.x - c.x) / r.x, y = (p.y - c.y) / r.y, z = (p.z - c.z) / r.z;
	float k0 = sqrtf(x * x + y * y + z * z), k1 = sqrtf(x * x / (r.x * r.x) + y * y / (r.y * r.y) + z * z / (r.z * r.z));
	return k0 * (k0 - 1) / mx(k1, 1e-6f);
}
static inline float cone(V p, V a, V b, float r0, float r1) {      // capsule with two radii
	V d = v(b.x - a.x, b.y - a.y, b.z - a.z), q = v(p.x - a.x, p.y - a.y, p.z - a.z);
	float h = cl((q.x * d.x + q.y * d.y + q.z * d.z) / (d.x * d.x + d.y * d.y + d.z * d.z)); V e = v(q.x - h * d.x, q.y - h * d.y, q.z - h * d.z);
	return sqrtf(e.x * e.x + e.y * e.y + e.z * e.z) - (r0 + (r1 - r0) * h);
}
static uint32_t H(int x, int y, int z) { uint32_t h = x * 374761393u + y * 668265263u + z * 2147483647u; h = (h ^ h >> 13) * 1274126177u; return h ^ h >> 16; }
static float ns(float x, float y, float z) {
	int X = floorf(x), Y = floorf(y), Z = floorf(z); x -= X; y -= Y; z -= Z; x = x * x * (3 - 2 * x); y = y * y * (3 - 2 * y); z = z * z * (3 - 2 * z); float r = 0;
	for (int i = 0; i < 8; i++) r += (H(X + (i & 1), Y + (i >> 1 & 1), Z + (i >> 2)) & 65535) / 65535.f * (i & 1 ? x : 1 - x) * (i & 2 ? y : 1 - y) * (i & 4 ? z : 1 - z);
	return r;
}

static void paw(float *d, V q, float x, float z, float s) {         // four toes, pads and claws
	*d = smin(*d, ell(q, v(x, .085f * s, z), v(.135f * s, .085f * s, .17f * s)), .05f);
	for (int i = 0; i < 4; i++) {
		float t = (i - 1.5f), tx = x + t * .066f * s, tz = z + (.145f - .02f * t * t) * s;
		*d = smin(*d, ell(q, v(tx, .062f * s, tz), v(.041f * s, .058f * s, .085f * s)), .014f);
		*d = smin(*d, cone(q, v(tx, .055f * s, tz + .07f * s), v(tx, .018f * s, tz + .108f * s), .014f * s, .003f), .006f);
	}
}

static float body(V p) {
	V q = v(fabsf(p.x), p.y, p.z); float d;
	// hindquarters, loin, ribs, chest
	d = ell(p, v(0, .47f, -.46f), v(.46f, .43f, .44f));
	d = smin(d, cone(p, v(0, .55f, -.46f), v(0, 1.06f, -.02f), .36f, .335f), .16f);
	d = smin(d, ell(p, v(0, 1.0f, .12f), v(.335f, .42f, .30f)), .12f);
	d = smin(d, ell(q, v(.10f, 1.0f, .34f), v(.17f, .27f, .14f)), .07f);                      // breast muscles
	d = smin(d, cone(p, v(0, 1.22f, -.12f), v(0, 1.50f, .14f), .2f, .2f), .12f);               // withers
	// haunch, knee, hock, hind paw
	d = smin(d, ell(q, v(.36f, .44f, -.36f), v(.215f, .37f, .40f)), .06f);
	d = smin(d, cone(q, v(.42f, .52f, -.22f), v(.44f, .34f, .06f), .17f, .12f), .06f);
	d = smin(d, cone(q, v(.44f, .30f, .06f), v(.43f, .10f, -.16f), .095f, .075f), .05f);
	paw(&d, q, .45f, .10f, .92f);
	// shoulder blade, upper arm, elbow, foreleg, wrist
	d = smin(d, ell(q, v(.265f, 1.12f, .10f), v(.15f, .30f, .20f)), .07f);
	d = smin(d, cone(q, v(.27f, 1.02f, .24f), v(.255f, .72f, .20f), .155f, .125f), .06f);
	d = smin(d, ell(q, v(.255f, .69f, .13f), v(.085f, .11f, .09f)), .05f);
	d = smin(d, cone(q, v(.245f, .72f, .27f), v(.215f, .32f, .42f), .122f, .088f), .06f);
	d = smin(d, cone(q, v(.215f, .32f, .42f), v(.21f, .12f, .46f), .088f, .088f), .04f);
	paw(&d, q, .21f, .56f, 1.0f);
	// tail: round the left side, over the paw, tip up
	static const V T[] = {{0, .2f, -.86f}, {.32f, .1f, -.92f}, {.62f, .085f, -.68f}, {.78f, .085f, -.28f}, {.80f, .085f, .10f}, {.70f, .085f, .42f}, {.50f, .085f, .62f}, {.42f, .13f, .74f}};
	float t = 9; for (int i = 0; i < 7; i++) t = smin(t, cone(p, T[i], T[i + 1], .095f - .003f * i, .092f - .003f * i), .04f);
	d = smin(d, t, .03f);
	// neck
	d = smin(d, cone(p, v(0, 1.24f, .12f), v(0, 1.62f, .30f), .27f, .235f), .1f);
	return d;
}

static float head(V p) {                            // drawn at life size, then enlarged a little
	const float k = 1.1f; p = v(p.x / k, (p.y - 1.62f) / k + 1.62f, (p.z - .3f) / k + .3f);
	V q = v(fabsf(p.x), p.y, p.z); float d;
	d = ell(p, v(0, 1.80f, .34f), v(.245f, .225f, .27f));                                        // skull
	d = smin(d, ell(q, v(.17f, 1.70f, .40f), v(.115f, .135f, .15f)), .06f);                      // cheekbones
	d = smin(d, ell(q, v(.250f, 1.64f, .25f), v(.105f, .20f, .10f)), .05f);                       // ruff
	d = smin(d, ell(q, v(.16f, 1.50f, .32f), v(.10f, .12f, .10f)), .05f);
	d = smin(d, cone(p, v(0, 1.865f, .47f), v(0, 1.752f, .725f), .070f, .054f), .05f);           // nose bridge
	d = smin(d, ell(q, v(.118f, 1.902f, .505f), v(.082f, .030f, .05f)), .03f);                   // brows
	d = smin(d, ell(q, v(.064f, 1.660f, .665f), v(.074f, .060f, .105f)), .03f);                  // whisker pads
	d = smin(d, ell(p, v(0, 1.572f, .625f), v(.09f, .055f, .115f)), .03f);                       // chin
	d = smin(d, cone(q, v(.10f, 1.56f, .42f), v(.05f, 1.555f, .60f), .06f, .05f), .05f);         // jaw
	// eyes: socket, ball, lids
	d = smax(d, -ell(q, v(.118f, 1.826f, .588f), v(.062f, .046f, .062f)), .014f);
	float eye = ell(q, v(.116f, 1.824f, .522f), v(.050f, .050f, .050f)); eye = smax(eye, -ell(q, v(.112f, 1.826f, .575f), v(.014f, .017f, .014f)), .003f);
	d = mn(d, eye);
	d = smin(d, cone(q, v(.056f, 1.826f, .592f), v(.108f, 1.868f, .572f), .010f, .012f), .008f);
	d = smin(d, cone(q, v(.108f, 1.868f, .572f), v(.182f, 1.860f, .505f), .012f, .012f), .010f);
	d = smin(d, cone(q, v(.052f, 1.808f, .600f), v(.112f, 1.783f, .575f), .008f, .008f), .008f);
	d = smin(d, cone(q, v(.112f, 1.783f, .575f), v(.182f, 1.850f, .508f), .008f, .008f), .010f);
	// nose leather, nostrils, lip split, mouth
	d = smin(d, ell(p, v(0, 1.733f, .772f), v(.066f, .032f, .034f)), .010f);
	d = smin(d, cone(p, v(0, 1.73f, .785f), v(0, 1.69f, .782f), .02f, .012f), .012f);
	d = smax(d, -ell(q, v(.031f, 1.724f, .806f), v(.016f, .011f, .022f)), .008f);
	d = smax(d, -cone(p, v(0, 1.70f, .80f), v(0, 1.632f, .785f), .006f, .007f), .012f);
	d = smax(d, -cone(q, v(0, 1.630f, .79f), v(.085f, 1.597f, .72f), .008f, .010f), .012f);
	d = smax(d, -cone(q, v(.085f, 1.597f, .72f), v(.145f, 1.612f, .58f), .010f, .006f), .014f);
	d = smin(d, cone(q, v(.056f, 1.625f, .742f), v(.054f, 1.567f, .748f), .0115f, .003f), .003f);  // upper fangs over the lip
	for (int i = 0; i < 3; i++) for (int k = 0; k < 4; k++)                                      // whisker roots
		d = smax(d, -ell(q, v(.075f + .022f * k, 1.688f - .024f * i - .003f * k, .775f - .012f * k * k - .010f * k), v(.0045f, .0045f, .02f)), .004f);
	// ears: round, cupped, furry inside
	float e = ell(q, v(.200f, 1.985f, .23f), v(.084f, .088f, .055f)); e = smax(e, -ell(q, v(.200f, 1.992f, .282f), v(.056f, .060f, .046f)), .012f);
	d = smin(d, e, .035f);
	return d * k;
}

static inline float headness(V p) { return ss(1.42f, 1.62f, p.y + .35f * (p.z - .2f)); }
static inline void polar(V p, float *r, float *a) { const float k = 1.1f; p = v(p.x / k, (p.y - 1.62f) / k + 1.62f, (p.z - .3f) / k + .3f); float X = p.x, Y = p.y - 1.72f; *r = sqrtf(X * X + Y * Y + .25f * (p.z - .78f) * (p.z - .78f)); *a = atan2f(X, Y); }

static float stripes(V p) {                          // 1 inside a stripe
	float w = ns(p.x * 4 + 7, p.y * 4, p.z * 4) - .5f, w2 = ns(p.x * 9, p.y * 9 + 3, p.z * 9) - .5f, h = headness(p), ax = fabsf(p.x);
	// body: bands climbing towards the spine, broken and pointed, clean chest
	float s = p.y * 1.0f + p.z * .28f - ax * .30f; float b = sinf(s * 31.f + w * 5.5f + w2 * 1.2f);
	float wide = .30f + .5f * ss(.32f, .02f, ax) * ss(-.1f, .25f, p.z) + .25f * (ns(p.x * 5, p.y * 7 + 9, p.z * 5) - .3f);
	b = ss(wide, wide + .16f, b);
	b *= 1 - ss(.13f, .02f, ax) * ss(.05f, .2f, p.z) * ss(1.5f, 1.3f, p.y);
	b *= ss(.17f, .24f, p.y + ss(.55f, .62f, ax) * 1.f);                 // paws stay plain, the tail keeps its rings
	// tail rings
	if (ax > .52f && p.y < .2f) b = ss(.1f, .3f, sinf(atan2f(p.z + .15f, p.x) * 17.f + w));
	// head: arcs round the face, a mark between the brows
	float r, a; polar(p, &r, &a); float aa = fabsf(a); float g = sinf(r * 62.f + w * 3.f + .6f * cosf(a * 2));
	float hs = ss(.25f, .45f, g - .35f * ss(.75f, .4f, fabsf(sinf(aa * 3.1f + .5f)))) * ss(.17f, .22f, r) * (1 - ss(2.55f, 2.9f, aa));
	hs *= 1 - ss(.74f, .80f, p.z);
	return b * (1 - h) + hs * h;
}
static float fur(V p) {
	float h = headness(p), r, a; polar(p, &r, &a);
	float f = ns(p.x * 62, p.y * 13 + ns(p.x * 6, p.y * 6, p.z * 6) * 3, p.z * 62) * .65f + ns(p.x * 120, p.y * 26, p.z * 120) * .35f;
	float g = ns(a * 21, r * 14, 3) * .6f + ns(a * 44, r * 26, 8) * .4f;
	float k = f * (1 - h) + g * h; return k - .5f;
}
static float full(V p) {
	float d = mn(9, smin(body(p), head(p), .05f));
	if (fabsf(d) > .05f) return d;
	float h = headness(p), r, a; polar(p, &r, &a);
	float face = h * ss(.20f, .10f, r);                                   // nose, lips and eyes stay smooth
	float eye = ss(.10f, .06f, sqrtf((fabsf(p.x) - .128f) * (fabsf(p.x) - .128f) + (p.y - 1.845f) * (p.y - 1.845f))) * h;
	float amp = (.011f + .014f * ss(.2f, .32f, r) * h * ss(1.8f, 1.6f, p.y)) * (1 - face) * (1 - eye) * ss(.05f, .2f, p.y);
	d -= fur(p) * amp;
	float mus = ns(p.x * 7 + 2, p.y * 6, p.z * 7) - .5f; d -= mus * .012f * (1 - h);
	d += stripes(p) * .0065f * (1 - eye);
	return d;
}

int main(int n, char **a) {
	char f[256];
	if (!strcmp(a[2], "points")) {                                       // x y z nx ny nz -> stripe, occlusion, edge wear
		sprintf(f, "%s.pts", a[1]); FILE *i = fopen(f, "rb"); int32_t N; fread(&N, 4, 1, i); float *P = malloc(N * 24), *O = malloc(N * 12); fread(P, 24, N, i); fclose(i);
		#pragma omp parallel for schedule(dynamic, 512)
		for (int k = 0; k < N; k++) {
			float *q = P + k * 6; V p = v(q[0], q[1], q[2]); float o = 0, w = .5f, e = 0;
			for (int j = 1; j <= 6; j++) { float t = .012f * j * j * .8f + .004f; float d = full(v(p.x + q[3] * t, p.y + q[4] * t, p.z + q[5] * t)); d = mn(d, p.y + q[4] * t + .0f); o += w * cl((t - d) / t); w *= .8f; }
			e = full(v(p.x - q[3] * .02f, p.y - q[4] * .02f, p.z - q[5] * .02f)) / .02f + 1;       // thin or sharp places wear shiny
			O[k * 3] = stripes(p) * (1 - ss(.075f, .045f, sqrtf((fabsf(p.x) - .128f) * (fabsf(p.x) - .128f) + (p.y - 1.845f) * (p.y - 1.845f))) * headness(p)); O[k * 3 + 1] = cl(1 - o * .55f); O[k * 3 + 2] = cl(e);
		}
		sprintf(f, "%s.col", a[1]); i = fopen(f, "wb"); fwrite(O, 12, N, i); fclose(i); return 0;
	}
	float s = atof(a[2]); float lo[3] = {-.75f, -.02f, -1.1f}, hi[3] = {1.0f, 2.16f, .95f}; int g[3];
	for (int k = 0; k < 3; k++) g[k] = (hi[k] - lo[k]) / s + 1;
	float *D = malloc((size_t)g[0] * g[1] * g[2] * 4);
	#pragma omp parallel for schedule(dynamic, 2)
	for (int x = 0; x < g[0]; x++) for (int y = 0; y < g[1]; y++) for (int z = 0; z < g[2]; z++)
		{ V p = v(lo[0] + x * s, lo[1] + y * s, lo[2] + z * s); D[((size_t)x * g[1] + y) * g[2] + z] = smax(full(p), -p.y, .004f); }
	sprintf(f, "%s.grid", a[1]); FILE *o = fopen(f, "wb"); fwrite(g, 4, 3, o); fwrite(lo, 4, 3, o); fwrite(&s, 4, 1, o); fwrite(D, 4, (size_t)g[0] * g[1] * g[2], o); fclose(o);
	return 0;
}
