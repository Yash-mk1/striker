// Bounce-light bake: path traces sunlight and sky light through the map's real triangles.
// For every open 0.5 m voxel: the average light arriving off sunlit / sky-lit / glowing surfaces (not the sun
// or the sky themselves: the engine adds those), how much open sky it sees, and how boxed in it is. Backface-heavy voxels are inside walls and marked invalid.
// Build: gcc -O3 -march=native -ffast-math -fopenmp -o /tmp/bake_bounce tools/art/bake_bounce.c -lm
// Run by tools/art/bake_bounce.py.
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { float x, y, z; } V;
static inline V v(float x, float y, float z) { return (V){x, y, z}; }
static inline V sub(V a, V b) { return v(a.x - b.x, a.y - b.y, a.z - b.z); }
static inline V add(V a, V b) { return v(a.x + b.x, a.y + b.y, a.z + b.z); }
static inline V mul(V a, float s) { return v(a.x * s, a.y * s, a.z * s); }
static inline V had(V a, V b) { return v(a.x * b.x, a.y * b.y, a.z * b.z); }
static inline float dot(V a, V b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static inline V cross(V a, V b) { return v(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x); }
static inline V norm(V a) { return mul(a, 1.0f / sqrtf(dot(a, a) + 1e-20f)); }

typedef struct { V a, e1, e2, n, alb, emi; } Tri;
typedef struct { float lo[3], hi[3]; int left, count; } Node;   // count > 0: leaf, left = first triangle
static Tri *T; static int nT;
static Node *N; static int nN;
static float (*cen)[3], (*blo)[3], (*bhi)[3];
static int *ord;

static void build(int node, int a, int b) {
	Node *n = &N[node];
	float clo[3], chi[3];
	for (int k = 0; k < 3; k++) { n->lo[k] = clo[k] = 1e9f; n->hi[k] = chi[k] = -1e9f; }
	for (int i = a; i < b; i++) for (int k = 0; k < 3; k++) {
		int t = ord[i];
		if (blo[t][k] < n->lo[k]) n->lo[k] = blo[t][k];
		if (bhi[t][k] > n->hi[k]) n->hi[k] = bhi[t][k];
		if (cen[t][k] < clo[k]) clo[k] = cen[t][k];
		if (cen[t][k] > chi[k]) chi[k] = cen[t][k];
	}
	n->left = a; n->count = b - a;
	if (b - a <= 4) return;
	float best = 1e30f; int bax = -1, bbin = 0;
	for (int ax = 0; ax < 3; ax++) {                       // binned surface-area heuristic
		float w = chi[ax] - clo[ax];
		if (w < 1e-6f) continue;
		enum { B = 16 };
		float l[B][3], h[B][3]; int c[B] = {0};
		for (int q = 0; q < B; q++) for (int k = 0; k < 3; k++) { l[q][k] = 1e9f; h[q][k] = -1e9f; }
		for (int i = a; i < b; i++) {
			int t = ord[i], q = (int)((cen[t][ax] - clo[ax]) / w * B); if (q > B - 1) q = B - 1;
			c[q]++;
			for (int k = 0; k < 3; k++) { if (blo[t][k] < l[q][k]) l[q][k] = blo[t][k]; if (bhi[t][k] > h[q][k]) h[q][k] = bhi[t][k]; }
		}
		float ra[B]; int rc[B]; float x[3] = {1e9f, 1e9f, 1e9f}, y[3] = {-1e9f, -1e9f, -1e9f}; int cc = 0;
		for (int q = B - 1; q > 0; q--) {
			cc += c[q]; for (int k = 0; k < 3; k++) { x[k] = fminf(x[k], l[q][k]); y[k] = fmaxf(y[k], h[q][k]); }
			float d0 = y[0] - x[0], d1 = y[1] - x[1], d2 = y[2] - x[2];
			rc[q] = cc; ra[q] = cc ? d0 * d1 + d1 * d2 + d2 * d0 : 0;
		}
		for (int k = 0; k < 3; k++) { x[k] = 1e9f; y[k] = -1e9f; } cc = 0;
		for (int q = 0; q < B - 1; q++) {
			cc += c[q]; for (int k = 0; k < 3; k++) { x[k] = fminf(x[k], l[q][k]); y[k] = fmaxf(y[k], h[q][k]); }
			float d0 = y[0] - x[0], d1 = y[1] - x[1], d2 = y[2] - x[2];
			if (!cc || !rc[q + 1]) continue;
			float s = (d0 * d1 + d1 * d2 + d2 * d0) * cc + ra[q + 1] * rc[q + 1];
			if (s < best) { best = s; bax = ax; bbin = q; }
		}
	}
	if (bax < 0) return;
	float w = chi[bax] - clo[bax]; int i = a, j = b - 1;
	while (i <= j) {
		int q = (int)((cen[ord[i]][bax] - clo[bax]) / w * 16); if (q > 15) q = 15;
		if (q <= bbin) i++; else { int t = ord[i]; ord[i] = ord[j]; ord[j--] = t; }
	}
	if (i == a || i == b) return;
	int L = nN; nN += 2;
	n->left = L; n->count = 0;
	build(L, a, i); build(L + 1, i, b);
}

static inline float slab(const Node *n, const float *o, const float *inv, float tmax) {
	float t0 = 0, t1 = tmax;
	for (int k = 0; k < 3; k++) {
		float a = (n->lo[k] - o[k]) * inv[k], b = (n->hi[k] - o[k]) * inv[k];
		t0 = fmaxf(t0, fminf(a, b)); t1 = fminf(t1, fmaxf(a, b));
	}
	return t0 <= t1 ? t0 : 1e30f;
}

static int trace(V o, V d, float tmax, int any, float *tout) {
	float oo[3] = {o.x, o.y, o.z}, inv[3] = {1 / (fabsf(d.x) < 1e-9f ? 1e-9f : d.x), 1 / (fabsf(d.y) < 1e-9f ? 1e-9f : d.y), 1 / (fabsf(d.z) < 1e-9f ? 1e-9f : d.z)};
	int st[64], sp = 0, hit = -1; st[sp++] = 0;
	while (sp) {
		Node *n = &N[st[--sp]];
		if (slab(n, oo, inv, tmax) > 1e29f) continue;
		if (n->count) {
			for (int i = n->left; i < n->left + n->count; i++) {
				Tri *t = &T[i];
				V p = cross(d, t->e2); float det = dot(t->e1, p);
				if (fabsf(det) < 1e-9f) continue;
				float id = 1 / det; V s = sub(o, t->a);
				float u = dot(s, p) * id; if (u < 0 || u > 1) continue;
				V q = cross(s, t->e1); float w = dot(d, q) * id; if (w < 0 || u + w > 1) continue;
				float tt = dot(t->e2, q) * id;
				if (tt > 1e-4f && tt < tmax) { tmax = tt; hit = i; if (any) return hit; }
			}
		} else {
			float a = slab(&N[n->left], oo, inv, tmax), b = slab(&N[n->left + 1], oo, inv, tmax);
			if (a < b) { if (b < 1e29f) st[sp++] = n->left + 1; st[sp++] = n->left; }
			else { if (a < 1e29f) st[sp++] = n->left; if (b < 1e29f) st[sp++] = n->left + 1; }
		}
	}
	*tout = tmax;
	return hit;
}

static inline float rnd(uint32_t *s) { *s ^= *s << 13; *s ^= *s >> 17; *s ^= *s << 5; return (*s >> 8) * (1.0f / 16777216.0f); }

int main(int c, char **a) {
	// in.bin out.bin nx ny nz vox x0 z0  sunx suny sunz  sr sg sb  skyr skyg skyb  rays  voxel_height mask.bin
	FILE *f = fopen(a[1], "rb"); fseek(f, 0, SEEK_END); nT = ftell(f) / 60; rewind(f);
	float *raw = malloc((size_t)nT * 60); if (fread(raw, 60, nT, f) != (size_t)nT) return 1; fclose(f);
	int nx = atoi(a[3]), ny = atoi(a[4]), nz = atoi(a[5]); float vox = atof(a[6]), x0 = atof(a[7]), z0 = atof(a[8]);
	V sun = norm(v(atof(a[9]), atof(a[10]), atof(a[11]))), sc = v(atof(a[12]), atof(a[13]), atof(a[14])), sky = v(atof(a[15]), atof(a[16]), atof(a[17]));
	int rays = atoi(a[18]); float vh = atof(a[19]);
	uint8_t *mask = malloc((size_t)nx * ny * nz); f = fopen(a[20], "rb"); if (fread(mask, 1, (size_t)nx * ny * nz, f) == 0) return 1; fclose(f);
	Tri *src = malloc(sizeof(Tri) * nT);
	cen = malloc(12L * nT); blo = malloc(12L * nT); bhi = malloc(12L * nT); ord = malloc(4L * nT);
	for (int i = 0; i < nT; i++) {
		float *r = raw + i * 15; V p = v(r[0], r[1], r[2]), q = v(r[3], r[4], r[5]), w = v(r[6], r[7], r[8]);
		src[i].a = p; src[i].e1 = sub(q, p); src[i].e2 = sub(w, p); src[i].n = norm(cross(src[i].e2, src[i].e1));   // Godot winds clockwise
		src[i].alb = v(fminf(r[9], .9f), fminf(r[10], .9f), fminf(r[11], .9f)); src[i].emi = v(r[12], r[13], r[14]);
		for (int k = 0; k < 3; k++) { float l = fminf(r[k], fminf(r[3 + k], r[6 + k])), h = fmaxf(r[k], fmaxf(r[3 + k], r[6 + k])); blo[i][k] = l - 1e-4f; bhi[i][k] = h + 1e-4f; cen[i][k] = (l + h) / 2; }
		ord[i] = i;
	}
	N = malloc(sizeof(Node) * 2 * nT); nN = 1; build(0, 0, nT);
	T = malloc(sizeof(Tri) * nT); for (int i = 0; i < nT; i++) T[i] = src[ord[i]];
	float *out = calloc((size_t)nx * ny * nz * 6, 4);
	#pragma omp parallel for schedule(dynamic, 1)
	for (int k = 0; k < nz; k++) for (int j = 0; j < ny; j++) for (int i = 0; i < nx; i++) {
		if (!mask[((size_t)j * nz + k) * nx + i]) continue;
		uint32_t s = (uint32_t)(k * 73856093u ^ j * 19349663u ^ i * 83492791u) | 1; rnd(&s); rnd(&s);
		V o = v(x0 + (i + .5f) * vox, (j + .5f) * vh, z0 + (k + .5f) * vox), sum = v(0, 0, 0); int back = 0; float open = 0, near = 0, up = 0; float off = rnd(&s);
		for (int r = 0; r < rays; r++) {
			if (r == 24 && back > 9) break;
			int g = (r * 37) % rays;                              // golden spiral over the sphere, visited out of order
			float y = 1 - 2 * (g + .5f) / rays, ph = (g + off) * 2.399963f, rr = sqrtf(1 - y * y);
			V d = v(rr * cosf(ph), y, rr * sinf(ph)), p = o, th = v(1, 1, 1);
			for (int b = 0; b < 4; b++) {
				float t; int h = trace(p, d, 400, 0, &t);
				if (!b) { if (d.y > 0) { up += d.y; if (h < 0) open += d.y; } if (h >= 0 && t < 1.2f) near += 1 - t / 1.2f; }
				if (h < 0) { if (b) sum = add(sum, had(th, sky)); break; }
				Tri *q = &T[h];
				if (dot(d, q->n) > 0) { if (!b) back++; break; }
				V hp = add(add(p, mul(d, t)), mul(q->n, 2e-3f));
				V em = v(fminf(q->emi.x, 3), fminf(q->emi.y, 3), fminf(q->emi.z, 3));
				sum = add(sum, had(th, em));
				th = had(th, q->alb);
				float nl = dot(q->n, sun), tt;
				if (nl > 0 && trace(hp, sun, 400, 1, &tt) < 0) sum = add(sum, mul(had(th, sc), nl));
				if (b == 3) break;
				float u1 = 2 * rnd(&s) - 1, pp = 6.2831853f * rnd(&s), q1 = sqrtf(1 - u1 * u1);   // cosine-weighted bounce
				d = norm(add(q->n, v(q1 * cosf(pp) * .999f, u1 * .999f, q1 * sinf(pp) * .999f))); p = hp;
			}
		}
		float *w = out + 6 * (((size_t)j * nz + k) * nx + i);
		if (back <= rays / 5 && back <= 9 + rays / 8) { w[0] = sum.x / rays; w[1] = sum.y / rays; w[2] = sum.z / rays; w[3] = 1; w[4] = open / fmaxf(up, 1e-3f); w[5] = near / rays; }
	}
	f = fopen(a[2], "wb"); fwrite(out, 24, (size_t)nx * ny * nz, f); fclose(f);
	return 0;
}
