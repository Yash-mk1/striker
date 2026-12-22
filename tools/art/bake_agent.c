// Agent texture bake: for every texel of a character's paint, where it sits on the body and how much light
// reaches it (ambient occlusion, bind pose). Uses the ray tracer in bake_bounce.c.
// Build: gcc -O3 -march=native -ffast-math -fopenmp -o /tmp/bake_agent tools/art/bake_agent.c -lm
// Run by tools/art/make_agent_maps.py: bake_agent tris.bin out.bin size rays
#define main bounce_main
#include "bake_bounce.c"
#undef main

typedef struct { V p[3], n[3]; float uv[3][2]; float id; } In;     // 25 floats

int main(int argc, char **a) {
	FILE *f = fopen(a[1], "rb"); fseek(f, 0, SEEK_END); nT = ftell(f) / 100; rewind(f);
	In *in = malloc((size_t)nT * 100); if (fread(in, 100, nT, f) != (size_t)nT) return 1; fclose(f);
	int S = atoi(a[3]), rays = atoi(a[4]);
	Tri *src = malloc(sizeof(Tri) * nT);
	cen = malloc(12L * nT); blo = malloc(12L * nT); bhi = malloc(12L * nT); ord = malloc(4L * nT);
	for (int i = 0; i < nT; i++) {
		src[i].a = in[i].p[0]; src[i].e1 = sub(in[i].p[1], in[i].p[0]); src[i].e2 = sub(in[i].p[2], in[i].p[0]);
		for (int k = 0; k < 3; k++) {
			float q[3]; for (int j = 0; j < 3; j++) q[j] = ((float *)&in[i].p[j])[k];
			float l = fminf(q[0], fminf(q[1], q[2])), h = fmaxf(q[0], fmaxf(q[1], q[2]));
			blo[i][k] = l - 1e-5f; bhi[i][k] = h + 1e-5f; cen[i][k] = (l + h) / 2;
		}
		ord[i] = i;
	}
	N = malloc(sizeof(Node) * 2 * nT); nN = 1; build(0, 0, nT);
	T = malloc(sizeof(Tri) * nT); for (int i = 0; i < nT; i++) T[i] = src[ord[i]];
	float *out = calloc((size_t)S * S * 6, 4);                        // ao, x, y, z, covered, texel size (m)
	#pragma omp parallel for schedule(dynamic, 32)
	for (int i = 0; i < nT; i++) {
		In *t = &in[i];
		float ux[3], uy[3]; for (int j = 0; j < 3; j++) { ux[j] = t->uv[j][0] * S - .5f; uy[j] = t->uv[j][1] * S - .5f; }
		float den = (uy[1] - uy[2]) * (ux[0] - ux[2]) + (ux[2] - ux[1]) * (uy[0] - uy[2]); if (fabsf(den) < 1e-9f) continue;
		V c = cross(sub(t->p[1], t->p[0]), sub(t->p[2], t->p[0])); float dens = sqrtf(sqrtf(dot(c, c)) / fabsf(den));
		int x0 = fmaxf(0, floorf(fminf(ux[0], fminf(ux[1], ux[2])))), x1 = fminf(S - 1, ceilf(fmaxf(ux[0], fmaxf(ux[1], ux[2]))));
		int y0 = fmaxf(0, floorf(fminf(uy[0], fminf(uy[1], uy[2])))), y1 = fminf(S - 1, ceilf(fmaxf(uy[0], fmaxf(uy[1], uy[2]))));
		for (int y = y0; y <= y1; y++) for (int x = x0; x <= x1; x++) {
			float l0 = ((uy[1] - uy[2]) * (x - ux[2]) + (ux[2] - ux[1]) * (y - uy[2])) / den, l1 = ((uy[2] - uy[0]) * (x - ux[2]) + (ux[0] - ux[2]) * (y - uy[2])) / den, l2 = 1 - l0 - l1;
			if (l0 < -.02f || l1 < -.02f || l2 < -.02f) continue;
			V p = add(add(mul(t->p[0], l0), mul(t->p[1], l1)), mul(t->p[2], l2)), n = norm(add(add(mul(t->n[0], l0), mul(t->n[1], l1)), mul(t->n[2], l2)));
			uint32_t s = (uint32_t)(x * 73856093u ^ y * 19349663u) | 1; rnd(&s); rnd(&s); rnd(&s);
			V o = add(p, mul(n, 4e-3f)); float sum = 0;
			for (int r = 0; r < rays; r++) {
				float u1 = 2 * (r + rnd(&s)) / rays - 1, ph = 2.399963f * r + 6.2832f * rnd(&s) * .2f, q = sqrtf(1 - u1 * u1), tt;
				V d = norm(add(n, v(q * cosf(ph) * .999f, u1 * .999f, q * sinf(ph) * .999f)));
				int h = trace(o, d, .3f, 0, &tt); sum += h < 0 ? 1 : fminf(1, tt / .3f) * .8f;
			}
			float *w = out + 6 * ((size_t)y * S + x); w[0] = sum / rays; w[1] = p.x; w[2] = p.y; w[3] = p.z; w[4] = 1; w[5] = dens;
		}
	}
	f = fopen(a[2], "wb"); fwrite(out, 24, (size_t)S * S, f); fclose(f);
	return 0;
}
