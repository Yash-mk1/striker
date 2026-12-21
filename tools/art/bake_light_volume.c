// Light-volume bake (graphics loop: baked lighting). Reads a voxel occupancy grid, writes per-voxel
//   R = sky openness: cosine-weighted share of the upper hemisphere that sees open sky
//   G = near occlusion: share of directions with nothing within 1.6 m (contact darkening in corners)
// Build: gcc -O3 -march=native -o /tmp/bake_light tools/art/bake_light_volume.c -lm
// Run:   /tmp/bake_light occ.bin nx ny nz voxel out.bin outny     (driven by tools/art/bake_light_volume.py)
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

static int NX, NY, NZ;
static float VOX;
static uint8_t *occ;

static inline int solid(float x, float y, float z) {
	if (y < 0.0f) return 1;
	int i = (int)floorf(x / VOX), j = (int)floorf(y / VOX), k = (int)floorf(z / VOX);
	if (j >= NY) return 0;                       // above everything: open sky
	if (i < 0 || k < 0 || i >= NX || k >= NZ) return 1;   // outside the map: the town goes on (blocked)
	return occ[((size_t)j * NZ + k) * NX + i];
}

static int march(float x, float y, float z, float dx, float dy, float dz, float maxd) {
	float step = VOX * 0.45f;
	for (float t = step; t < maxd; t += step) {
		float px = x + dx * t, py = y + dy * t, pz = z + dz * t;
		if (py >= NY * VOX) return 0;
		if (solid(px, py, pz)) return 1;
	}
	return 0;
}

int main(int argc, char **argv) {
	if (argc < 8) { fprintf(stderr, "usage\n"); return 1; }
	NX = atoi(argv[2]); NY = atoi(argv[3]); NZ = atoi(argv[4]); VOX = atof(argv[5]);
	int OUTNY = atoi(argv[7]);
	size_t n = (size_t)NX * NY * NZ;
	occ = malloc(n);
	FILE *f = fopen(argv[1], "rb");
	if (fread(occ, 1, n, f) != n) { fprintf(stderr, "short read\n"); return 1; }
	fclose(f);
	// Direction sets: 64 cosine-weighted hemisphere directions (golden spiral) and 26 neighbourhood dirs.
	const int HN = 64;
	float hd[64][3];
	for (int s = 0; s < HN; s++) {
		float u = (s + 0.5f) / HN;
		float r = sqrtf(u), phi = s * 2.399963f;
		hd[s][0] = r * cosf(phi); hd[s][2] = r * sinf(phi); hd[s][1] = sqrtf(1.0f - u);
	}
	float nd[26][3]; int nn = 0;
	for (int a = -1; a <= 1; a++) for (int b = -1; b <= 1; b++) for (int c = -1; c <= 1; c++) {
		if (!a && !b && !c) continue;
		float l = sqrtf(a * a + b * b + c * c);
		nd[nn][0] = a / l; nd[nn][1] = b / l; nd[nn][2] = c / l; nn++;
	}
	uint8_t *out = calloc((size_t)NX * OUTNY * NZ * 2, 1);
	for (int j = 0; j < OUTNY; j++) {
		for (int k = 0; k < NZ; k++) for (int i = 0; i < NX; i++) {
			float x = (i + 0.5f) * VOX, y = (j + 0.5f) * VOX, z = (k + 0.5f) * VOX;
			size_t o = (((size_t)j * NZ + k) * NX + i) * 2;
			if (occ[((size_t)j * NZ + k) * NX + i]) { out[o] = 0; out[o + 1] = 0; continue; }
			int sky = 0;
			for (int s = 0; s < HN; s++) sky += !march(x, y, z, hd[s][0], hd[s][1], hd[s][2], 60.0f);
			int open = 0;
			for (int s = 0; s < nn; s++) open += !march(x, y, z, nd[s][0], nd[s][1], nd[s][2], 1.6f);
			out[o] = (uint8_t)(255.0f * sky / HN);
			out[o + 1] = (uint8_t)(255.0f * open / nn);
		}
		fprintf(stderr, "layer %d/%d\n", j + 1, OUTNY);
	}
	f = fopen(argv[6], "wb");
	fwrite(out, 1, (size_t)NX * OUTNY * NZ * 2, f);
	fclose(f);
	return 0;
}
