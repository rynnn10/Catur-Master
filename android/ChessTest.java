package com.riyan.caturmaster;

import java.util.Random;

/** Jalankan lewat build-apk.sh. Angka perft standar membuktikan generator langkah benar. */
public class ChessTest {
  static long perft(Chess s, int depth) {
    if (depth == 0) return 1;
    long n = 0;
    for (int m : s.allLegal()) n += perft(s.apply(m), depth - 1);
    return n;
  }

  static void check(boolean ok, String name) {
    if (!ok) throw new AssertionError(name);
  }

  public static void main(String[] args) {
    check(perft(Chess.start(), 4) == 197281, "awal");
    check(perft(Chess.fen("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq"), 3) == 97862, "kiwipete");
    check(perft(Chess.fen("8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w -"), 4) == 43238, "en passant");
    check(perft(Chess.fen("r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq"), 3) == 9467, "promosi");
    Chess mate = Chess.fen("6k1/5ppp/8/8/8/8/5PPP/R5K1 w -");
    for (int level = 2; level < Chess.LEVELS; level++)
      check(mate.apply(mate.bestMove(level, new Random(1))).result() == Chess.MATE, "AI skakmat level " + level);
    // grandmaster tidak menukar menteri dengan pion yang dijaga
    Chess trap = Chess.fen("4k3/2p5/3p4/8/8/8/3Q4/4K3 w -");
    check(Chess.to(trap.bestMove(5, new Random(1))) != 19, "grandmaster terpancing");
    for (int level = 0; level < Chess.LEVELS; level++) {
      long t = System.currentTimeMillis();
      check(Chess.start().bestMove(level, new Random(2)) >= 0, "level " + level);
      System.out.println("level " + level + ": " + (System.currentTimeMillis() - t) + " ms");
    }
    check(Chess.fen("7k/5Q2/6K1/8/8/8/8/8 b -").result() == Chess.STALEMATE, "pat");
    check(Version.newer("v2.10", "2.9"), "versi naik");
    check(!Version.newer("2.1", "2.1.0"), "versi sama");
    check(!Version.newer("2.0.9", "2.1"), "versi lama");
    check("2.2.7".equals(Version.fromLocation("https://github.com/a/b/releases/tag/v2.2.7")), "tag");
    check(Version.fromLocation("https://github.com/a/b/releases") == null, "belum ada rilis");
    check(Version.fromLocation("https://github.com/a/b/releases/tag/v1/../x") == null, "tag aneh");
    System.out.println("Chess OK");
  }
}
