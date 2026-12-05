package com.riyan.caturmaster;

import android.app.Activity;
import android.app.Dialog;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.Vibrator;
import android.media.AudioManager;
import android.view.animation.OvershootInterpolator;
import android.widget.SeekBar;
import android.widget.Switch;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;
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
  private TextView status, capturedText, checkText, hintText;
  private long lastBack;
  private Button continueButton, colorButton;
  private Dialog dialog;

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
    applyVolume();
    setVolumeControlStream(AudioManager.STREAM_MUSIC); // tombol volume HP mengatur game
    Popup.clickSound = () -> sound.fx("click");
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
    hintText = text("", 15, Color.WHITE);
    hintText.setBackground(round(0xEE2B1B55, 40));
    hintText.setPadding(dp(22), dp(12), dp(22), dp(12));
    hintText.setVisibility(View.GONE);
    FrameLayout.LayoutParams low = new FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
    low.bottomMargin = dp(130);
    root.addView(hintText, low);
    setContentView(root);
    showMenu();
    if (!updater.version().equals(prefs.getString("seen", ""))) { // sekali setelah pasang/update
      prefs.edit().putString("seen", updater.version()).apply();
      updater.history();
    }
  }

  // ---------- tampilan ----------
  private int dp(float v) { return Popup.dp(this, v); }

  private TextView text(String value, float size, int color) { return Popup.text(this, value, size, color); }

  private android.graphics.drawable.GradientDrawable round(int color, int radius) { return Popup.round(this, color, radius); }

  private Button button(String label, int icon, int color, boolean iconOnTop, Runnable action) {
    Button b = Popup.button(this, label, icon, color, action);
    if (iconOnTop) {
      Drawable d = getDrawable(icon);
      d.setBounds(0, 0, dp(26), dp(26));
      b.setCompoundDrawables(null, d, null, null);
      b.setCompoundDrawablePadding(0);
      b.setTextSize(12);
      b.setSingleLine(true);
      b.setPadding(dp(2), dp(10), dp(2), dp(12));
    } else {
      b.setTextSize(17);
      b.setGravity(Gravity.CENTER_VERTICAL);
      b.setPadding(dp(20), dp(12), dp(20), dp(16));
    }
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
    TextView title = Popup.shiny(this, "CATUR\nMASTER", 46);
    title.setLetterSpacing(0.08f);
    title.setLineSpacing(0, 0.9f);
    addRow(l, title, 4);
    TextView tagline = text("♞  Duel otak di papan 3D  ♞", 15, 0xFFE9DDFF);
    tagline.setTypeface(Typeface.create(Typeface.SERIF, Typeface.ITALIC));
    addRow(l, tagline, 6);
    l.addView(new View(this), new LinearLayout.LayoutParams(1, 0, 1));
    addRow(l, continueButton = button("Lanjutkan", R.drawable.ic_play, 0xFFEA580C, false, this::resumeGame), 10);
    addRow(l, button("Pemain vs Pemain", R.drawable.ic_users, 0xFF4F6BE8, false, () -> newGame(false, level)), 10);
    addRow(l, button("Lawan Bot", R.drawable.ic_robot, 0xFFDB2777, false, this::chooseLevel), 10);
    addRow(l, colorButton = button("", R.drawable.ic_swap, 0xFF7C3AED, false, this::swapColor), 10);
    addRow(l, buttonBar(
        button("Panduan", R.drawable.ic_book, 0xFFD97706, true, this::showGuide),
        button("Suara", R.drawable.ic_sound, 0xFFDB2777, true, this::showSound),
        button("Bagikan", R.drawable.ic_share, 0xFF059669, true, () -> updater.share()),
        button("Riwayat", R.drawable.ic_update, 0xFF0284C7, true, () -> updater.history())), 10);
    addRow(l, text("© Riyan 2025  •  v" + updater.version(), 12, 0x99FFFFFF), 10);
    return l;
  }

  private LinearLayout buildHud() {
    LinearLayout l = column();
    l.setPadding(dp(12), dp(14), dp(12), dp(10));
    status = text("", 19, Color.WHITE);
    status.setTypeface(Typeface.create(Typeface.SERIF, Typeface.BOLD));
    status.setShadowLayer(4, 0, 2, 0xAA000000);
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

  private void show(Popup popup) {
    dismiss();
    dialog = popup;
    popup.show();
  }

  private void dismiss() {
    if (dialog != null) dialog.dismiss();
    dialog = null;
  }

  private final Runnable hideHint = () -> hintText.setVisibility(View.GONE);

  /** Pesan singkat di bawah layar. */
  private void hint(String message) {
    hintText.setText(message);
    hintText.animate().cancel();
    hintText.setVisibility(View.VISIBLE);
    hintText.setAlpha(0);
    hintText.setTranslationY(dp(30));
    hintText.animate().alpha(1).translationY(0).setDuration(220).start();
    handler.removeCallbacks(hideHint);
    handler.postDelayed(hideHint, 1900);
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
  }

  private void chooseLevel() {
    show(new Popup(this, "Pilih Lawanmu", R.drawable.ic_robot, Popup.PINK)
        .message("Seberapa berani kamu hari ini?")
        .button("Mudah  ★☆☆  Santai dulu", 0, Popup.GREEN, () -> newGame(true, 0))
        .button("Sedang  ★★☆  Mulai serius", 0, Popup.ORANGE, () -> newGame(true, 1))
        .button("Sulit  ★★★  Siap kalah?", 0, Popup.RED, () -> newGame(true, 2))
        .button("Batal", 0, Popup.GREY, () -> {}));
  }

  private void showGameMenu() {
    show(new Popup(this, "Jeda Permainan", R.drawable.ic_menu, Popup.BLUE)
        .button("Lanjut bermain", R.drawable.ic_play, Popup.GREEN, () -> {})
        .button("Mulai ulang", R.drawable.ic_undo, Popup.ORANGE, () -> newGame(vsBot, level))
        .button("Ganti warna", R.drawable.ic_swap, Popup.PURPLE, this::swapColor)
        .button("Atur suara", R.drawable.ic_sound, Popup.PINK, this::showSound)
        .button("Cara bermain", R.drawable.ic_book, 0xFFD97706, this::showGuide)
        .button("Menu utama", R.drawable.ic_home, Popup.BLUE, this::showMenu));
  }

  // ---------- suara ----------
  private int musicPercent() { return prefs.getInt("musik", prefs.getBoolean("sound", true) ? 55 : 0); }

  private int effectPercent() { return prefs.getInt("efek", prefs.getBoolean("sound", true) ? 100 : 0); }

  private void applyVolume() { sound.levels(musicPercent(), effectPercent()); }

  private static String volumeLabel(String label, int percent) { return label + "   " + (percent == 0 ? "mati" : percent + "%"); }

  private View slider(String label, String key, int value, int color) {
    LinearLayout box = Popup.section(this, volumeLabel(label, value), color, null);
    TextView heading = (TextView) box.getChildAt(0);
    SeekBar bar = new SeekBar(this);
    bar.setMax(100);
    bar.setProgress(value);
    bar.setContentDescription(label);
    bar.setProgressTintList(android.content.res.ColorStateList.valueOf(Popup.mix(color, Color.WHITE, 0.3f)));
    bar.setThumbTintList(android.content.res.ColorStateList.valueOf(Popup.GOLD));
    bar.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
      @Override public void onProgressChanged(SeekBar s, int progress, boolean fromUser) {
        heading.setText(volumeLabel(label, progress));
        prefs.edit().putInt(key, progress).apply();
        applyVolume();
        sound.music(true); // supaya perubahan langsung terdengar
      }
      @Override public void onStartTrackingTouch(SeekBar s) {}
      @Override public void onStopTrackingTouch(SeekBar s) {
        if (key.equals("efek")) sound.fx("promote");
      }
    });
    Popup.addRow(box, bar, 8);
    return box;
  }

  private void showSound() {
    Switch vibrate = new Switch(this);
    vibrate.setText("📳  Getar");
    vibrate.setTextColor(Color.WHITE);
    vibrate.setTextSize(16);
    vibrate.setPadding(dp(14), dp(8), dp(14), dp(8));
    vibrate.setChecked(prefs.getBoolean("getar", true));
    vibrate.setOnCheckedChangeListener((v, checked) -> {
      prefs.edit().putBoolean("getar", checked).apply();
      if (checked) buzz(60);
    });
    Popup popup = new Popup(this, "Atur Suara", R.drawable.ic_sound, Popup.PINK)
        .add(slider("🎵 Musik latar", "musik", musicPercent(), Popup.PURPLE), 10)
        .add(slider("🔊 Efek suara", "efek", effectPercent(), Popup.SKY), 10)
        .add(vibrate, 10)
        .button("Selesai", 0, Popup.GREEN, () -> {});
    popup.setOnDismissListener(d -> {
      if (!playing || over) sound.music(false);
    });
    show(popup);
    sound.music(true);
  }

  // ---------- panduan ----------
  private View pieceRow(String glyph, String name, String moveText) {
    LinearLayout row = new LinearLayout(this);
    row.setGravity(Gravity.CENTER_VERTICAL);
    TextView icon = text(glyph + "\uFE0E", 34, Popup.GOLD);
    icon.setShadowLayer(8, 0, 3, 0xCC000000);
    row.addView(icon, new LinearLayout.LayoutParams(dp(52), -2));
    LinearLayout words = Popup.column(this);
    TextView title = text(name, 15, Color.WHITE);
    title.setTypeface(Typeface.DEFAULT_BOLD);
    title.setGravity(Gravity.START);
    TextView detail = text(moveText, 13, 0xFFCFC8E8);
    detail.setGravity(Gravity.START);
    words.addView(title);
    words.addView(detail);
    row.addView(words, new LinearLayout.LayoutParams(0, -2, 1));
    return row;
  }

  private void showGuide() {
    LinearLayout pieces = Popup.section(this, "⚔️ Pasukanmu", Popup.GREEN, null);
    String[][] army = {{"♚", "Raja", "1 kotak ke segala arah"}, {"♛", "Menteri  •  9 poin", "Lurus dan diagonal sejauh apa pun"},
        {"♜", "Benteng  •  5 poin", "Lurus: maju, mundur, samping"}, {"♝", "Gajah  •  3 poin", "Diagonal saja"},
        {"♞", "Kuda  •  3 poin", "Bentuk huruf L, bisa melompat"}, {"♟", "Pion  •  1 poin", "Maju 1 (2 dari awal), makan menyerong"}};
    for (String[] a : army) Popup.addRow(pieces, pieceRow(a[0], a[1], a[2]), 8);
    show(new Popup(this, "Cara Bermain", R.drawable.ic_book, 0xFFD97706)
        .add(Popup.section(this, "🎯 Tujuan", Popup.ORANGE, "Putih jalan dulu. Menang dengan SKAKMAT: raja lawan diserang dan tidak bisa lolos."), 8)
        .add(Popup.section(this, "👆 Kontrol", Popup.SKY, "Ketuk bidakmu, lalu titik hijau untuk jalan. Cincin merah berarti bisa dimakan.\nGeser untuk memutar papan, cubit untuk memperbesar."), 10)
        .add(pieces, 10)
        .add(Popup.section(this, "✨ Jurus khusus", Popup.PURPLE, "Rokade: raja geser 2 kotak ke arah benteng, jika keduanya belum pernah jalan, jalur kosong, dan raja tidak sedang atau melewati skak.\n\nEn passant: pion lawan yang baru maju 2 kotak ke samping pionmu boleh dimakan menyerong, hanya pada giliran itu.\n\nPromosi: pion di ujung papan berubah jadi bidak lain."), 10)
        .add(Popup.section(this, "🤝 Seri", Popup.BLUE, "Pat, bidak tidak cukup, posisi terulang 3 kali, atau 50 langkah."), 10)
        .add(Popup.section(this, "🏆 Tips juara", Popup.PINK, "Kuasai tengah. Keluarkan kuda dan gajah lebih awal. Amankan raja dengan rokade."), 10)
        .button("Siap bertanding!", R.drawable.ic_play, Popup.GREEN, () -> {}));
  }

  private static String colorName(int color) { return color == 1 ? "Putih" : "Hitam"; }

  private void swapColor() {
    if (playing && !moves.isEmpty()) {
      show(new Popup(this, "Tukar Pasukan?", R.drawable.ic_swap, Popup.PURPLE)
          .message("Ganti warna akan memulai ulang permainan ini.")
          .button("Ya, tukar!", R.drawable.ic_swap, Popup.PURPLE, this::flipColor)
          .button("Batal", 0, Popup.GREY, () -> {}));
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
    showStatus(over ? "🏁 Permainan selesai" : botTurn() ? "🤖 Bot sedang berpikir…"
        : (now.turn == 1 ? "♔\uFE0E " : "♚\uFE0E ") + "Giliran " + colorName(now.turn), now.turn);
    showCaptured();
  }

  /** Papan status berganti warna sesuai giliran dan memantul saat teksnya berubah. */
  private void showStatus(String message, int turn) {
    if (message.contentEquals(status.getText())) return;
    status.setText(message);
    android.graphics.drawable.GradientDrawable bg = turn == 1
        ? Popup.gradient(this, 18, 0xEEB7791F, 0xEE5C3A0C) : Popup.gradient(this, 18, 0xEE4C3FB0, 0xEE17103A);
    bg.setStroke(dp(2), Popup.GOLD);
    status.setBackground(bg);
    status.setPadding(dp(12), dp(12), dp(12), dp(12));
    status.setScaleX(0.85f);
    status.setScaleY(0.85f);
    status.animate().scaleX(1).scaleY(1).setDuration(300).setInterpolator(new OvershootInterpolator(3)).start();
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
      Popup popup = new Popup(this, "Naik Pangkat!", R.drawable.ic_trophy, Popup.PURPLE).message("Pionmu sampai di ujung. Jadi apa?");
      String[] names = {"♛\uFE0E  Menteri", "♜\uFE0E  Benteng", "♝\uFE0E  Gajah", "♞\uFE0E  Kuda"};
      int[] colors = {Popup.PINK, Popup.BLUE, Popup.GREEN, Popup.ORANGE};
      for (int i = 0; i < 4; i++) {
        int choice = matches.get(i);
        popup.button(names[i], 0, colors[i], () -> commit(choice));
      }
      show(popup);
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
    if (v != null && prefs.getBoolean("getar", true)) v.vibrate(ms);
  }

  private void flashCheck() {
    sound.clip(R.raw.skak);
    sound.fx("check");
    buzz(150);
    checkText.setVisibility(View.VISIBLE);
    checkText.setRotation(-12);
    checkText.setScaleX(0.3f);
    checkText.setScaleY(0.3f);
    checkText.animate().rotation(0).scaleX(1).scaleY(1).setDuration(250);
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
      handler.postDelayed(() -> show(new Popup(this, title, won ? R.drawable.ic_trophy : R.drawable.ic_robot,
          won ? 0xFFD97706 : mate ? Popup.RED : Popup.SKY)
          .message((won ? "🎉  " : mate ? "💪  " : "🤝  ") + message + "\n" + (moves.size() + 1) / 2 + " langkah dimainkan.")
          .button("Main lagi", R.drawable.ic_play, Popup.GREEN, () -> newGame(vsBot, level))
          .button("Bagikan hasil", R.drawable.ic_share, Popup.PURPLE, () -> share(title + " " + message))
          .button("Menu utama", R.drawable.ic_home, Popup.BLUE, this::showMenu)), won ? 1500 : 200);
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
      hint("Tidak ada langkah untuk dibatalkan.");
      return;
    }
    moves.subList(index, moves.size()).clear();
    int step = cameraStep;
    openGame();
    cameraStep = step;
    sound.fx("undo");
  }

  // ---------- siklus hidup ----------
  /** Tekan Kembali dua kali (selang < 2 detik) memunculkan konfirmasi keluar. */
  @Override
  public void onBackPressed() {
    long now = System.currentTimeMillis();
    boolean twice = now - lastBack < 2000;
    lastBack = now;
    if (twice && !playing) {
      confirmExit();
      return;
    }
    if (playing) showMenu(); // tekan pertama saat bermain: ke menu, permainan tersimpan
    hint("Tekan sekali lagi untuk keluar");
  }

  private void confirmExit() {
    hideHint.run();
    show(new Popup(this, "Mau Keluar?", R.drawable.ic_exit, Popup.RED)
        .message("Papan catur akan merindukanmu… 🥺\nPermainan yang belum selesai tetap tersimpan.")
        .button("Lanjut main", R.drawable.ic_play, Popup.GREEN, () -> {})
        .button("Ya, keluar", R.drawable.ic_exit, Popup.RED, this::finish));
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
    updater.check(); // begitu aplikasi dibuka, tawarkan versi baru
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
