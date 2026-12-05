package com.riyan.caturmaster;

import android.graphics.Path;
import android.graphics.RectF;
import android.text.SpannableStringBuilder;
import android.text.Spanned;
import android.text.style.BulletSpan;

/** Gambar bidak buatan sendiri (bukan huruf, jadi tidak pernah berubah jadi emoji) dan perapi teks. */
final class Art {
  private static final Path[] CACHE = new Path[7];

  /** Siluet bidak dalam kotak -1..1; sumbu y ke bawah. type: 1 pion, 2 kuda, 3 gajah, 4 benteng, 5 menteri, 6 raja. */
  static Path piece(int type) {
    if (CACHE[type] != null) return CACHE[type];
    Path p = new Path();
    add(p, box(-.62f, .62f, .62f, .86f, .1f));
    add(p, box(-.5f, .46f, .5f, .66f, .08f));
    switch (type) {
      case 1:
        add(p, shape(-.4f, .5f, -.16f, -.08f, .16f, -.08f, .4f, .5f));
        add(p, oval(0, -.04f, .34f, .1f));
        add(p, oval(0, -.4f, .29f, .29f));
        break;
      case 2:
        add(p, shape(-.42f, .5f, .4f, .5f, .38f, .22f, .14f, -.06f, .2f, -.16f, .54f, -.04f, .72f, -.18f, .68f, -.36f,
            .34f, -.62f, .18f, -.68f, .14f, -.9f, -.04f, -.7f, -.28f, -.62f, -.48f, -.34f, -.54f, -.02f, -.5f, .28f));
        break;
      case 3:
        add(p, shape(-.34f, .5f, -.15f, .1f, .15f, .1f, .34f, .5f));
        add(p, oval(0, .1f, .36f, .09f));
        add(p, oval(0, -.28f, .3f, .4f));
        add(p, oval(0, -.76f, .11f, .11f));
        break;
      case 4:
        add(p, shape(-.36f, .5f, -.3f, -.26f, .3f, -.26f, .36f, .5f));
        add(p, box(-.46f, -.46f, .46f, -.22f, .04f));
        for (float x : new float[] {-.46f, -.12f, .22f}) add(p, box(x, -.72f, x + .24f, -.4f, .03f));
        break;
      case 5:
        add(p, shape(-.34f, .5f, -.26f, .14f, -.58f, -.5f, -.27f, -.16f, -.2f, -.66f, 0, -.2f, .2f, -.66f, .27f, -.16f, .58f, -.5f, .26f, .14f, .34f, .5f));
        for (float[] c : new float[][] {{-.6f, -.56f}, {-.21f, -.72f}, {.21f, -.72f}, {.6f, -.56f}}) add(p, oval(c[0], c[1], .1f, .1f));
        break;
      default:
        add(p, shape(-.34f, .5f, -.2f, .08f, -.52f, -.28f, -.3f, -.46f, 0, -.34f, .3f, -.46f, .52f, -.28f, .2f, .08f, .34f, .5f));
        add(p, box(-.07f, -.92f, .07f, -.38f, .02f));
        add(p, box(-.22f, -.78f, .22f, -.64f, .02f));
    }
    return CACHE[type] = p;
  }

  private static void add(Path to, Path part) {
    to.op(part, Path.Op.UNION);
  }

  private static Path box(float l, float t, float r, float b, float round) {
    Path p = new Path();
    p.addRoundRect(new RectF(l, t, r, b), round, round, Path.Direction.CW);
    return p;
  }

  private static Path oval(float x, float y, float rx, float ry) {
    Path p = new Path();
    p.addOval(new RectF(x - rx, y - ry, x + rx, y + ry), Path.Direction.CW);
    return p;
  }

  private static Path shape(float... xy) {
    Path p = new Path();
    p.moveTo(xy[0], xy[1]);
    for (int i = 2; i < xy.length; i += 2) p.lineTo(xy[i], xy[i + 1]);
    p.close();
    return p;
  }

  /**
   * Teks berbutir ("• satu" per baris) dibuat daftar rapi dengan menjorok; huruf awal dikapitalkan.
   * Butir panjang berisi beberapa hal yang dipisah koma (judul commit) dipecah.
   */
  static CharSequence bullets(String text, int gap, int color) {
    SpannableStringBuilder out = new SpannableStringBuilder();
    for (String line : text.split("\n")) {
      String item = line.replaceFirst("^\\s*[•\\-]\\s*", "").trim();
      if (item.isEmpty()) continue;
      boolean list = item.indexOf('(') < 0 && item.split(", ").length > 2;
      for (String part : list ? item.split(", ") : new String[] {item}) {
        if (out.length() > 0) out.append('\n');
        int start = out.length();
        out.append(Character.toUpperCase(part.charAt(0))).append(part.substring(1));
        out.setSpan(new BulletSpan(gap, color), start, out.length(), Spanned.SPAN_INCLUSIVE_EXCLUSIVE);
      }
    }
    return out;
  }

  /** "2026-12-05" menjadi "5 Des 2026". */
  static String date(String iso) {
    String[] p = iso.split("-");
    String[] months = T.s("Jan Feb Mar Apr Mei Jun Jul Agu Sep Okt Nov Des", "Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec").split(" ");
    try {
      return Integer.parseInt(p[2]) + " " + months[Integer.parseInt(p[1]) - 1] + " " + p[0];
    } catch (RuntimeException odd) {
      return iso;
    }
  }
}
