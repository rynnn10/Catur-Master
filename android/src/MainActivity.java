package com.riyan.caturmaster;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.LayerDrawable;
import android.graphics.drawable.StateListDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.Vibrator;
import android.text.Html;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;
import java.util.ArrayList;
import java.util.List;
import java.util.Random;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

public class MainActivity extends Activity {
  private static final String[] LEVELS = {"Mudah", "Sedang", "Sulit"};
  private static final int REPETITION = 5;

  private final Handler handler = new Handler(Looper.getMainLooper());
  private final ExecutorService brain = Executors.newSingleThreadExecutor();
  private SharedPreferences prefs;
  private Sound sound;
  private Updater updater;
  private Board3D board;
  private LinearLayout menu, hud;
  private TextView status, capturedText, checkText;
  private Button continueButton, colorButton;
  private AlertDialog dialog;

  // keadaan permainan: cukup daftar langkah, posisi dibangun ulang darinya
  private final List<Integer> moves = new ArrayList<>();
  private final List<Chess> states = new ArrayList<>();
  private boolean vsBot, over, playing;
  private int level = 1, player = 1, selected = -1, generation, cameraStep;
  private List<Integer> legal = new ArrayList<>();

  @Override
  protected void onCreate(Bundle saved) {
    super.onCreate(saved);
    prefs = getSharedPreferences("catur", MODE_PRIVATE);
    sound = new Sound(this);
    updater = new Updater(this);
    sound.on = prefs.getBoolean("sound", true);
    player = prefs.getInt("color", 1);
    board = new Board3D(this);
    board.theme = prefs.getInt("theme", 0);
    board.onSquare = this::tapSquare;

    FrameLayout root = new FrameLayout(this);
    root.addView(board);
    root.addView(menu = buildMenu());
    root.addView(hud = buildHud());
    checkText = text("SKAK!", 44, Color.WHITE);
    checkText.setBackground(round(0xDDE11D48, 100));
    checkText.setPadding(dp(36), dp(10), dp(36), dp(14));
    checkText.setVisibility(View.GONE);
    root.addView(checkText, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));
    setContentView(root);
    showMenu();
    if (!updater.version().equals(prefs.getString("seen", ""))) { // sekali setelah pasang/update
      prefs.edit().putString("seen", updater.version()).apply();
      updater.history();
    }
  }

  // ---------- tampilan ----------
  private int dp(float v) { return Math.round(v * getResources().getDisplayMetrics().density); }

  private TextView text(String value, float size, int color) {
    TextView t = new TextView(this);
    t.setText(value);
    t.setTextSize(size);
    t.setTextColor(color);
    t.setGravity(Gravity.CENTER);
    t.setTypeface(Typeface.DEFAULT_BOLD);
    return t;
  }

  private GradientDrawable round(int color, int radius) {
    GradientDrawable d = new GradientDrawable();
    d.setColor(color);
    d.setCornerRadius(dp(radius));
    return d;
  }

  /** Tombol timbul: lapisan gelap di bawah, muka bergradasi yang turun saat ditekan. */
  private Drawable raised(int color) {
    StateListDrawable states = new StateListDrawable();
    for (boolean pressed : new boolean[] {true, false}) {
      GradientDrawable face = new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,
          new int[] {mix(color, Color.WHITE, 0.3f), color});
      face.setCornerRadius(dp(14));
      face.setStroke(dp(1), 0x66FFFFFF);
      LayerDrawable layers = new LayerDrawable(new Drawable[] {round(mix(color, Color.BLACK, 0.5f), 14), face});
      layers.setLayerInset(0, 0, dp(4), 0, 0);
      layers.setLayerInset(1, 0, dp(pressed ? 4 : 0), 0, dp(pressed ? 0 : 5));
      states.addState(pressed ? new int[] {android.R.attr.state_pressed} : new int[0], layers);
    }
    return states;
  }

  private static int mix(int a, int b, float t) {
    return Color.rgb((int) (Color.red(a) * (1 - t) + Color.red(b) * t), (int) (Color.green(a) * (1 - t) + Color.green(b) * t),
        (int) (Color.blue(a) * (1 - t) + Color.blue(b) * t));
  }

  private Button button(String label, int icon, int color, boolean iconOnTop, Runnable action) {
    Button b = new Button(this);
    b.setText(label);
    b.setAllCaps(false);
    b.setTextColor(Color.WHITE);
    b.setTextSize(iconOnTop ? 12 : 17);
    b.setTypeface(Typeface.DEFAULT_BOLD);
    b.setBackground(raised(color));
    b.setStateListAnimator(null);
    Drawable d = getDrawable(icon);
    d.setBounds(0, 0, dp(26), dp(26));
    if (iconOnTop) {
      b.setCompoundDrawables(null, d, null, null);
      b.setPadding(dp(2), dp(10), dp(2), dp(12));
    } else {
      b.setCompoundDrawables(d, null, null, null);
      b.setPadding(dp(20), dp(12), dp(20), dp(16));
      b.setGravity(Gravity.CENTER_VERTICAL);
      b.setCompoundDrawablePadding(dp(14));
    }
    b.setOnClickListener(v -> {
      sound.fx("click");
      action.run();
    });
    return b;
  }

  private LinearLayout column() {
    LinearLayout l = new LinearLayout(this);
    l.setOrientation(LinearLayout.VERTICAL);
    l.setPadding(dp(20), dp(24), dp(20), dp(18));
    return l;
  }

  private void addRow(LinearLayout parent, View child, int top) {
    LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2);
    p.topMargin = dp(top);
    parent.addView(child, p);
  }

  private LinearLayout buildMenu() {
    LinearLayout l = column();
    TextView title = text("CATUR\nMASTER", 46, 0xFFFFD67A);
    title.setShadowLayer(1, 0, dp(5), 0xFF7A4A10);
    title.setLetterSpacing(0.08f);
    title.setLineSpacing(0, 0.9f);
    addRow(l, title, 4);
    addRow(l, text("Duel otak di papan 3D", 15, 0xCCFFFFFF), 6);
    l.addView(new View(this), new LinearLayout.LayoutParams(1, 0, 1));
    addRow(l, continueButton = button("Lanjutkan", R.drawable.ic_play, 0xFFEA580C, false, this::resumeGame), 10);
    addRow(l, button("Pemain vs Pemain", R.drawable.ic_users, 0xFF4F6BE8, false, () -> newGame(false, level)), 10);
    addRow(l, button("Lawan Bot", R.drawable.ic_robot, 0xFFDB2777, false, () ->
        show(new AlertDialog.Builder(this).setTitle("Tingkat kesulitan")
            .setItems(LEVELS, (d, which) -> newGame(true, which)))), 10);
    addRow(l, colorButton = button("", R.drawable.ic_swap, 0xFF7C3AED, false, this::swapColor), 10);
    addRow(l, buttonBar(
        button("Panduan", R.drawable.ic_book, 0xFFD97706, true, this::showGuide),
        button("Bagikan", R.drawable.ic_share, 0xFF059669, true, () -> updater.share()),
        button("Pembaruan", R.drawable.ic_update, 0xFF0284C7, true, () -> updater.history())), 10);
    addRow(l, text("© Riyan 2025  •  v" + updater.version(), 12, 0x99FFFFFF), 10);
    return l;
  }

  private LinearLayout buildHud() {
    LinearLayout l = column();
    l.setPadding(dp(12), dp(14), dp(12), dp(10));
    status = text("", 19, Color.WHITE);
    status.setBackground(round(0x99000000, 16));
    status.setPadding(dp(12), dp(12), dp(12), dp(12));
    addRow(l, status, 0);
    capturedText = text("", 17, Color.WHITE);
    capturedText.setGravity(Gravity.START);
    capturedText.setPadding(dp(12), dp(8), dp(12), dp(8));
    capturedText.setBackground(round(0x66000000, 14));
    addRow(l, capturedText, 8);
    l.addView(new View(this), new LinearLayout.LayoutParams(1, 0, 1));
    addRow(l, buttonBar(
        button("Urungkan", R.drawable.ic_undo, 0xFFEA580C, true, this::undo),
        button("Kamera", R.drawable.ic_camera, 0xFF7C3AED, true, this::nextCamera),
        button("Tema", R.drawable.ic_palette, 0xFF059669, true, this::nextTheme),
        button("Menu", R.drawable.ic_menu, 0xFF4F6BE8, true, this::showGameMenu)), 0);
    return l;
  }

  private LinearLayout buttonBar(Button... buttons) {
    LinearLayout bar = new LinearLayout(this);
    for (Button b : buttons) {
      LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1);
      p.setMargins(dp(4), 0, dp(4), 0);
      bar.addView(b, p);
    }
    return bar;
  }

  private void show(AlertDialog.Builder builder) {
    dismiss();
    dialog = builder.show();
  }

  private void dismiss() {
    if (dialog != null) dialog.dismiss();
    dialog = null;
  }

  private void showMenu() {
    stopThinking();
    dismiss();
    playing = false;
    board.menu = true;
    Board3D.Scene scene = new Board3D.Scene();
    scene.board = Chess.start().board;
    board.scene = scene;
    menu.setVisibility(View.VISIBLE);
    hud.setVisibility(View.GONE);
    checkText.setVisibility(View.GONE);
    continueButton.setVisibility(prefs.contains("moves") ? View.VISIBLE : View.GONE);
    colorButton.setText("Warna: " + colorName(player));
    sound.silenceClips();
    sound.music(false);
    updater.check(false); // dibatasi sekali per jam
  }

  private void showGameMenu() {
    String[] items = {"Menu utama", "Mulai ulang", "Ganti warna", "Suara: " + (sound.on ? "Nyala" : "Mati"), "Cara bermain"};
    show(new AlertDialog.Builder(this).setTitle("Menu").setItems(items, (d, which) -> {
      if (which == 0) showMenu();
      else if (which == 1) newGame(vsBot, level);
      else if (which == 2) swapColor();
      else if (which == 3) {
        sound.on = !sound.on;
        prefs.edit().putBoolean("sound", sound.on).apply();
        if (!sound.on) sound.silenceClips();
        sound.music(true);
      } else showGuide();
    }));
  }

  private void showGuide() {
    TextView t = new TextView(this);
    t.setTextSize(15);
    t.setPadding(dp(22), dp(8), dp(22), dp(8));
    t.setText(Html.fromHtml(
        "<h3>Tujuan</h3>Putih jalan dulu. Menang dengan <b>skakmat</b>: raja lawan diserang dan tidak bisa lolos."
        + "<h3>Kontrol</h3>Ketuk bidakmu, lalu titik hijau untuk jalan. Cincin merah berarti bisa dimakan.<br>"
        + "Geser untuk memutar papan, cubit untuk memperbesar, tombol <b>Kamera</b> untuk sudut cepat."
        + "<h3>Gerak bidak</h3><b>Raja</b>: 1 kotak ke segala arah.<br><b>Menteri</b> (9): lurus dan diagonal.<br>"
        + "<b>Benteng</b> (5): lurus.<br><b>Gajah</b> (3): diagonal.<br><b>Kuda</b> (3): bentuk L, bisa melompat.<br>"
        + "<b>Pion</b> (1): maju 1 (2 dari awal), makan menyerong."
        + "<h3>Aturan khusus</h3><b>Rokade</b>: raja geser 2 kotak ke arah benteng, jika keduanya belum pernah jalan, "
        + "jalur kosong, dan raja tidak sedang atau melewati skak.<br><b>En passant</b>: pion lawan yang baru maju 2 "
        + "kotak ke samping pionmu boleh dimakan menyerong, hanya pada giliran itu.<br><b>Promosi</b>: pion di ujung "
        + "papan berubah jadi bidak lain.<br><b>Seri</b>: pat, bidak tidak cukup, posisi terulang 3 kali, atau 50 langkah."
        + "<h3>Tips</h3>Kuasai tengah, keluarkan kuda dan gajah lebih awal, amankan raja dengan rokade."));
    ScrollView scroll = new ScrollView(this);
    scroll.addView(t);
    show(new AlertDialog.Builder(this).setTitle("Cara Bermain").setView(scroll).setPositiveButton("Tutup", null));
  }

  private static String colorName(int color) { return color == 1 ? "Putih" : "Hitam"; }

  private void swapColor() {
    if (playing && !moves.isEmpty()) {
      show(new AlertDialog.Builder(this).setMessage("Ganti warna akan memulai ulang permainan. Lanjut?")
          .setPositiveButton("Ya", (d, w) -> flipColor()).setNegativeButton("Batal", null));
    } else flipColor();
  }

  private void flipColor() {
    player = -player;
    prefs.edit().putInt("color", player).apply();
    colorButton.setText("Warna: " + colorName(player));
    if (playing) newGame(vsBot, level);
  }

  private void nextCamera() {
    cameraStep = (cameraStep + 1) % 3;
    board.resetCamera((player < 0) != (cameraStep == 2));
    if (cameraStep == 1) board.topView();
  }

  private void nextTheme() {
    board.theme = (board.theme + 1) % Board3D.THEME_COUNT;
    prefs.edit().putInt("theme", board.theme).apply();
  }

  // ---------- alur permainan ----------
  private Chess current() { return states.get(states.size() - 1); }

  private boolean botTurn() { return vsBot && current().turn != player; }

  private void newGame(boolean bot, int newLevel) {
    vsBot = bot;
    level = newLevel;
    moves.clear();
    openGame();
    sound.clip(R.raw.gmmulai);
  }

  private void resumeGame() {
    vsBot = prefs.getBoolean("bot", false);
    level = prefs.getInt("level", 1);
    player = prefs.getInt("color", 1);
    moves.clear();
    try {
      for (String m : prefs.getString("moves", "").split(",")) if (!m.isEmpty()) moves.add(Integer.parseInt(m));
      openGame();
    } catch (RuntimeException broken) { // simpanan rusak: buang
      prefs.edit().remove("moves").apply();
      showMenu();
    }
  }

  private void openGame() {
    stopThinking();
    dismiss();
    states.clear();
    states.add(Chess.start());
    for (int m : moves) states.add(current().apply(m));
    playing = true;
    over = false;
    selected = -1;
    legal.clear();
    cameraStep = 0;
    board.menu = false;
    board.resetCamera(player < 0);
    menu.setVisibility(View.GONE);
    hud.setVisibility(View.VISIBLE);
    checkText.setVisibility(View.GONE);
    save();
    refresh(-1);
    sound.silenceClips();
    sound.music(true);
    think();
  }

  private void save() {
    SharedPreferences.Editor e = prefs.edit();
    if (over) e.remove("moves");
    else {
      StringBuilder s = new StringBuilder();
      for (int m : moves) s.append(m).append(',');
      e.putString("moves", s.toString()).putBoolean("bot", vsBot).putInt("level", level).putInt("color", player);
    }
    e.apply();
  }

  /** Gambar ulang. animate = indeks langkah yang dianimasikan, atau -1. */
  private void refresh(int animate) {
    Chess now = current();
    Board3D.Scene s = new Board3D.Scene();
    s.board = now.board;
    s.selected = selected;
    for (int m : legal) s.targets.add(Chess.to(m));
    if (!moves.isEmpty()) {
      int last = moves.get(moves.size() - 1);
      s.lastFrom = Chess.from(last);
      s.lastTo = Chess.to(last);
    }
    if (now.inCheck()) s.check = now.kingSquare(now.turn);
    if (animate >= 0) {
      Chess before = states.get(animate);
      int m = moves.get(animate), from = Chess.from(m), to = Chess.to(m);
      s.animFrom = from;
      s.animTo = to;
      s.takenSquare = before.captureSquare(m);
      if (s.takenSquare >= 0) s.animTaken = before.board[s.takenSquare];
      if (Math.abs(before.board[from]) == Chess.K && Math.abs(to - from) == 2) {
        s.rookFrom = to > from ? from + 3 : from - 4;
        s.rookTo = (from + to) / 2;
      }
      s.start = System.currentTimeMillis();
    } else { // pertahankan animasi yang sedang berjalan
      Board3D.Scene old = board.scene;
      if (System.currentTimeMillis() - old.start < 450 && old.board == now.board) {
        s.animFrom = old.animFrom;
        s.animTo = old.animTo;
        s.animTaken = old.animTaken;
        s.takenSquare = old.takenSquare;
        s.rookFrom = old.rookFrom;
        s.rookTo = old.rookTo;
        s.start = old.start;
      }
    }
    board.scene = s;
    status.setText(over ? "Permainan selesai" : botTurn() ? "Bot sedang berpikir…" : "Giliran " + colorName(now.turn));
    showCaptured();
  }

  private void showCaptured() {
    StringBuilder[] taken = {new StringBuilder(), new StringBuilder()}; // dimakan putih, dimakan hitam
    int[] points = {0, 0, 1, 3, 3, 5, 9, 0};
    int lead = 0;
    for (int i = 0; i < moves.size(); i++) {
      int sq = states.get(i).captureSquare(moves.get(i));
      if (sq < 0) continue;
      int p = states.get(i).board[sq];
      taken[p < 0 ? 0 : 1].append(" ♟♞♝♜♛♚".charAt(Math.abs(p))).append('︎');
      lead += (p < 0 ? 1 : -1) * points[Math.abs(p)];
    }
    capturedText.setText("Putih  " + taken[0] + (lead > 0 ? "  +" + lead : "")
        + "\nHitam  " + taken[1] + (lead < 0 ? "  +" + -lead : ""));
  }

  private void tapSquare(int square) {
    if (!playing || over || botTurn()) return;
    List<Integer> matches = new ArrayList<>();
    for (int m : legal) if (Chess.to(m) == square) matches.add(m);
    if (matches.size() > 1) { // promosi
      show(new AlertDialog.Builder(this).setTitle("Promosi pion")
          .setItems(new String[] {"Menteri", "Benteng", "Gajah", "Kuda"}, (d, which) -> commit(matches.get(which))));
      return;
    }
    if (matches.size() == 1) {
      commit(matches.get(0));
      return;
    }
    boolean own = current().board[square] * current().turn > 0;
    boolean again = square == selected;
    if (own && !again) sound.fx("select");
    else if (selected >= 0 && !again) sound.fx("invalid");
    selected = own && !again ? square : -1;
    legal = selected >= 0 ? current().legal(selected) : new ArrayList<>();
    refresh(-1);
  }

  private void commit(int m) {
    Chess before = current(), next = before.apply(m);
    int taken = before.captureSquare(m);
    boolean castled = Math.abs(before.board[Chess.from(m)]) == Chess.K && Math.abs(Chess.to(m) - Chess.from(m)) == 2;
    moves.add(m);
    states.add(next);
    selected = -1;
    legal = new ArrayList<>();

    int result = next.result(), seen = 0;
    String key = next.key();
    for (Chess s : states) if (s.key().equals(key)) seen++;
    if (result == Chess.PLAYING && seen >= 3) result = REPETITION;
    over = result != Chess.PLAYING;
    save();
    refresh(moves.size() - 1);

    sound.fx(Chess.promo(m) != 0 ? "promote" : taken >= 0 ? "capture" : castled ? "castle" : "move");
    if (taken >= 0) {
      board.celebrate(taken, 36);
      buzz(45);
    }
    if (over) end(result);
    else {
      if (next.inCheck()) flashCheck();
      think();
    }
  }

  private void buzz(int ms) {
    Vibrator v = (Vibrator) getSystemService(VIBRATOR_SERVICE);
    if (v != null) v.vibrate(ms);
  }

  private void flashCheck() {
    sound.clip(R.raw.skak);
    sound.fx("check");
    buzz(150);
    checkText.setVisibility(View.VISIBLE);
    checkText.setScaleX(0.3f);
    checkText.setScaleY(0.3f);
    checkText.animate().scaleX(1).scaleY(1).setDuration(250);
    handler.postDelayed(() -> checkText.setVisibility(View.GONE), 1000);
  }

  private void end(int result) {
    int winner = -current().turn;
    boolean mate = result == Chess.MATE, won = mate && (!vsBot || winner == player);
    String title = !mate ? "Hasil Seri" : !vsBot ? "Skakmat!" : won ? "Selamat, kamu menang!" : "Kamu kalah";
    String message = mate ? colorName(winner) + " memenangkan permainan."
        : result == Chess.STALEMATE ? "Pat: tidak ada langkah sah."
        : result == Chess.MATERIAL ? "Bidak tersisa tidak cukup untuk skakmat."
        : result == REPETITION ? "Posisi yang sama terulang tiga kali." : "Aturan 50 langkah.";
    if (mate) sound.clip(R.raw.skakmat);
    handler.postDelayed(() -> {
      sound.music(false);
      sound.clip(!mate ? R.raw.seri : won ? R.raw.menang : R.raw.kalah);
      if (won) {
        sound.fx("win");
        for (int i = 0; i < 5; i++) handler.postDelayed(() -> board.celebrate(-1, 60), i * 280);
      }
      handler.postDelayed(() -> show(new AlertDialog.Builder(this).setTitle(title).setMessage(message)
          .setPositiveButton("Main lagi", (d, w) -> newGame(vsBot, level))
          .setNegativeButton("Menu utama", (d, w) -> showMenu())
          .setNeutralButton("Bagikan", (d, w) -> share(title + " " + message))), won ? 1500 : 200);
    }, 900);
  }

  private void share(String message) {
    Intent send = new Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, "Catur Master: " + message);
    startActivity(Intent.createChooser(send, "Bagikan hasil"));
  }

  private void stopThinking() {
    generation++;
    handler.removeCallbacksAndMessages(null);
  }

  private void think() {
    if (over || !botTurn()) return;
    final int ticket = generation, strength = level;
    final Chess position = current();
    handler.postDelayed(() -> brain.execute(() -> {
      int m = position.bestMove(strength, new Random());
      runOnUiThread(() -> {
        if (ticket == generation && m >= 0) commit(m);
      });
    }), 600);
  }

  private void undo() {
    int index = moves.size() - 1; // lawan bot: mundur sampai giliran pemain
    while (index >= 0 && vsBot && states.get(index).turn != player) index--;
    if (over || index < 0) {
      Toast.makeText(this, "Tidak ada langkah untuk dibatalkan.", Toast.LENGTH_SHORT).show();
      return;
    }
    moves.subList(index, moves.size()).clear();
    int step = cameraStep;
    openGame();
    cameraStep = step;
    sound.fx("undo");
  }

  // ---------- siklus hidup ----------
  @Override
  public void onBackPressed() {
    if (playing) showMenu();
    else super.onBackPressed();
  }

  @Override
  protected void onPause() {
    super.onPause();
    board.onPause();
    sound.music(false);
    sound.silenceClips();
  }

  @Override
  protected void onResume() {
    super.onResume();
    board.onResume();
    if (playing && !over) sound.music(true);
    if (!playing) updater.check(false); // jangan menyela permainan
  }

  @Override
  protected void onDestroy() {
    super.onDestroy();
    stopThinking();
    dismiss();
    brain.shutdownNow();
    sound.release();
  }
}
