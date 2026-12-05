package com.riyan.caturmaster;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.List;
import java.util.Random;

/** Aturan catur + AI, tanpa kelas Android. Petak = baris*8+kolom, baris 0 = rank 8. */
final class Chess {
  static final int P = 1, N = 2, B = 3, R = 4, Q = 5, K = 6; // positif putih, negatif hitam
  static final int PLAYING = 0, MATE = 1, STALEMATE = 2, MATERIAL = 3, FIFTY = 4;
  private static final int[] VALUE = {0, 100, 320, 330, 500, 900, 0};
  private static final int[][] KNIGHT = {{-2, -1}, {-2, 1}, {-1, -2}, {-1, 2}, {1, -2}, {1, 2}, {2, -1}, {2, 1}};
  private static final int[][] LINE = {{-1, 0}, {1, 0}, {0, -1}, {0, 1}};
  private static final int[][] DIAG = {{-1, -1}, {-1, 1}, {1, -1}, {1, 1}};
  private static final int[][] AROUND = {{-1, -1}, {-1, 1}, {1, -1}, {1, 1}, {-1, 0}, {1, 0}, {0, -1}, {0, 1}};

  final int[] board;
  final int turn, castle, ep, half; // castle: 1 WK, 2 WQ, 4 BK, 8 BQ

  private Chess(int[] board, int turn, int castle, int ep, int half) {
    this.board = board;
    this.turn = turn;
    this.castle = castle;
    this.ep = ep;
    this.half = half;
  }

  static int move(int from, int to, int promo) { return from | to << 6 | promo << 12; }
  static int from(int m) { return m & 63; }
  static int to(int m) { return m >> 6 & 63; }
  static int promo(int m) { return m >> 12; }

  static Chess start() { return fen("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq"); }

  static Chess fen(String fen) {
    String[] part = fen.split(" ");
    int[] b = new int[64];
    int sq = 0;
    for (char ch : part[0].toCharArray()) {
      if (ch == '/') continue;
      if (Character.isDigit(ch)) sq += ch - '0';
      else {
        int type = "PNBRQK".indexOf(Character.toUpperCase(ch)) + 1;
        b[sq++] = Character.isUpperCase(ch) ? type : -type;
      }
    }
    int castle = 0;
    for (int i = 0; i < 4; i++) if (part[2].indexOf("KQkq".charAt(i)) >= 0) castle |= 1 << i;
    return new Chess(b, part[1].equals("w") ? 1 : -1, castle, -1, 0);
  }

  private static boolean on(int r, int c) { return r >= 0 && r < 8 && c >= 0 && c < 8; }

  private static boolean attacked(int[] b, int sq, int by) {
    int r = sq / 8, c = sq % 8;
    for (int dc = -1; dc <= 1; dc += 2)
      if (on(r + by, c + dc) && b[(r + by) * 8 + c + dc] == by * P) return true;
    for (int[] d : KNIGHT)
      if (on(r + d[0], c + d[1]) && b[(r + d[0]) * 8 + c + d[1]] == by * N) return true;
    for (int[] d : AROUND) {
      boolean diagonal = d[0] != 0 && d[1] != 0;
      for (int y = r + d[0], x = c + d[1], step = 1; on(y, x); y += d[0], x += d[1], step++) {
        int p = b[y * 8 + x] * by;
        if (b[y * 8 + x] == 0) continue;
        if (p == Q || p == (diagonal ? B : R) || (p == K && step == 1)) return true;
        break;
      }
    }
    return false;
  }

  int kingSquare(int color) {
    for (int i = 0; i < 64; i++) if (board[i] == color * K) return i;
    return -1;
  }

  boolean inCheck() { return inCheck(turn); }

  private boolean inCheck(int color) {
    int k = kingSquare(color);
    return k >= 0 && attacked(board, k, -color);
  }

  private void pseudo(int from, List<Integer> out) {
    int piece = board[from], color = piece > 0 ? 1 : -1, type = Math.abs(piece), r = from / 8, c = from % 8;
    if (type == P) {
      int d = -color, y = r + d;
      if (y < 0 || y > 7) return;
      if (board[y * 8 + c] == 0) {
        pawn(from, y * 8 + c, out);
        if (r == (color == 1 ? 6 : 1) && board[(r + 2 * d) * 8 + c] == 0) out.add(move(from, (r + 2 * d) * 8 + c, 0));
      }
      for (int x = c - 1; x <= c + 1; x += 2) {
        if (!on(y, x)) continue;
        int to = y * 8 + x;
        if (board[to] * color < 0 || (to == ep && color == turn)) pawn(from, to, out);
      }
      return;
    }
    int[][] dirs = type == N ? KNIGHT : type == B ? DIAG : type == R ? LINE : AROUND;
    boolean slides = type == B || type == R || type == Q;
    for (int[] d : dirs) {
      for (int y = r + d[0], x = c + d[1]; on(y, x) && board[y * 8 + x] * color <= 0; y += d[0], x += d[1]) {
        out.add(move(from, y * 8 + x, 0));
        if (!slides || board[y * 8 + x] != 0) break;
      }
    }
    int home = color == 1 ? 60 : 4;
    if (type == K && from == home && !attacked(board, home, -color)) {
      int bits = color == 1 ? castle : castle >> 2;
      if ((bits & 1) != 0 && board[home + 3] == color * R && board[home + 1] == 0 && board[home + 2] == 0
          && !attacked(board, home + 1, -color)) out.add(move(from, home + 2, 0));
      if ((bits & 2) != 0 && board[home - 4] == color * R && board[home - 1] == 0 && board[home - 2] == 0
          && board[home - 3] == 0 && !attacked(board, home - 1, -color)) out.add(move(from, home - 2, 0));
    }
  }

  private static void pawn(int from, int to, List<Integer> out) {
    if (to < 8 || to >= 56) for (int p = Q; p >= N; p--) out.add(move(from, to, p));
    else out.add(move(from, to, 0));
  }

  /** Petak bidak yang dimakan langkah ini, atau -1. */
  int captureSquare(int m) {
    int from = from(m), to = to(m);
    if (board[to] != 0) return to;
    if (Math.abs(board[from]) == P && from % 8 != to % 8) return from / 8 * 8 + to % 8; // en passant
    return -1;
  }

  Chess apply(int m) {
    int from = from(m), to = to(m), piece = board[from], type = Math.abs(piece);
    int[] b = board.clone();
    int taken = captureSquare(m);
    if (taken >= 0) b[taken] = 0;
    if (type == K && Math.abs(to - from) == 2) {
      int rookFrom = to > from ? from + 3 : from - 4, rookTo = (from + to) / 2;
      b[rookTo] = b[rookFrom];
      b[rookFrom] = 0;
    }
    b[to] = promo(m) != 0 ? Integer.signum(piece) * promo(m) : piece;
    b[from] = 0;
    int rights = castle;
    if (type == K) rights &= piece > 0 ? ~3 : ~12;
    for (int sq : new int[] {from, to}) // benteng pindah atau dimakan
      rights &= sq == 63 ? ~1 : sq == 56 ? ~2 : sq == 7 ? ~4 : sq == 0 ? ~8 : ~0;
    int nextEp = type == P && Math.abs(to - from) == 16 ? (from + to) / 2 : -1;
    return new Chess(b, -turn, rights, nextEp, type == P || taken >= 0 ? 0 : half + 1);
  }

  List<Integer> legal(int from) {
    List<Integer> moves = new ArrayList<>();
    if (board[from] * turn > 0) pseudo(from, moves);
    moves.removeIf(m -> apply(m).inCheck(turn));
    return moves;
  }

  List<Integer> allLegal() {
    List<Integer> moves = new ArrayList<>(48);
    for (int i = 0; i < 64; i++) if (board[i] * turn > 0) pseudo(i, moves);
    moves.removeIf(m -> apply(m).inCheck(turn));
    return moves;
  }

  int result() {
    if (allLegal().isEmpty()) return inCheck() ? MATE : STALEMATE;
    int others = 0, minor = 0;
    for (int p : board) {
      int t = Math.abs(p);
      if (t != 0 && t != K) others++;
      if (t == N || t == B) minor++;
    }
    if (others == 0 || (others == 1 && minor == 1)) return MATERIAL;
    return half >= 100 ? FIFTY : PLAYING;
  }

  String key() { return Arrays.toString(board) + turn + ',' + castle + ',' + ep; }

  // ---------- AI: negamax + alpha-beta ----------
  private int evaluate() {
    int score = 0;
    for (int i = 0; i < 64; i++) {
      int p = board[i];
      if (p == 0) continue;
      int t = Math.abs(p), r = i / 8, c = i % 8;
      int center = 7 - (Math.abs(2 * r - 7) + Math.abs(2 * c - 7)) / 2;
      int v = VALUE[t];
      if (t == P) v += (p > 0 ? 6 - r : r - 1) * 8 + center * 2;
      else if (t == N || t == B) v += center * 6;
      else if (t == K) v -= center * 4;
      score += p * turn > 0 ? v : -v;
    }
    return score;
  }

  private List<Integer> ordered() {
    List<Integer> moves = allLegal();
    moves.sort((a, b) -> gain(b) - gain(a));
    return moves;
  }

  private int gain(int m) {
    int victim = Math.abs(board[to(m)]);
    return victim == 0 ? 0 : 10000 + 10 * VALUE[victim] - VALUE[Math.abs(board[from(m)])];
  }

  private int search(int depth, int alpha, int beta, boolean settle) {
    if (depth == 0) return settle ? quiet(alpha, beta, 0) : evaluate();
    List<Integer> moves = ordered();
    if (moves.isEmpty()) return inCheck() ? -100000 - depth : 0;
    for (int m : moves) {
      int score = -apply(m).search(depth - 1, -beta, -alpha, settle);
      if (score >= beta) return beta;
      if (score > alpha) alpha = score;
    }
    return alpha;
  }

  /** Teruskan hanya langkah makan sampai posisi tenang, supaya tidak tertipu pertukaran bidak. */
  private int quiet(int alpha, int beta, int ply) {
    int stand = evaluate();
    if (stand >= beta) return beta;
    if (stand > alpha) alpha = stand;
    if (ply >= 6) return alpha;
    for (int m : ordered()) {
      if (board[to(m)] == 0) break; // langkah makan diurutkan paling depan
      int score = -apply(m).quiet(-beta, -alpha, ply + 1);
      if (score >= beta) return beta;
      if (score > alpha) alpha = score;
    }
    return alpha;
  }

  static final int LEVELS = 6;

  /**
   * level 0 pemula (acak), 1 mudah (sering asal), 2 sedang, 3 sulit, 4 master, 5 grandmaster.
   * Mengembalikan -1 bila tak ada langkah.
   */
  int bestMove(int level, Random random) {
    List<Integer> moves = ordered();
    if (moves.isEmpty()) return -1;
    if (level == 0 || (level == 1 && random.nextInt(100) < 35)) return moves.get(random.nextInt(moves.size()));
    int depth = level >= 4 ? 4 : level, best = -1000000;
    List<Integer> picks = new ArrayList<>();
    for (int m : moves) {
      Chess next = apply(m);
      int score = level >= 5 ? -next.search(depth - 1, -1000000, -(best - 1), true)
          : -next.search(depth - 1, -1000000, -(best - 1), false);
      if (score > best) {
        best = score;
        picks.clear();
      }
      if (score == best) picks.add(m);
    }
    Collections.shuffle(picks, random);
    return picks.get(0);
  }
}
