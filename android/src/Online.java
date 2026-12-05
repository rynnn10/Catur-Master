package com.riyan.caturmaster;

import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.text.InputFilter;
import android.text.InputType;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.ArrayList;
import java.util.List;
import java.util.Scanner;
import java.util.UUID;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.function.Consumer;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/** Mabar lewat server Google Apps Script: buat/gabung room, tanya keadaan berkala, papan skor. */
final class Online {
  private static final long POLL_MS = 2000;

  private final MainActivity game;
  private final SharedPreferences prefs;
  private final Handler handler = new Handler(Looper.getMainLooper());
  private final ExecutorService net = Executors.newSingleThreadExecutor(); // satu antrean: urutan terjaga
  private final String server;
  private String room; // null = tidak sedang mabar
  private int session; // jawaban dari sesi lama diabaikan
  private boolean started, paused, sending;
  private Popup waiting;
  private int errors;

  Online(MainActivity game, SharedPreferences prefs) {
    this.game = game;
    this.prefs = prefs;
    String url = "";
    try (Scanner s = new Scanner(game.getResources().openRawResource(R.raw.server), "UTF-8")) {
      if (s.hasNext()) url = s.next().trim();
    }
    server = url.startsWith("http") ? url : null;
  }

  private String id() {
    String id = prefs.getString("pemain", null);
    if (id == null) prefs.edit().putString("pemain", id = UUID.randomUUID().toString()).apply();
    return id;
  }

  private String name() { return prefs.getString("nama", ""); }

  private static String explain(String code) {
    if (code.equals("room")) return T.s("Room tidak ditemukan.", "Room not found.");
    if (code.equals("full")) return T.s("Room sudah penuh.", "Room is full.");
    if (code.equals("network")) return T.s("Server tidak bisa dihubungi. Periksa internet.", "Cannot reach the server. Check your internet.");
    return T.s("Server menolak: ", "Server refused: ") + code;
  }

  /** Panggil server di belakang layar; hasil dikembalikan di thread UI bila sesinya masih sama. */
  private void call(String action, String extra, Consumer<JSONObject> done, Consumer<String> failed) {
    final int ticket = session;
    String url = server + "?action=" + action + "&id=" + id() + "&name=" + Uri.encode(name()) + extra;
    net.execute(() -> {
      JSONObject reply = null;
      String error = "network";
      try {
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        c.setConnectTimeout(12000);
        c.setReadTimeout(20000);
        try (InputStream in = c.getInputStream(); Scanner s = new Scanner(in, "UTF-8")) {
          reply = new JSONObject(s.useDelimiter("\\A").next());
        }
        if (!reply.optBoolean("ok")) {
          error = reply.optString("error", "?");
          reply = null;
        }
      } catch (IOException | JSONException | RuntimeException e) {
        reply = null;
      }
      JSONObject result = reply;
      String reason = error;
      handler.post(() -> {
        if (ticket != session || game.isFinishing()) return;
        if (result != null) done.accept(result);
        else failed.accept(reason);
      });
    });
  }

  private boolean ready() {
    if (server != null) return true;
    game.show(new Popup(game, T.s("Mabar Belum Aktif", "Online Not Set Up"), R.drawable.ic_online, Popup.SKY)
        .message(T.s("Server mabar belum dipasang pada versi ini. Pemilik aplikasi perlu mengikuti server/PANDUAN.md.",
            "This build has no multiplayer server yet. The app owner needs to follow server/PANDUAN.md."))
        .button("OK", 0, Popup.GREY, () -> {}));
    return false;
  }

  private EditText field(String hint, String value, int type, int max) {
    EditText e = new EditText(game);
    e.setHint(hint);
    e.setText(value);
    e.setInputType(type);
    e.setSingleLine(true);
    e.setFilters(new InputFilter[] {new InputFilter.LengthFilter(max)});
    e.setTextColor(Color.WHITE);
    e.setHintTextColor(0x99FFFFFF);
    e.setBackground(Popup.round(game, 0x33FFFFFF, 14));
    int pad = Popup.dp(game, 14);
    e.setPadding(pad, pad, pad, pad);
    return e;
  }

  void lobby() {
    if (!ready()) return;
    EditText nick = field(T.s("Nama pemain", "Player name"), name(), InputType.TYPE_CLASS_TEXT, 16);
    EditText code = field(T.s("Kode room (5 angka)", "Room code (5 digits)"), "", InputType.TYPE_CLASS_NUMBER, 5);
    Popup popup = new Popup(game, T.s("Mabar Online", "Play Online"), R.drawable.ic_online, Popup.SKY)
        .message(T.s("Tantang temanmu. Menang +30 skor.", "Challenge a friend. A win gives +30."))
        .add(nick, 10)
        .add(code, 10);
    Runnable remember = () -> prefs.edit().putString("nama", nick.getText().toString().trim()).apply();
    popup.addButton(T.s("Buat room baru", "Create a room"), R.drawable.ic_sparkle, Popup.GREEN, () -> {
      remember.run();
      popup.dismiss();
      enter("create", "");
    });
    popup.addButton(T.s("Gabung pakai kode", "Join with code"), R.drawable.ic_swords, Popup.PURPLE, () -> {
      if (code.getText().length() != 5) {
        code.setError(T.s("Isi 5 angka", "Enter 5 digits"));
        return;
      }
      remember.run();
      popup.dismiss();
      enter("join", "&room=" + code.getText());
    });
    popup.button(T.s("Batal", "Cancel"), 0, Popup.GREY, () -> {});
    game.show(popup);
  }

  private void enter(String action, String extra) {
    stop();
    game.hint(T.s("Menghubungi server…", "Contacting server…"));
    call(action, extra, reply -> {
      room = reply.optString("room");
      errors = 0;
      if (reply.optString("status").equals("waiting")) showWaiting();
      apply(reply);
      schedule();
    }, error -> game.hint(explain(error)));
  }

  private void showWaiting() {
    String code = room;
    TextView big = Popup.shiny(game, code, 46);
    big.setLetterSpacing(0.2f);
    waiting = new Popup(game, T.s("Menunggu Lawan", "Waiting for Opponent"), R.drawable.ic_online, Popup.PURPLE)
        .message(T.s("Berikan kode ini ke temanmu:", "Give this code to your friend:"))
        .add(big, 8);
    waiting.addButton(T.s("Kirim kode", "Send code"), R.drawable.ic_share, Popup.GREEN, () ->
        game.startActivity(Intent.createChooser(new Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT,
            T.s("Ayo mabar Catur Master! Kode room: ", "Play Catur Master with me! Room code: ") + code + "\n" + Updater.PAGE),
            T.s("Kirim kode", "Send code"))));
    waiting.button(T.s("Batalkan", "Cancel"), 0, Popup.GREY, this::leave);
    waiting.setOnCancelListener(d -> leave());
    game.show(waiting);
  }

  private void apply(JSONObject reply) {
    String status = reply.optString("status");
    if (status.equals("waiting")) return;
    int me = reply.optString("color").equals("w") ? 1 : -1;
    if (!started) {
      started = true;
      waiting = null;
      game.openOnline(me, reply.optString(me == 1 ? "black" : "white"));
    }
    JSONArray list = reply.optJSONArray("moves");
    List<Integer> moves = new ArrayList<>();
    for (int i = 0; list != null && i < list.length(); i++) moves.add(list.optInt(i));
    if (!sending) game.syncOnline(moves);
    if (status.equals("done")) {
      String result = reply.optString("result"), winner = reply.isNull("winner") ? "" : reply.optString("winner");
      room = null;
      session++;
      game.finishOnline(result, winner.isEmpty() ? 0 : winner.equals("w") ? 1 : -1);
    }
  }

  private final Runnable poll = this::askState;

  private void askState() {
    if (room == null || paused) return;
    call("state", "&room=" + room, reply -> {
      errors = 0;
      apply(reply);
      schedule();
    }, error -> {
      if (error.equals("room") || error.equals("player")) {
        stop();
        game.hint(explain(error));
        game.showMenu();
        return;
      }
      if (++errors == 3) game.hint(explain(error));
      schedule();
    });
  }

  private void schedule() {
    handler.removeCallbacks(poll);
    if (room != null && !paused) handler.postDelayed(poll, POLL_MS);
  }

  /** Langkah sendiri: sudah tampil di layar, tinggal dilaporkan. Ditolak = ikut keadaan server. */
  void send(int index, int move) {
    if (room == null) return;
    handler.removeCallbacks(poll);
    sending = true;
    call("move", "&room=" + room + "&n=" + index + "&move=" + move, reply -> {
      sending = false;
      apply(reply);
      schedule();
    }, error -> {
      sending = false;
      if (error.equals("network")) handler.postDelayed(() -> send(index, move), POLL_MS); // ulangi
      else {
        game.hint(explain(error));
        schedule();
      }
    });
  }

  boolean active() { return room != null; }

  /** Keluar dari room; kalau permainan berjalan, dihitung menyerah. */
  void leave() {
    if (room == null) return;
    String leaving = room;
    stop();
    call("leave", "&room=" + leaving, r -> {}, e -> {});
  }

  private void stop() {
    session++;
    room = null;
    started = sending = false;
    waiting = null;
    handler.removeCallbacksAndMessages(null);
  }

  void pause(boolean value) {
    paused = value;
    schedule();
  }

  void shutdown() {
    stop();
    net.shutdown();
  }

  // ---------- papan skor ----------
  void leaderboard() {
    if (!ready()) return;
    game.hint(T.s("Memuat papan skor…", "Loading scores…"));
    call("top", "", reply -> {
      Popup popup = new Popup(game, T.s("Papan Skor", "Leaderboard"), R.drawable.ic_trophy, 0xFFD97706);
      JSONArray top = reply.optJSONArray("top");
      if (top == null || top.length() == 0) popup.message(T.s("Belum ada juara. Jadilah yang pertama!", "No champions yet. Be the first!"));
      for (int i = 0; top != null && i < top.length(); i++) {
        JSONObject p = top.optJSONObject(i);
        int rank = p.optInt("rank");
        int color = rank == 1 ? 0xFFD97706 : rank == 2 ? 0xFF8A93B2 : rank == 3 ? 0xFFB45309 : Popup.BLUE;
        LinearLayout row = Popup.section(game, rank <= 3 ? R.drawable.ic_crown : R.drawable.ic_star,
            "#" + rank + "  " + p.optString("n") + (p.optBoolean("me") ? T.s("  (kamu)", "  (you)") : ""), color,
            p.optInt("s") + T.s(" poin  •  menang ", " pts  •  wins ") + p.optInt("w") + T.s("  seri ", "  draws ") + p.optInt("d")
                + T.s("  kalah ", "  losses ") + p.optInt("l"));
        popup.add(row, 8);
      }
      popup.button(T.s("Tutup", "Close"), 0, Popup.GREY, () -> {});
      game.show(popup);
    }, error -> game.hint(explain(error)));
  }
}
