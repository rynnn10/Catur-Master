package com.riyan.caturmaster;

import java.util.ArrayList;
import java.util.List;

/** Model bidak dibuat dari kode (tanpa file 3D). Vertex = posisi xyz + normal xyz. */
final class Meshes {
  static final float[] HEIGHT = {0, 0.82f, 1.05f, 1.2f, 0.9f, 1.4f, 1.56f};
  private static final int SIDES = 32;

  private final ArrayList<Float> v = new ArrayList<>();

  private void vertex(float x, float y, float z, float nx, float ny, float nz) {
    v.add(x); v.add(y); v.add(z); v.add(nx); v.add(ny); v.add(nz);
  }

  private float[] done() {
    float[] a = new float[v.size()];
    for (int i = 0; i < a.length; i++) a[i] = v.get(i);
    return a;
  }

  /** Benda putar dari profil pasangan (jari-jari, tinggi). Sudut tajam tetap tajam. */
  private void lathe(float ox, float oz, float... p) {
    int n = p.length / 2 - 1;
    float[][] normal = new float[n][];
    for (int i = 0; i < n; i++) {
      float dr = p[2 * i + 2] - p[2 * i], dy = p[2 * i + 3] - p[2 * i + 1];
      float len = (float) Math.hypot(dr, dy);
      normal[i] = len == 0 ? new float[] {0, 1} : new float[] {dy / len, -dr / len};
    }
    for (int i = 0; i < n; i++) {
      float[] a = smooth(normal, i, i - 1), b = smooth(normal, i, i + 1);
      for (int s = 0; s < SIDES; s++) {
        double t0 = 2 * Math.PI * s / SIDES, t1 = 2 * Math.PI * (s + 1) / SIDES;
        ring(ox, oz, p[2 * i], p[2 * i + 1], a, t0);
        ring(ox, oz, p[2 * i + 2], p[2 * i + 3], b, t0);
        ring(ox, oz, p[2 * i + 2], p[2 * i + 3], b, t1);
        ring(ox, oz, p[2 * i], p[2 * i + 1], a, t0);
        ring(ox, oz, p[2 * i + 2], p[2 * i + 3], b, t1);
        ring(ox, oz, p[2 * i], p[2 * i + 1], a, t1);
      }
    }
  }

  private static float[] smooth(float[][] normal, int i, int j) {
    if (j < 0 || j >= normal.length) return normal[i];
    float[] a = normal[i], b = normal[j];
    if (a[0] * b[0] + a[1] * b[1] < 0.75f) return a;
    float x = a[0] + b[0], y = a[1] + b[1], len = (float) Math.hypot(x, y);
    return new float[] {x / len, y / len};
  }

  private void ring(float ox, float oz, float r, float y, float[] n, double t) {
    float c = (float) Math.cos(t), s = (float) Math.sin(t);
    vertex(ox + r * c, y, oz + r * s, n[0] * c, n[1], n[0] * s);
  }

  private void ball(float ox, float y, float oz, float r) {
    float[] p = new float[18];
    for (int i = 0; i <= 8; i++) {
      double a = -Math.PI / 2 + Math.PI * i / 8;
      p[2 * i] = (float) (r * Math.cos(a));
      p[2 * i + 1] = (float) (y + r * Math.sin(a));
    }
    lathe(ox, oz, p);
  }

  private void quad(float[] a, float[] b, float[] c, float[] d, float nx, float ny, float nz) {
    for (float[] q : new float[][] {a, b, c, a, c, d}) vertex(q[0], q[1], q[2], nx, ny, nz);
  }

  private void addBox(float x0, float y0, float z0, float x1, float y1, float z1) {
    float[] a = {x0, y0, z0}, b = {x1, y0, z0}, c = {x1, y0, z1}, d = {x0, y0, z1};
    float[] e = {x0, y1, z0}, f = {x1, y1, z0}, g = {x1, y1, z1}, h = {x0, y1, z1};
    quad(e, f, g, h, 0, 1, 0);
    quad(a, b, c, d, 0, -1, 0);
    quad(d, c, g, h, 0, 0, 1);
    quad(a, b, f, e, 0, 0, -1);
    quad(b, c, g, f, 1, 0, 0);
    quad(a, d, h, e, -1, 0, 0);
  }

  /** Siluet samping (maju, tinggi) diberi ketebalan; dipakai untuk kepala kuda. Maju = -z. */
  private void extrude(float half, float... p) {
    int n = p.length / 2;
    float area = 0;
    for (int i = 0; i < n; i++) {
      int j = (i + 1) % n;
      area += p[2 * i] * p[2 * j + 1] - p[2 * j] * p[2 * i + 1];
    }
    for (int i = 0; i < n; i++) {
      int j = (i + 1) % n;
      float df = p[2 * j] - p[2 * i], dy = p[2 * j + 1] - p[2 * i + 1], len = (float) Math.hypot(df, dy);
      float sign = area > 0 ? 1 : -1, nf = sign * dy / len, ny = -sign * df / len;
      quad(new float[] {-half, p[2 * i + 1], -p[2 * i]}, new float[] {half, p[2 * i + 1], -p[2 * i]},
          new float[] {half, p[2 * j + 1], -p[2 * j]}, new float[] {-half, p[2 * j + 1], -p[2 * j]}, 0, ny, -nf);
    }
    // tutup kiri-kanan: triangulasi "ear clipping"
    List<Integer> left = new ArrayList<>();
    for (int i = 0; i < n; i++) left.add(area > 0 ? i : n - 1 - i);
    while (left.size() >= 3) {
      int size = left.size(), ear = 0;
      for (int i = 0; i < size; i++) {
        int a = left.get((i + size - 1) % size), b = left.get(i), c = left.get((i + 1) % size);
        if (cross(p, a, b, c) <= 0) continue;
        boolean empty = true;
        for (int q : left)
          if (q != a && q != b && q != c && cross(p, a, b, q) >= 0 && cross(p, b, c, q) >= 0 && cross(p, c, a, q) >= 0) empty = false;
        if (empty) { ear = i; break; }
      }
      int a = left.get((ear + size - 1) % size), b = left.get(ear), c = left.get((ear + 1) % size);
      for (int side = -1; side <= 1; side += 2)
        for (int q : new int[] {a, b, c}) vertex(side * half, p[2 * q + 1], -p[2 * q], side, 0, 0);
      left.remove(ear);
    }
  }

  private static float cross(float[] p, int a, int b, int c) {
    return (p[2 * b] - p[2 * a]) * (p[2 * c + 1] - p[2 * a + 1]) - (p[2 * b + 1] - p[2 * a + 1]) * (p[2 * c] - p[2 * a]);
  }

  static float[] box(float x0, float y0, float z0, float x1, float y1, float z1) {
    Meshes m = new Meshes();
    m.addBox(x0, y0, z0, x1, y1, z1);
    return m.done();
  }

  static float[] disc(float inner, float outer) {
    Meshes m = new Meshes();
    m.lathe(0, 0, outer, 0, inner, 0);
    return m.done();
  }

  /** type: 1 pion, 2 kuda, 3 gajah, 4 benteng, 5 menteri, 6 raja. */
  static float[] piece(int type) {
    Meshes m = new Meshes();
    float base = type == Chess.P ? 0.31f : 0.38f;
    m.lathe(0, 0, 0, 0, base, 0, base + .015f, .05f, base - .01f, .09f, base - .07f, .11f, base - .07f, .14f, base - .1f, .17f, 0, .17f);
    switch (type) {
      case Chess.P:
        m.lathe(0, 0, .21f, .16f, .15f, .27f, .1f, .44f, .09f, .5f, .18f, .52f, .18f, .56f, .08f, .59f, 0, .59f);
        m.ball(0, .69f, 0, .14f);
        break;
      case Chess.R:
        m.lathe(0, 0, .27f, .16f, .21f, .3f, .19f, .6f, .28f, .66f, .29f, .78f, .2f, .78f, .2f, .72f, 0, .72f);
        for (int i = 0; i < 4; i++) {
          float x = i == 0 ? .235f : i == 1 ? -.235f : 0, z = i == 2 ? .235f : i == 3 ? -.235f : 0;
          float w = i < 2 ? .055f : .1f, d = i < 2 ? .1f : .055f;
          m.addBox(x - w, .77f, z - d, x + w, .9f, z + d);
        }
        break;
      case Chess.B:
        m.lathe(0, 0, .24f, .16f, .14f, .3f, .09f, .56f, .1f, .62f, .21f, .66f, .21f, .7f, .1f, .73f, .17f, .84f, .17f, .94f, .11f, 1.05f, .03f, 1.12f, 0, 1.12f);
        m.ball(0, 1.16f, 0, .055f);
        break;
      case Chess.Q:
        m.lathe(0, 0, .28f, .16f, .17f, .32f, .1f, .74f, .11f, .82f, .24f, .87f, .24f, .91f, .12f, .95f, .14f, 1.05f, .24f, 1.22f, .19f, 1.2f, .1f, 1.22f, 0, 1.28f);
        for (int i = 0; i < 8; i++) m.ball((float) Math.cos(i * Math.PI / 4) * .22f, 1.24f, (float) Math.sin(i * Math.PI / 4) * .22f, .045f);
        m.ball(0, 1.33f, 0, .07f);
        break;
      case Chess.K:
        m.lathe(0, 0, .29f, .16f, .18f, .32f, .12f, .76f, .13f, .86f, .25f, .91f, .25f, .95f, .13f, .99f, .17f, 1.1f, .23f, 1.24f, .21f, 1.28f, .08f, 1.31f, 0, 1.31f);
        m.addBox(-.045f, 1.28f, -.045f, .045f, 1.57f, .045f);
        m.addBox(-.13f, 1.39f, -.044f, .13f, 1.48f, .044f);
        break;
      default: // kuda
        m.lathe(0, 0, .28f, .16f, .23f, .24f, .24f, .28f, 0, .3f);
        m.extrude(.12f, -.21f, .27f, .2f, .27f, .19f, .42f, .08f, .6f, .1f, .66f, .27f, .6f, .36f, .66f, .35f, .76f, .17f, .91f, .1f, .96f, .08f, 1.08f, 0, .97f, -.13f, .93f, -.23f, .78f, -.27f, .6f, -.25f, .42f);
        m.extrude(.045f, -.24f, .38f, -.15f, .5f, -.15f, .9f, -.05f, 1f, -.2f, .94f, -.3f, .76f, -.32f, .55f);
        m.ball(.12f, .83f, -.1f, .028f);
        m.ball(-.12f, .83f, -.1f, .028f);
    }
    return m.done();
  }
}
