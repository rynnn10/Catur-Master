package com.riyan.caturmaster;

import android.animation.ValueAnimator;
import android.app.Dialog;
import android.content.Context;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Matrix;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.LayerDrawable;
import android.graphics.drawable.StateListDrawable;
import android.view.Gravity;
import android.view.View;
import android.view.Window;
import android.view.WindowManager;
import android.view.animation.LinearInterpolator;
import android.view.animation.OvershootInterpolator;
import android.widget.Button;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

/** Popup bergaya game pengganti dialog abu-abu bawaan, plus pembuat tampilan yang dipakai bersama. */
final class Popup extends Dialog {
  static final int GOLD = 0xFFFFD67A, BLUE = 0xFF4F6BE8, PINK = 0xFFDB2777, ORANGE = 0xFFEA580C,
      GREEN = 0xFF059669, PURPLE = 0xFF7C3AED, SKY = 0xFF0284C7, RED = 0xFFE11D48, GREY = 0xFF565A78;

  /** Dipanggil saat tombol ditekan (untuk bunyi klik). */
  static Runnable clickSound = () -> {};

  private final LinearLayout card, body, actions;
  float dim = 0.72f;

  // ---------- pembuat tampilan ----------
  static int dp(Context c, float v) { return Math.round(v * c.getResources().getDisplayMetrics().density); }

  static int mix(int a, int b, float t) {
    return Color.rgb((int) (Color.red(a) * (1 - t) + Color.red(b) * t), (int) (Color.green(a) * (1 - t) + Color.green(b) * t),
        (int) (Color.blue(a) * (1 - t) + Color.blue(b) * t));
  }

  static GradientDrawable round(Context c, int color, int radius) {
    GradientDrawable d = new GradientDrawable();
    d.setColor(color);
    d.setCornerRadius(dp(c, radius));
    return d;
  }

  static GradientDrawable gradient(Context c, int radius, int... colors) {
    GradientDrawable d = new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, colors);
    d.setCornerRadius(dp(c, radius));
    return d;
  }

  /** Tombol timbul: lapisan gelap di bawah, muka bergradasi yang turun saat ditekan. */
  static Drawable raised(Context c, int color) {
    StateListDrawable states = new StateListDrawable();
    for (boolean pressed : new boolean[] {true, false}) {
      GradientDrawable face = gradient(c, 14, mix(color, Color.WHITE, 0.3f), color);
      face.setStroke(dp(c, 1), 0x66FFFFFF);
      LayerDrawable layers = new LayerDrawable(new Drawable[] {round(c, mix(color, Color.BLACK, 0.5f), 14), face});
      layers.setLayerInset(0, 0, dp(c, 4), 0, 0);
      layers.setLayerInset(1, 0, dp(c, pressed ? 4 : 0), 0, dp(c, pressed ? 0 : 5));
      states.addState(pressed ? new int[] {android.R.attr.state_pressed} : new int[0], layers);
    }
    return states;
  }

  static TextView text(Context c, CharSequence value, float size, int color) {
    TextView t = new TextView(c);
    t.setText(value);
    t.setTextSize(size);
    t.setTextColor(color);
    t.setGravity(Gravity.CENTER);
    t.setTypeface(Typeface.create("sans-serif-medium", Typeface.NORMAL));
    return t;
  }

  /** Judul berhuruf serif dengan gradasi emas yang berkilau bergerak. */
  static TextView shiny(Context c, String value, float size) {
    TextView t = text(c, value, size, Color.WHITE);
    t.setTypeface(Typeface.create(Typeface.SERIF, Typeface.BOLD));
    float span = dp(c, 220);
    LinearGradient shader = new LinearGradient(0, 0, span, span / 3,
        new int[] {0xFFFFB02E, 0xFFFFE9A8, 0xFFFFFFFF, 0xFFFFD67A, 0xFFFF8FB1, 0xFFFFB02E},
        null, Shader.TileMode.REPEAT);
    t.getPaint().setShader(shader);
    Matrix matrix = new Matrix();
    ValueAnimator glide = ValueAnimator.ofFloat(0, span);
    glide.setDuration(3200);
    glide.setRepeatCount(ValueAnimator.INFINITE);
    glide.setInterpolator(new LinearInterpolator());
    glide.addUpdateListener(a -> {
      float x = (float) a.getAnimatedValue();
      matrix.setTranslate(x, x / 3);
      shader.setLocalMatrix(matrix);
      t.invalidate();
    });
    // animasi hanya jalan selama teksnya tampil, supaya tidak bocor
    t.addOnAttachStateChangeListener(new View.OnAttachStateChangeListener() {
      @Override public void onViewAttachedToWindow(View v) { glide.start(); }
      @Override public void onViewDetachedFromWindow(View v) { glide.cancel(); }
    });
    return t;
  }

  static Button button(Context c, CharSequence label, int icon, int color, Runnable action) {
    Button b = new Button(c);
    b.setText(label);
    b.setAllCaps(false);
    b.setTextColor(Color.WHITE);
    b.setTextSize(16);
    b.setTypeface(Typeface.create("sans-serif-medium", Typeface.BOLD));
    b.setShadowLayer(3, 0, 2, 0x88000000);
    b.setBackground(raised(c, color));
    b.setStateListAnimator(null);
    b.setPadding(dp(c, 16), dp(c, 11), dp(c, 16), dp(c, 15));
    if (icon != 0) {
      Drawable d = c.getDrawable(icon);
      d.setBounds(0, 0, dp(c, 24), dp(c, 24));
      b.setCompoundDrawables(d, null, null, null);
      b.setCompoundDrawablePadding(dp(c, 14));
      b.setGravity(Gravity.CENTER_VERTICAL | Gravity.START); // semua tulisan sejajar di samping ikon
    }
    b.setOnClickListener(v -> {
      clickSound.run();
      action.run();
    });
    return b;
  }

  static LinearLayout column(Context c) {
    LinearLayout l = new LinearLayout(c);
    l.setOrientation(LinearLayout.VERTICAL);
    return l;
  }

  static void addRow(LinearLayout parent, View child, int topDp) {
    LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2);
    p.topMargin = dp(parent.getContext(), topDp);
    parent.addView(child, p);
  }

  /** Ikon putih di atas lingkaran bergradasi berbingkai emas. */
  static Drawable badge(Context c, int icon, int color) {
    GradientDrawable circle = new GradientDrawable(GradientDrawable.Orientation.TL_BR,
        new int[] {mix(color, Color.WHITE, 0.45f), color, mix(color, Color.BLACK, 0.35f)});
    circle.setShape(GradientDrawable.OVAL);
    circle.setStroke(dp(c, 2), GOLD);
    LayerDrawable layers = new LayerDrawable(new Drawable[] {circle, c.getDrawable(icon)});
    int inset = dp(c, 7);
    layers.setLayerInset(1, inset, inset, inset, inset);
    return layers;
  }

  /** Kartu isi: lencana ikon, judul berwarna, lalu teks. */
  static LinearLayout section(Context c, int icon, CharSequence heading, int color, CharSequence content) {
    LinearLayout box = column(c);
    GradientDrawable bg = round(c, 0x22FFFFFF, 16);
    bg.setStroke(dp(c, 1), color & 0x88FFFFFF);
    box.setBackground(bg);
    box.setPadding(dp(c, 14), dp(c, 12), dp(c, 14), dp(c, 12));
    TextView h = text(c, heading, 17, mix(color, Color.WHITE, 0.45f));
    h.setTypeface(Typeface.create(Typeface.SERIF, Typeface.BOLD));
    h.setGravity(Gravity.CENTER_VERTICAL);
    if (icon != 0) {
      Drawable d = badge(c, icon, color);
      d.setBounds(0, 0, dp(c, 34), dp(c, 34));
      h.setCompoundDrawables(d, null, null, null);
      h.setCompoundDrawablePadding(dp(c, 10));
    }
    box.addView(h);
    if (content != null) {
      boolean list = content.toString().startsWith("•");
      TextView t = text(c, list ? Art.bullets(content.toString(), dp(c, 9), GOLD) : content, 14, 0xFFE8E4F8);
      t.setGravity(Gravity.START);
      t.setLineSpacing(dp(c, 3), 1);
      addRow(box, t, 6);
    }
    return box;
  }

  // ---------- popup ----------
  Popup(Context c, String title, int icon, int accent) {
    super(c);
    requestWindowFeature(Window.FEATURE_NO_TITLE);
    card = column(c);
    GradientDrawable bg = gradient(c, 26, mix(accent, 0xFF1B1038, 0.62f), 0xFF191033, 0xFF0D0820);
    bg.setStroke(dp(c, 2), mix(accent, Color.WHITE, 0.35f));
    card.setBackground(bg);
    card.setPadding(dp(c, 18), dp(c, 16), dp(c, 18), dp(c, 16));

    ImageView badge = new ImageView(c);
    badge.setImageDrawable(c.getDrawable(icon));
    GradientDrawable circle = gradient(c, 40, mix(accent, Color.WHITE, 0.4f), accent);
    circle.setStroke(dp(c, 3), GOLD);
    badge.setBackground(circle);
    badge.setPadding(dp(c, 14), dp(c, 14), dp(c, 14), dp(c, 14));
    LinearLayout.LayoutParams middle = new LinearLayout.LayoutParams(dp(c, 62), dp(c, 62));
    middle.gravity = Gravity.CENTER_HORIZONTAL;
    card.addView(badge, middle);
    badge.setScaleX(0);
    badge.setScaleY(0);
    badge.setRotation(-180);
    badge.animate().scaleX(1).scaleY(1).rotation(0).setStartDelay(120).setDuration(450)
        .setInterpolator(new OvershootInterpolator(2)).start();

    addRow(card, shiny(c, title, 22), 8);
    body = column(c);
    ScrollView scroll = new ScrollView(c);
    scroll.addView(body);
    LinearLayout.LayoutParams flexible = new LinearLayout.LayoutParams(-1, -2, 1); // menyusut bila layar penuh
    flexible.topMargin = dp(c, 4);
    card.addView(scroll, flexible);
    actions = column(c);
    card.addView(actions);
    setContentView(card);
  }

  Popup message(CharSequence value) {
    TextView t = text(getContext(), value, 16, 0xFFE8E4F8);
    t.setLineSpacing(dp(getContext(), 4), 1);
    return add(t, 8);
  }

  Popup add(View view, int topDp) {
    addRow(body, view, topDp);
    return this;
  }

  /** Tombol di bawah popup; popup ditutup lalu aksi dijalankan. */
  Popup button(CharSequence label, int icon, int color, Runnable action) {
    addButton(label, icon, color, () -> {
      dismiss();
      action.run();
    });
    return this;
  }

  /** Tombol yang tidak menutup popup. */
  Button addButton(CharSequence label, int icon, int color, Runnable action) {
    Button b = button(getContext(), label, icon, color, action);
    addRow(actions, b, 10);
    return b;
  }

  @Override
  public void show() {
    super.show();
    Window w = getWindow();
    w.setBackgroundDrawable(new ColorDrawable(Color.TRANSPARENT));
    w.setLayout((int) (getContext().getResources().getDisplayMetrics().widthPixels * 0.9f), -2);
    w.addFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND);
    w.setDimAmount(dim);
    card.setAlpha(0);
    card.setScaleX(0.7f);
    card.setScaleY(0.7f);
    card.animate().alpha(1).scaleX(1).scaleY(1).setDuration(320).setInterpolator(new OvershootInterpolator(1.4f)).start();
    for (int i = 0; i < actions.getChildCount(); i++) { // tombol meluncur bergantian
      View v = actions.getChildAt(i);
      v.setAlpha(0);
      v.setTranslationX(dp(getContext(), 60));
      v.animate().alpha(1).translationX(0).setStartDelay(140 + i * 70L).setDuration(260).start();
    }
  }
}
