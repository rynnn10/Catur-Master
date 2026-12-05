package com.riyan.caturmaster;

/** Pembanding nomor versi, tanpa kelas Android supaya bisa dites di PC. */
final class Version {
  /** true bila versi a ("v1.10.0") lebih baru dari b ("1.9.3"). */
  static boolean newer(String a, String b) {
    String[] x = a.replaceFirst("^v", "").split("\\."), y = b.replaceFirst("^v", "").split("\\.");
    for (int i = 0; i < 3; i++) {
      int p = part(x, i), q = part(y, i);
      if (p != q) return p > q;
    }
    return false;
  }

  /** Nomor versi dari alamat pengalihan ".../releases/tag/v2.3.4", atau null bila belum ada rilis. */
  static String fromLocation(String location) {
    if (location == null) return null;
    int i = location.lastIndexOf("/releases/tag/v");
    String v = i < 0 ? "" : location.substring(i + 15);
    return v.matches("[0-9]+(\\.[0-9]+)*") ? v : null;
  }

  private static int part(String[] v, int i) {
    try {
      return i < v.length ? Integer.parseInt(v[i]) : 0;
    } catch (NumberFormatException e) {
      return 0;
    }
  }
}
