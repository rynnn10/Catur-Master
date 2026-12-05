package com.riyan.caturmaster;

import android.app.Activity;
import android.app.Dialog;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.media.AudioManager;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.Vibrator;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.animation.OvershootInterpolator;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.SeekBar;
import android.widget.Switch;
import android.widget.TextView;
import java.util.ArrayList;
import java.util.List;
import java.util.Random;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

public class MainActivity extends Activity {
  private static final int REPETITION = 5;
  private static final int PVP = 0, CPU = 1, ONLINE = 2;

  private final Handler handler = new Handler(Looper.getMainLooper());
  private final ExecutorService brain = Executors.newSingleThreadExecutor();
  private final List<View> tiles = new ArrayList<>();
  private SharedPreferences prefs;
  private Sound sound;
  private Updater updater;
  private Online online;
  private Board3D board;
  private FrameLayout root;
  private LinearLayout menu, hud;
  private TextView status, checkText, hintText;
  private Widgets.Captured captured;
  private View continueTile;
  private Button undoButton;
  private Dialog dialog;
  private long lastBack;

  // keadaan permainan: cukup daftar langkah, posisi dibangun ulang darinya
  private final List<Integer> moves = new ArrayList<>();
  private final List<Chess> states = new ArrayList<>();
  private boolean over, playing;
  private int mode, level = 2, player = 1, selected = -1, generation, cameraStep, onlineColor = 1;
  private String opponent = "";
  private List<Integer> legal = new ArrayList<>();

  @Override
  protected void onCreate(Bundle saved) {
    super.onCreate(saved);
    prefs = getSharedPreferences("catur", MODE_PRIVATE);
    T.english = prefs.getBoolean("english", false);
    sound = new Sound(this);
    sound.track(prefs.getInt("lagu", 0));
    updater = new Updater(this);
    online = new Online(this, prefs);
    applyVolume();
    setVolumeControlStream(AudioManager.STREAM_MUSIC); // tombol volume HP mengatur game
    Popup.clickSound = () -> sound.fx("click");
    player = prefs.getInt("color", 1);
    level = prefs.getInt("tingkat", 2);
    board = new Board3D(this);
    board.theme = prefs.getInt("theme", 0) % Board3D.THEMES.length;
    board.onSquare = this::tapSquare;

    root = new FrameLayout(this);
    root.addView(board);
    buildUi();
    setContentView(root);
    showMenu();
    if (!updater.version().equals(prefs.getString("seen", ""))) { // sekali setelah pasang/update
      prefs.edit().putString("seen", updater.version()).apply();
      updater.history();
    }
  }

  // ---------- tampilan ----------
  /** Semua tampilan di atas papan; dibangun ulang saat bahasa diganti (papan 3D dibiarkan). */
  private void buildUi() {
    root.removeViews(1, root.getChildCount() - 1);
    tiles.clear();
    root.addView(menu = buildMenu());
    root.addView(hud = buildHud());
    checkText = text(T.s("SKAK!", "CHECK!"), 44, Color.WHITE);
    checkText.setBackground(round(0xDDE11D48, 100));
    checkText.setPadding(dp(36), dp(10), dp(36), dp(14));
    checkText.setVisibility(View.GONE);
    root.addView(checkText, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));
    hintText = text("", 15, Color.WHITE);
    hintText.setBackground(round(0xF22B1B55, 40));
    hintText.setPadding(dp(22), dp(12), dp(22), dp(12));
    hintText.setVisibility(View.GONE);
    hintText.setElevation(dp(20));
    FrameLayout.LayoutParams low = new FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
    low.bottomMargin = dp(130);
    root.addView(hintText, low);
  }

  private int dp(float v) { return Popup.dp(this, v); }

  private TextView text(String value, float size, int color) { return Popup.text(this, value, size, color); }

  private GradientDrawable round(int color, int radius) { return Popup.round(this, color, radius); }

  /** Tombol kecil dengan ikon di atas tulisan. */
  private Button small(String label, int icon, int color, Runnable action) {
    Button b = Popup.button(this, label, 0, color, action);
    Drawable d = getDrawable(icon);
    d.setBounds(0, 0, dp(26), dp(26));
    b.setCompoundDrawables(null, d, null, null);
    b.setTextSize(11);
    b.setSingleLine(true);
    b.setPadding(dp(2), dp(9), dp(2), dp(11));
    return b;
  }

  private LinearLayout rowOf(int margin, View... children) {
    LinearLayout bar = new LinearLayout(this);
    bar.setClipChildren(false);
    for (View child : children) {
      LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.MATCH_PARENT, 1);
      p.setMargins(dp(margin), 0, dp(margin), 0);
      bar.addView(child, p);
    }
    return bar;
  }

  private void addRow(LinearLayout parent, View child, int top) { Popup.addRow(parent, child, top); }

  private <V extends View> V track(V view) {
    tiles.add(view);
    return view;
  }

  private View nav(int icon, String name, int color, Runnable action) {
    return track(Widgets.nav(this, icon, name, color, tiles.size(), action));
  }

  private View card(int icon, String title, String subtitle, int color, Runnable action) {
    return track(Widgets.card(this, icon, title, subtitle, color, tiles.size(), action));
  }

  private LinearLayout buildMenu() {
    LinearLayout l = Popup.column(this);
    l.setPadding(dp(14), dp(18), dp(14), dp(10));
    l.setClipChildren(false);
    TextView title = Popup.shiny(this, "CATUR\nMASTER", 42);
    title.setLetterSpacing(0.08f);
    title.setLineSpacing(0, 0.9f);
    addRow(l, title, 0);
    TextView tagline = text(T.s("Duel otak di papan 3D", "A battle of minds in 3D"), 14, 0xFFE9DDFF);
    tagline.setTypeface(Typeface.create(Typeface.SERIF, Typeface.ITALIC));
    addRow(l, tagline, 4);
    l.addView(new View(this), new LinearLayout.LayoutParams(1, 0, 1));

    addRow(l, continueTile = track(Widgets.tile(this, R.drawable.ic_restart, T.s("Lanjutkan", "Continue"),
        T.s("Teruskan duel terakhir", "Resume your last duel"), 0xFFEA580C, tiles.size(), this::resumeGame)), 8);
    addRow(l, track(Widgets.hero(this, R.drawable.ic_online, T.s("Mabar Online", "Play Online"),
        T.s("Tantang temanmu, rebut puncak skor", "Challenge friends, top the scores"), Popup.SKY, tiles.size(), () -> online.lobby())), 10);
    LinearLayout cards = rowOf(4,
        card(R.drawable.ic_robot, T.s("Komputer", "Computer"), T.s("6 tingkat", "6 levels"), Popup.PINK, this::chooseLevel),
        card(R.drawable.ic_users, T.s("2 Pemain", "2 Players"), T.s("Satu HP", "Same phone"), Popup.BLUE, () -> newGame(PVP)),
        card(R.drawable.ic_trophy, T.s("Skor", "Scores"), T.s("Para juara", "Champions"), 0xFFD97706, () -> online.leaderboard()));
    addRow(l, cards, 10);

    LinearLayout dock = rowOf(0,
        nav(R.drawable.ic_book, T.s("Panduan", "Guide"), 0xFF0D9488, this::showGuide),
        nav(R.drawable.ic_palette, T.s("Tema", "Themes"), Popup.GREEN, this::showThemes),
        nav(R.drawable.ic_gear, T.s("Setelan", "Settings"), Popup.PURPLE, this::showSettings),
        nav(R.drawable.ic_share, T.s("Bagikan", "Share"), 0xFFC2410C, () -> updater.share()),
        nav(R.drawable.ic_update, T.s("Riwayat", "History"), Popup.SKY, () -> updater.history()));
    GradientDrawable glass = round(0xB3140C2E, 28);
    glass.setStroke(dp(1), 0x66FFD67A);
    dock.setBackground(glass);
    dock.setPadding(dp(4), dp(10), dp(4), dp(8));
    addRow(l, dock, 12);
    addRow(l, text("© Riyan 2025  •  v" + updater.version(), 11, 0x99FFFFFF), 6);
    return l;
  }

  private LinearLayout buildHud() {
    LinearLayout l = Popup.column(this);
    l.setPadding(dp(12), dp(14), dp(12), dp(10));
    status = text("", 18, Color.WHITE);
    status.setTypeface(Typeface.create(Typeface.SERIF, Typeface.BOLD));
    status.setShadowLayer(4, 0, 2, 0xAA000000);
    status.setCompoundDrawablePadding(dp(12));
    status.setGravity(Gravity.CENTER_VERTICAL | Gravity.START);
    addRow(l, status, 0);
    addRow(l, captured = new Widgets.Captured(this), 8);
    l.addView(new View(this), new LinearLayout.LayoutParams(1, 0, 1));
    addRow(l, rowOf(4,
        undoButton = small(T.s("Urungkan", "Undo"), R.drawable.ic_undo, Popup.ORANGE, this::undo),
        small(T.s("Kamera", "Camera"), R.drawable.ic_camera, Popup.PURPLE, this::nextCamera),
        small(T.s("Tema", "Themes"), R.drawable.ic_palette, Popup.GREEN, this::showThemes),
        small(T.s("Menu", "Menu"), R.drawable.ic_menu, Popup.BLUE, this::showGameMenu)), 0);
    return l;
  }

  void show(Popup popup) {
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
  void hint(String message) {
    hintText.setText(message);
    hintText.animate().cancel();
    hintText.setVisibility(View.VISIBLE);
    hintText.setAlpha(0);
    hintText.setTranslationY(dp(30));
    hintText.animate().alpha(1).translationY(0).setDuration(220).start();
    handler.removeCallbacks(hideHint);
    handler.postDelayed(hideHint, 2200);
  }

  void showMenu() {
    stopThinking();
    dismiss();
    online.leave();
    playing = false;
    board.menu = true;
    Board3D.Scene scene = new Board3D.Scene();
    scene.board = Chess.start().board;
    board.scene = scene;
    menu.setVisibility(View.VISIBLE);
    hud.setVisibility(View.GONE);
    checkText.setVisibility(View.GONE);
    continueTile.setVisibility(prefs.contains("moves") ? View.VISIBLE : View.GONE);
    for (View t : tiles) Widgets.enter(t);
    sound.silenceClips();
    sound.music(false);
  }

  // ---------- pilihan lawan ----------
  private static String levelName(int i) {
    String[] id = {"Pemula", "Mudah", "Sedang", "Sulit", "Master", "Grandmaster"};
    String[] en = {"Beginner", "Easy", "Medium", "Hard", "Master", "Grandmaster"};
    return (T.english ? en : id)[i];
  }

  private void chooseLevel() {
    String[] note = {T.s("Jalan sesukanya", "Plays at random"), T.s("Masih sering lengah", "Often careless"),
        T.s("Mulai berpikir", "Starts thinking"), T.s("Jeli melihat peluang", "Spots chances"),
        T.s("Tangguh, berpikir lebih lama", "Tough, thinks longer"), T.s("Tidak mudah dijebak", "Hard to trap")};
    int[] colors = {0xFF0D9488, Popup.GREEN, Popup.SKY, Popup.ORANGE, Popup.RED, Popup.PURPLE};
    int[] icons = {R.drawable.ic_sparkle, R.drawable.ic_star, R.drawable.ic_flag, R.drawable.ic_swords, R.drawable.ic_trophy, R.drawable.ic_crown};
    Popup popup = new Popup(this, T.s("Lawan Komputer", "Versus Computer"), R.drawable.ic_robot, Popup.PINK);
    Button side = Popup.button(this, sideLabel(), R.drawable.ic_swap, Popup.GREY, () -> {});
    side.setOnClickListener(v -> {
      sound.fx("click");
      setSide(-player);
      side.setText(sideLabel());
    });
    popup.add(side, 8);
    for (int i = 0; i < Chess.LEVELS; i++) {
      int chosen = i;
      View row = Widgets.tile(this, icons[i], levelName(i), note[i], colors[i], i, () -> {
        level = chosen;
        prefs.edit().putInt("tingkat", chosen).apply();
        popup.dismiss();
        newGame(CPU);
      });
      popup.add(row, 8);
      Widgets.enter(row);
    }
    popup.button(T.s("Batal", "Cancel"), 0, Popup.GREY, () -> {});
    show(popup);
  }

  private String sideLabel() { return T.s("Kamu main: ", "You play: ") + colorName(player); }

  private void setSide(int color) {
    player = color;
    prefs.edit().putInt("color", color).apply();
  }

  private void showGameMenu() {
    Popup popup = new Popup(this, T.s("Jeda Permainan", "Paused"), R.drawable.ic_menu, Popup.BLUE)
        .button(T.s("Lanjut bermain", "Resume"), R.drawable.ic_play, Popup.GREEN, () -> {});
    if (mode != ONLINE) {
      popup.button(T.s("Mulai ulang", "Restart"), R.drawable.ic_undo, Popup.ORANGE, () -> newGame(mode));
      popup.button(T.s("Ganti warna", "Switch sides"), R.drawable.ic_swap, Popup.PURPLE, this::swapColor);
    }
    popup.button(T.s("Setelan", "Settings"), R.drawable.ic_gear, Popup.PINK, this::showSettings)
        .button(T.s("Cara bermain", "How to play"), R.drawable.ic_book, 0xFF0D9488, this::showGuide)
        .button(mode == ONLINE && !over ? T.s("Menyerah", "Resign") : T.s("Menu utama", "Main menu"), R.drawable.ic_home, Popup.BLUE, this::leaveGame);
    show(popup);
  }

  private void leaveGame() {
    if (mode != ONLINE || over) {
      showMenu();
      return;
    }
    show(new Popup(this, T.s("Menyerah?", "Resign?"), R.drawable.ic_flag, Popup.RED)
        .message(T.s("Keluar sekarang dihitung kalah.", "Leaving now counts as a loss."))
        .button(T.s("Lanjut bertarung", "Keep fighting"), R.drawable.ic_swords, Popup.GREEN, () -> {})
        .button(T.s("Ya, menyerah", "Yes, resign"), R.drawable.ic_flag, Popup.RED, this::showMenu));
  }

  private void swapColor() {
    Runnable flip = () -> {
      setSide(-player);
      newGame(mode);
    };
    if (moves.isEmpty()) flip.run();
    else show(new Popup(this, T.s("Tukar Pasukan?", "Swap Armies?"), R.drawable.ic_swap, Popup.PURPLE)
        .message(T.s("Ganti warna akan memulai ulang permainan ini.", "Switching sides restarts this game."))
        .button(T.s("Ya, tukar!", "Yes, swap!"), R.drawable.ic_swap, Popup.PURPLE, flip)
        .button(T.s("Batal", "Cancel"), 0, Popup.GREY, () -> {}));
  }

  // ---------- tema ----------
  private void showThemes() {
    Popup popup = new Popup(this, T.s("Pilih Tema", "Choose a Theme"), R.drawable.ic_palette, Popup.GREEN);
    List<Widgets.Swatch> swatches = new ArrayList<>();
    LinearLayout row = null;
    for (int i = 0; i < Board3D.THEMES.length; i++) {
      int index = i;
      Widgets.Swatch swatch = new Widgets.Swatch(this, Board3D.THEMES[i], Board3D.themeName(i));
      swatch.chosen = i == board.theme;
      swatch.setOnClickListener(v -> {
        sound.fx("promote");
        prefs.edit().putInt("theme", index).apply();
        board.applyTheme(index);
        for (Widgets.Swatch s : swatches) s.chosen = s == v;
        v.setScaleX(.8f);
        v.setScaleY(.8f);
        v.animate().scaleX(1).scaleY(1).setStartDelay(0).setDuration(450).setInterpolator(new OvershootInterpolator(4)).start();
      });
      swatches.add(swatch);
      if (i % 2 == 0) popup.add(row = new LinearLayout(this), 4);
      row.addView(swatch, new LinearLayout.LayoutParams(0, -2, 1));
      // kartu berputar masuk bergantian
      swatch.setRotationY(90);
      swatch.setAlpha(0);
      swatch.animate().rotationY(0).alpha(1).setStartDelay(150 + i * 70L).setDuration(420).start();
    }
    popup.button(T.s("Pakai tema ini", "Use this theme"), R.drawable.ic_check, Popup.GREEN, () -> {});
    popup.dim = 0.3f; // papan di belakang tetap terlihat berganti warna
    show(popup);
  }

  // ---------- setelan ----------
  private int musicPercent() { return prefs.getInt("musik", prefs.getBoolean("sound", true) ? 55 : 0); }

  private int effectPercent() { return prefs.getInt("efek", prefs.getBoolean("sound", true) ? 100 : 0); }

  private void applyVolume() { sound.levels(musicPercent(), effectPercent()); }

  private static String volumeLabel(String label, int percent) { return label + "   " + (percent == 0 ? T.s("mati", "off") : percent + "%"); }

  private View slider(int icon, String label, String key, int value, int color) {
    LinearLayout box = Popup.section(this, icon, volumeLabel(label, value), color, null);
    TextView heading = (TextView) box.getChildAt(0);
    SeekBar bar = new SeekBar(this);
    bar.setMax(100);
    bar.setProgress(value);
    bar.setContentDescription(label);
    bar.setProgressTintList(ColorStateList.valueOf(Popup.mix(color, Color.WHITE, 0.3f)));
    bar.setThumbTintList(ColorStateList.valueOf(Popup.GOLD));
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

  /** Deretan pilihan; yang aktif berwarna terang dan bertanda centang. */
  private View choices(int icon, String heading, int color, String[] names, int current, int perRow, java.util.function.IntConsumer pick) {
    LinearLayout box = Popup.section(this, icon, heading, color, null);
    List<Button> buttons = new ArrayList<>();
    LinearLayout row = null;
    for (int i = 0; i < names.length; i++) {
      int index = i;
      Button b = Popup.button(this, names[i], 0, Popup.GREY, () -> {});
      b.setTextSize(13);
      mark(b, names[i], i == current, color);
      b.setOnClickListener(v -> {
        sound.fx("click");
        for (int k = 0; k < buttons.size(); k++) mark(buttons.get(k), names[k], k == index, color);
        pick.accept(index);
      });
      buttons.add(b);
      if (i % perRow == 0) Popup.addRow(box, row = new LinearLayout(this), 8);
      LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(0, -1, 1);
      p.setMargins(dp(3), 0, dp(3), 0);
      row.addView(b, p);
    }
    return box;
  }

  private void mark(Button b, String name, boolean on, int color) {
    b.setBackground(Popup.raised(this, on ? color : Popup.GREY));
    b.setPadding(dp(6), dp(9), dp(6), dp(13));
    b.setText(name);
    Drawable tick = on ? getDrawable(R.drawable.ic_check) : null;
    if (tick != null) tick.setBounds(0, 0, dp(18), dp(18));
    b.setCompoundDrawables(tick, null, null, null);
    b.setCompoundDrawablePadding(dp(4));
    b.setGravity(Gravity.CENTER);
    b.setSelected(on);
  }

  private void showSettings() {
    Switch vibrate = new Switch(this);
    vibrate.setText(T.s("  Getar", "  Vibration"));
    Drawable shake = getDrawable(R.drawable.ic_vibrate);
    shake.setBounds(0, 0, dp(26), dp(26));
    vibrate.setCompoundDrawables(shake, null, null, null);
    vibrate.setTextColor(Color.WHITE);
    vibrate.setTextSize(16);
    vibrate.setPadding(dp(14), dp(8), dp(14), dp(8));
    vibrate.setChecked(prefs.getBoolean("getar", true));
    vibrate.setOnCheckedChangeListener((v, checked) -> {
      prefs.edit().putBoolean("getar", checked).apply();
      if (checked) buzz(60);
    });
    String[] songs = {T.s("Klasik", "Classic"), T.s("Tenang", "Calm"), "Arcade", "Zen", T.s("Epik", "Epic")};
    Popup popup = new Popup(this, T.s("Setelan", "Settings"), R.drawable.ic_gear, Popup.PURPLE)
        .add(choices(R.drawable.ic_globe, "Bahasa / Language", Popup.SKY, new String[] {"Indonesia", "English"},
            T.english ? 1 : 0, 2, this::setLanguage), 8)
        .add(choices(R.drawable.ic_music, T.s("Lagu latar", "Background music"), Popup.PINK, songs, prefs.getInt("lagu", 0), 3, i -> {
          prefs.edit().putInt("lagu", i).apply();
          sound.track(i);
          sound.music(true);
        }), 10)
        .add(slider(R.drawable.ic_music, T.s("Volume musik", "Music volume"), "musik", musicPercent(), Popup.PURPLE), 10)
        .add(slider(R.drawable.ic_sound, T.s("Efek suara", "Sound effects"), "efek", effectPercent(), Popup.GREEN), 10)
        .add(vibrate, 10)
        .button(T.s("Selesai", "Done"), R.drawable.ic_check, Popup.GREEN, () -> {});
    popup.setOnDismissListener(d -> {
      if (!playing || over) sound.music(false);
    });
    show(popup);
    sound.music(true);
  }

  private void setLanguage(int index) {
    if (T.english == (index == 1)) return;
    if (playing && mode == ONLINE && !over) {
      hint(T.s("Ganti bahasa setelah mabar selesai.", "Change language after the online game."));
      return;
    }
    prefs.edit().putBoolean("english", index == 1).apply();
    T.english = index == 1;
    dismiss();
    buildUi();
    if (playing) openGame(); // permainan lanjut dari daftar langkah
    else showMenu();
    showSettings();
  }

  // ---------- panduan ----------
  private View pieceRow(int type, String name, String moveText) {
    LinearLayout row = new LinearLayout(this);
    row.setGravity(Gravity.CENTER_VERTICAL);
    View icon = new View(this);
    icon.setBackground(Widgets.coinDrawable(type, true));
    row.addView(icon, new LinearLayout.LayoutParams(dp(42), dp(42)));
    LinearLayout words = Popup.column(this);
    words.setPadding(dp(10), 0, 0, 0);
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
    LinearLayout pieces = Popup.section(this, R.drawable.ic_swords, T.s("Pasukanmu", "Your army"), Popup.GREEN, null);
    Popup.addRow(pieces, pieceRow(6, T.s("Raja", "King"), T.s("1 kotak ke segala arah", "1 square any direction")), 8);
    Popup.addRow(pieces, pieceRow(5, T.s("Menteri  •  9 poin", "Queen  •  9 pts"), T.s("Lurus dan diagonal sejauh apa pun", "Straight and diagonal, any distance")), 8);
    Popup.addRow(pieces, pieceRow(4, T.s("Benteng  •  5 poin", "Rook  •  5 pts"), T.s("Lurus: maju, mundur, samping", "Straight lines")), 8);
    Popup.addRow(pieces, pieceRow(3, T.s("Gajah  •  3 poin", "Bishop  •  3 pts"), T.s("Diagonal saja", "Diagonals only")), 8);
    Popup.addRow(pieces, pieceRow(2, T.s("Kuda  •  3 poin", "Knight  •  3 pts"), T.s("Bentuk huruf L, bisa melompat", "L shape, can jump")), 8);
    Popup.addRow(pieces, pieceRow(1, T.s("Pion  •  1 poin", "Pawn  •  1 pt"), T.s("Maju 1 (2 dari awal), makan menyerong", "Forward 1 (2 from start), captures diagonally")), 8);
    show(new Popup(this, T.s("Cara Bermain", "How to Play"), R.drawable.ic_book, 0xFF0D9488)
        .add(Popup.section(this, R.drawable.ic_target, T.s("Tujuan", "Goal"), Popup.ORANGE,
            T.s("Putih jalan dulu. Menang dengan SKAKMAT: raja lawan diserang dan tidak bisa lolos.",
                "White moves first. Win by CHECKMATE: the enemy king is attacked and cannot escape.")), 8)
        .add(Popup.section(this, R.drawable.ic_touch, T.s("Kontrol", "Controls"), Popup.SKY,
            T.s("• Ketuk bidakmu, lalu titik hijau untuk jalan\n• Cincin merah berarti bisa dimakan\n• Geser untuk memutar papan\n• Cubit untuk memperbesar",
                "• Tap your piece, then a green dot to move\n• A red ring means you can capture\n• Drag to rotate the board\n• Pinch to zoom")), 10)
        .add(pieces, 10)
        .add(Popup.section(this, R.drawable.ic_sparkle, T.s("Jurus khusus", "Special moves"), Popup.PURPLE,
            T.s("• Rokade: raja geser 2 kotak ke arah benteng, jika keduanya belum pernah jalan, jalur kosong, dan raja tidak sedang atau melewati skak.\n• En passant: pion lawan yang baru maju 2 kotak ke samping pionmu boleh dimakan menyerong, hanya pada giliran itu.\n• Promosi: pion di ujung papan berubah jadi bidak lain.",
                "• Castling: move the king 2 squares toward a rook if neither has moved, the path is empty, and the king is not in or through check.\n• En passant: an enemy pawn that just advanced 2 squares beside yours can be captured diagonally, that turn only.\n• Promotion: a pawn reaching the far side becomes another piece.")), 10)
        .add(Popup.section(this, R.drawable.ic_online, T.s("Mabar & skor", "Online & score"), Popup.BLUE,
            T.s("• Buat room, lalu kirim kodenya ke teman\n• Menang +30, seri +10, kalah +2\n• Menghilang 2 menit dianggap kalah",
                "• Create a room and send the code to a friend\n• Win +30, draw +10, loss +2\n• Vanishing for 2 minutes forfeits")), 10)
        .add(Popup.section(this, R.drawable.ic_handshake, T.s("Seri", "Draws"), Popup.GREY,
            T.s("Pat, bidak tidak cukup, posisi terulang 3 kali, atau 50 langkah.", "Stalemate, insufficient material, threefold repetition, or 50 moves.")), 10)
        .add(Popup.section(this, R.drawable.ic_crown, T.s("Tips juara", "Winning tips"), Popup.PINK,
            T.s("• Kuasai kotak tengah\n• Keluarkan kuda dan gajah lebih awal\n• Amankan raja dengan rokade",
                "• Control the centre\n• Develop knights and bishops early\n• Castle to protect your king")), 10)
        .button(T.s("Siap bertanding!", "Ready to play!"), R.drawable.ic_play, Popup.GREEN, () -> {}));
  }

  private static String colorName(int color) { return color == 1 ? T.s("Putih", "White") : T.s("Hitam", "Black"); }

  private void nextCamera() {
    cameraStep = (cameraStep + 1) % 3;
    board.resetCamera((player < 0) != (cameraStep == 2));
    if (cameraStep == 1) board.topView();
  }

  // ---------- alur permainan ----------
  private Chess current() { return states.get(states.size() - 1); }

  /** Giliran bukan milik orang yang memegang HP. */
  private boolean waitingTurn() {
    return mode == CPU ? current().turn != player : mode == ONLINE && current().turn != onlineColor;
  }

  private void newGame(int newMode) {
    online.leave();
    mode = newMode;
    player = prefs.getInt("color", 1);
    moves.clear();
    openGame();
    sound.clip(R.raw.gmmulai);
  }

  private void resumeGame() {
    mode = prefs.getInt("mode", prefs.getBoolean("bot", false) ? CPU : PVP);
    level = prefs.getInt("tingkat", 2);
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
    board.resetCamera(mode == ONLINE ? onlineColor < 0 : player < 0);
    undoButton.setEnabled(mode != ONLINE);
    undoButton.setAlpha(mode == ONLINE ? .4f : 1);
    menu.setVisibility(View.GONE);
    hud.setVisibility(View.VISIBLE);
    checkText.setVisibility(View.GONE);
    save();
    refresh(-1);
    sound.silenceClips();
    sound.music(true);
    think();
  }

  // ---------- mabar ----------
  void openOnline(int color, String rival) {
    mode = ONLINE;
    onlineColor = color;
    player = color;
    opponent = rival;
    moves.clear();
    openGame();
    sound.clip(R.raw.gmmulai);
    hint(T.s("Lawanmu: ", "Opponent: ") + rival + "  •  " + T.s("kamu ", "you are ") + colorName(color));
  }

  /** Samakan dengan daftar langkah di server. */
  void syncOnline(List<Integer> remote) {
    if (!playing || mode != ONLINE) return;
    int same = 0;
    while (same < moves.size() && same < remote.size() && moves.get(same).equals(remote.get(same))) same++;
    if (same < moves.size()) { // langkah kita ditolak server: mundur
      moves.subList(same, moves.size()).clear();
      openGame();
    }
    for (int i = moves.size(); i < remote.size(); i++) {
      int m = remote.get(i);
      if (!current().legal(Chess.from(m)).contains(m)) return;
      apply(m);
    }
  }

  /** winner: 1 putih, -1 hitam, 0 seri. Kalau papan sudah menampilkan akhir permainan, tidak diulang. */
  void finishOnline(String result, int winner) {
    if (!playing || mode != ONLINE || over) return;
    over = true;
    refresh(-1);
    boolean won = winner == onlineColor;
    String message = result.equals("timeout") ? T.s("Lawan menghilang terlalu lama.", "A player was away too long.")
        : result.equals("resign") ? T.s("Salah satu pemain menyerah.", "A player resigned.")
        : T.s("Permainan selesai.", "Game over.");
    if (winner != 0) message += "\n" + colorName(winner) + T.s(" menang.", " wins.");
    celebrate(winner == 0 ? T.s("Hasil Seri", "Draw") : won ? T.s("Kamu Menang!", "You Win!") : T.s("Kamu Kalah", "You Lose"), message, won, winner != 0);
  }

  private void save() {
    if (mode == ONLINE) return; // permainan lokal yang tersimpan tidak ditimpa
    SharedPreferences.Editor e = prefs.edit();
    if (over) e.remove("moves");
    else {
      StringBuilder s = new StringBuilder();
      for (int m : moves) s.append(m).append(',');
      e.putString("moves", s.toString()).putInt("mode", mode);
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
    String turn = T.s("Giliran ", "Turn: ") + colorName(now.turn);
    if (over) showStatus(T.s("Permainan selesai", "Game over"), R.drawable.ic_flag, now.turn);
    else if (mode == CPU && waitingTurn()) showStatus(T.s("Komputer berpikir…", "Computer is thinking…"), R.drawable.ic_robot, now.turn);
    else if (mode == ONLINE) showStatus(waitingTurn() ? T.s("Menunggu ", "Waiting for ") + opponent : T.s("Giliranmu!", "Your turn!"), R.drawable.ic_online, now.turn);
    else showStatus(turn, R.drawable.ic_crown, now.turn);
    showCaptured();
  }

  /** Papan status berganti warna sesuai giliran dan memantul saat teksnya berubah. */
  private void showStatus(String message, int icon, int turn) {
    if (message.contentEquals(status.getText())) return;
    status.setText(message);
    GradientDrawable bg = turn == 1
        ? Popup.gradient(this, 18, 0xEEB7791F, 0xEE5C3A0C) : Popup.gradient(this, 18, 0xEE4C3FB0, 0xEE17103A);
    bg.setStroke(dp(2), Popup.GOLD);
    status.setBackground(bg);
    status.setPadding(dp(14), dp(10), dp(14), dp(10));
    Drawable d = Popup.badge(this, icon, turn == 1 ? 0xFFD97706 : Popup.PURPLE);
    d.setBounds(0, 0, dp(34), dp(34));
    status.setCompoundDrawables(d, null, null, null);
    status.setScaleX(0.85f);
    status.setScaleY(0.85f);
    status.animate().scaleX(1).scaleY(1).setDuration(300).setInterpolator(new OvershootInterpolator(3)).start();
  }

  private void showCaptured() {
    int[][] taken = new int[2][7]; // [0] direbut putih, [1] direbut hitam
    int[] points = {0, 1, 3, 3, 5, 9, 0};
    int lead = 0;
    for (int i = 0; i < moves.size(); i++) {
      int sq = states.get(i).captureSquare(moves.get(i));
      if (sq < 0) continue;
      int p = states.get(i).board[sq];
      taken[p < 0 ? 0 : 1][Math.abs(p)]++;
      lead += (p < 0 ? 1 : -1) * points[Math.abs(p)];
    }
    captured.set(taken[0], taken[1], lead);
  }

  private void tapSquare(int square) {
    if (!playing || over || waitingTurn()) return;
    List<Integer> matches = new ArrayList<>();
    for (int m : legal) if (Chess.to(m) == square) matches.add(m);
    if (matches.size() > 1) { // promosi
      Popup popup = new Popup(this, T.s("Naik Pangkat!", "Promotion!"), R.drawable.ic_crown, Popup.PURPLE)
          .message(T.s("Pionmu sampai di ujung. Jadi apa?", "Your pawn made it. Become what?"));
      String[] names = {T.s("Menteri", "Queen"), T.s("Benteng", "Rook"), T.s("Gajah", "Bishop"), T.s("Kuda", "Knight")};
      int[] types = {5, 4, 3, 2}, colors = {Popup.PINK, Popup.BLUE, Popup.GREEN, Popup.ORANGE};
      for (int i = 0; i < 4; i++) {
        int choice = matches.get(i);
        Button b = Popup.button(this, names[i], 0, colors[i], () -> {
          popup.dismiss();
          commit(choice);
        });
        Drawable coin = Widgets.coinDrawable(types[i], current().turn == 1);
        coin.setBounds(0, 0, dp(34), dp(34));
        b.setCompoundDrawables(coin, null, null, null);
        popup.add(b, 8);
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

  /** Langkah dari pemegang HP atau komputer. */
  private void commit(int m) {
    boolean report = mode == ONLINE;
    int index = moves.size();
    apply(m);
    if (report) online.send(index, m);
  }

  private void apply(int m) {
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
    boolean mate = result == Chess.MATE;
    boolean won = mate && (mode == PVP || winner == player);
    String title = !mate ? T.s("Hasil Seri", "Draw") : mode == PVP ? T.s("Skakmat!", "Checkmate!")
        : won ? T.s("Selamat, kamu menang!", "You win!") : T.s("Kamu kalah", "You lose");
    String message = mate ? colorName(winner) + T.s(" memenangkan permainan.", " wins the game.")
        : result == Chess.STALEMATE ? T.s("Pat: tidak ada langkah sah.", "Stalemate: no legal move.")
        : result == Chess.MATERIAL ? T.s("Bidak tersisa tidak cukup untuk skakmat.", "Not enough pieces to checkmate.")
        : result == REPETITION ? T.s("Posisi yang sama terulang tiga kali.", "Same position three times.") : T.s("Aturan 50 langkah.", "50-move rule.");
    if (mate) sound.clip(R.raw.skakmat);
    celebrate(title, message, won, mate);
  }

  private void celebrate(String title, String message, boolean won, boolean decided) {
    handler.postDelayed(() -> {
      sound.music(false);
      sound.clip(!decided ? R.raw.seri : won ? R.raw.menang : R.raw.kalah);
      if (won) {
        sound.fx("win");
        for (int i = 0; i < 5; i++) handler.postDelayed(() -> board.celebrate(-1, 60), i * 280);
      }
      handler.postDelayed(() -> {
        Popup popup = new Popup(this, title, !decided ? R.drawable.ic_handshake : won ? R.drawable.ic_trophy : R.drawable.ic_flag,
            won ? 0xFFD97706 : decided ? Popup.RED : Popup.SKY)
            .message(message + "\n" + (moves.size() + 1) / 2 + T.s(" langkah dimainkan.", " moves played."));
        if (mode == ONLINE) popup.button(T.s("Lihat papan skor", "Leaderboard"), R.drawable.ic_trophy, Popup.GREEN, () -> {
          showMenu();
          online.leaderboard();
        });
        else popup.button(T.s("Main lagi", "Play again"), R.drawable.ic_play, Popup.GREEN, () -> newGame(mode));
        popup.button(T.s("Bagikan hasil", "Share result"), R.drawable.ic_share, Popup.PURPLE, () -> share(title + " " + message))
            .button(T.s("Menu utama", "Main menu"), R.drawable.ic_home, Popup.BLUE, this::showMenu);
        show(popup);
      }, won ? 1500 : 200);
    }, 900);
  }

  private void share(String message) {
    Intent send = new Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, "Catur Master: " + message);
    startActivity(Intent.createChooser(send, T.s("Bagikan hasil", "Share result")));
  }

  private void stopThinking() {
    generation++;
    handler.removeCallbacksAndMessages(null);
  }

  private void think() {
    if (over || mode != CPU || !waitingTurn()) return;
    final int ticket = generation, strength = level;
    final Chess position = current();
    handler.postDelayed(() -> brain.execute(() -> {
      int m = position.bestMove(strength, new Random());
      runOnUiThread(() -> {
        if (ticket == generation && m >= 0) apply(m);
      });
    }), 600);
  }

  private void undo() {
    int index = moves.size() - 1; // lawan komputer: mundur sampai giliran pemain
    while (index >= 0 && mode == CPU && states.get(index).turn != player) index--;
    if (mode == ONLINE || over || index < 0) {
      hint(T.s("Tidak ada langkah untuk dibatalkan.", "Nothing to undo."));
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
    if (playing && mode == ONLINE && !over) {
      leaveGame(); // jangan menyerah tanpa sengaja
      return;
    }
    if (twice && !playing) {
      confirmExit();
      return;
    }
    if (playing) showMenu(); // tekan pertama saat bermain: ke menu, permainan tersimpan
    hint(T.s("Tekan sekali lagi untuk keluar", "Press back again to exit"));
  }

  private void confirmExit() {
    hideHint.run();
    show(new Popup(this, T.s("Mau Keluar?", "Leaving?"), R.drawable.ic_exit, Popup.RED)
        .message(T.s("Papan catur akan merindukanmu.\nPermainan yang belum selesai tetap tersimpan.",
            "The board will miss you.\nUnfinished games stay saved."))
        .button(T.s("Lanjut main", "Keep playing"), R.drawable.ic_play, Popup.GREEN, () -> {})
        .button(T.s("Ya, keluar", "Yes, exit"), R.drawable.ic_exit, Popup.RED, this::finish));
  }

  @Override
  protected void onPause() {
    super.onPause();
    board.onPause();
    online.pause(true);
    sound.music(false);
    sound.silenceClips();
  }

  @Override
  protected void onResume() {
    super.onResume();
    board.onResume();
    online.pause(false);
    if (playing && !over) sound.music(true);
    updater.check(); // begitu aplikasi dibuka, tawarkan versi baru
  }

  @Override
  protected void onDestroy() {
    super.onDestroy();
    stopThinking();
    dismiss();
    online.shutdown();
    brain.shutdownNow();
    sound.release();
  }
}
