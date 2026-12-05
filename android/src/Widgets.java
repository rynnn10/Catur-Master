package com.riyan.caturmaster;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.ColorFilter;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.RadialGradient;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.view.Gravity;
import android.view.View;
import android.view.animation.LinearInterpolator;
import android.view.animation.OvershootInterpolator;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

/** Tampilan buatan sendiri: keping bidak, papan hasil makan, contoh tema, dan ubin menu. */
final class Widgets {
  /** Keping berbingkai emas berisi bidak. Bidak putih di keping gelap, bidak hitam di keping terang. */
  static void coin(Canvas canvas, int type, boolean white, float x, float y, float r) {
    Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
    p.setColor(0x66000000);
    canvas.drawCircle(x, y + r * .14f, r, p);
    p.setColor(Color.BLACK);
    p.setShader(new RadialGradient(x - r * .35f, y - r * .45f, r * 1.7f,
        white ? new int[] {0xFF8B6CF0, 0xFF2A1A5E} : new int[] {0xFFFFF3D0, 0xFFC79A4B}, null, Shader.TileMode.CLAMP));
    canvas.drawCircle(x, y, r, p);
    p.setShader(null);
    p.setStyle(Paint.Style.STROKE);
    p.setStrokeWidth(r * .12f);
    p.setColor(Popup.GOLD);
    canvas.drawCircle(x, y, r - r * .06f, p);

    canvas.save();
    canvas.translate(x, y);
    canvas.scale(r * .66f, r * .66f);
    Path shape = Art.piece(type);
    p.setStyle(Paint.Style.STROKE);
    p.setStrokeWidth(.2f);
    p.setStrokeJoin(Paint.Join.ROUND);
    p.setColor(white ? 0xFF3B2405 : 0xFFEDE9FE);
    canvas.drawPath(shape, p);
    p.setStyle(Paint.Style.FILL);
    p.setColor(Color.BLACK);
    p.setShader(new LinearGradient(-.5f, -1, .5f, 1,
        white ? new int[] {0xFFFFFFFF, 0xFFF0C56E} : new int[] {0xFF7C69E6, 0xFF0E0A22}, null, Shader.TileMode.CLAMP));
    canvas.drawPath(shape, p);
    canvas.restore();
  }

  static Drawable coinDrawable(int type, boolean white) {
    return new Drawable() {
      @Override public void draw(Canvas c) {
        coin(c, type, white, getBounds().exactCenterX(), getBounds().exactCenterY(), getBounds().width() * .43f);
      }
      @Override public void setAlpha(int alpha) {}
      @Override public void setColorFilter(ColorFilter filter) {}
      @Override public int getOpacity() { return PixelFormat.TRANSLUCENT; }
    };
  }

  /** Hasil makan: satu baris per pemain berisi keping bidak yang direbut, jumlahnya, dan keunggulan poin. */
  static final class Captured extends View {
    private final int[][] count = new int[2][7]; // [0] direbut putih, [1] direbut hitam
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private int lead, popRow = -1, popType;
    private float pop = 1;

    Captured(Context c) {
      super(c);
    }

    void set(int[] byWhite, int[] byBlack, int whiteLead) {
      int[][] next = {byWhite, byBlack};
      popRow = -1;
      for (int row = 0; row < 2; row++)
        for (int t = 1; t < 7; t++)
          if (next[row][t] > count[row][t]) {
            popRow = row;
            popType = t;
          }
      for (int row = 0; row < 2; row++) System.arraycopy(next[row], 0, count[row], 0, 7);
      lead = whiteLead;
      setContentDescription(T.s("Bidak yang direbut. Unggul poin putih: ", "Captured pieces. White point lead: ") + lead);
      if (popRow >= 0) { // keping yang baru direbut memantul masuk
        ValueAnimator a = ValueAnimator.ofFloat(0, 1);
        a.setDuration(520);
        a.setInterpolator(new OvershootInterpolator(3));
        a.addUpdateListener(v -> {
          pop = (float) v.getAnimatedValue();
          invalidate();
        });
        a.start();
      }
      invalidate();
    }

    @Override protected void onMeasure(int w, int h) {
      setMeasuredDimension(MeasureSpec.getSize(w), Popup.dp(getContext(), 92));
    }

    @Override protected void onDraw(Canvas c) {
      float d = getResources().getDisplayMetrics().density, w = getWidth(), rowHeight = getHeight() / 2f;
      for (int row = 0; row < 2; row++) {
        float top = row * rowHeight + 2 * d, mid = row * rowHeight + rowHeight / 2;
        RectF box = new RectF(0, top, w, top + rowHeight - 4 * d);
        paint.setColor(Color.BLACK);
        paint.setShader(new LinearGradient(0, 0, w, 0,
            row == 0 ? new int[] {0xE6B7791F, 0x665C3A0C} : new int[] {0xE64C3FB0, 0x6617103A}, null, Shader.TileMode.CLAMP));
        c.drawRoundRect(box, 18 * d, 18 * d, paint);
        paint.setShader(null);
        paint.setTypeface(Typeface.create(Typeface.SERIF, Typeface.BOLD));
        paint.setTextSize(13 * d);
        paint.setTextAlign(Paint.Align.LEFT);
        paint.setColor(Color.WHITE);
        c.drawText(row == 0 ? T.s("Putih", "White") : T.s("Hitam", "Black"), 12 * d, mid + 5 * d, paint);

        float x = 76 * d, step = 40 * d;
        boolean any = false;
        for (int t = 5; t >= 1; t--) {
          int n = count[row][t];
          if (n == 0) continue;
          any = true;
          float scale = row == popRow && t == popType ? 1 + (1 - pop) * 1.2f : 1;
          coin(c, t, row == 1, x, mid, 15 * d * scale);
          if (n > 1) {
            paint.setColor(Popup.RED);
            c.drawCircle(x + 13 * d, mid + 9 * d, 8 * d, paint);
            paint.setColor(Color.WHITE);
            paint.setTextAlign(Paint.Align.CENTER);
            paint.setTextSize(11 * d);
            c.drawText(String.valueOf(n), x + 13 * d, mid + 13 * d, paint);
          }
          x += step;
        }
        if (!any) {
          paint.setColor(0x99FFFFFF);
          paint.setTypeface(Typeface.DEFAULT);
          paint.setTextSize(12 * d);
          paint.setTextAlign(Paint.Align.LEFT);
          c.drawText(T.s("belum ada buruan", "no captures yet"), 64 * d, mid + 4.5f * d, paint);
        }
        int points = row == 0 ? lead : -lead;
        if (points > 0) {
          RectF badge = new RectF(w - 52 * d, mid - 13 * d, w - 8 * d, mid + 13 * d);
          paint.setColor(Popup.GOLD);
          c.drawRoundRect(badge, 13 * d, 13 * d, paint);
          paint.setColor(0xFF3B2405);
          paint.setTypeface(Typeface.DEFAULT_BOLD);
          paint.setTextSize(14 * d);
          paint.setTextAlign(Paint.Align.CENTER);
          c.drawText("+" + points, badge.centerX(), mid + 5 * d, paint);
        }
      }
    }
  }

  /** Contoh tema: langit, papan miring kecil, dan cincin emas berdenyut bila terpilih. */
  static final class Swatch extends View {
    private final int[] colors;
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final ValueAnimator pulse = ValueAnimator.ofFloat(0, (float) (Math.PI * 2));
    boolean chosen;

    Swatch(Context c, int[] colors, String name) {
      super(c);
      this.colors = colors;
      setContentDescription(name);
      pulse.setDuration(1400);
      pulse.setRepeatCount(ValueAnimator.INFINITE);
      pulse.setInterpolator(new LinearInterpolator());
      pulse.addUpdateListener(a -> invalidate());
    }

    @Override protected void onAttachedToWindow() {
      super.onAttachedToWindow();
      pulse.start();
    }

    @Override protected void onDetachedFromWindow() {
      pulse.cancel();
      super.onDetachedFromWindow();
    }

    @Override protected void onMeasure(int w, int h) {
      setMeasuredDimension(MeasureSpec.getSize(w), Popup.dp(getContext(), 104));
    }

    @Override protected void onDraw(Canvas c) {
      float d = getResources().getDisplayMetrics().density, w = getWidth(), h = getHeight();
      float wave = (float) Math.sin((float) pulse.getAnimatedValue());
      RectF box = new RectF(4 * d, 4 * d, w - 4 * d, h - 4 * d);
      paint.setStyle(Paint.Style.FILL);
      paint.setColor(Color.BLACK);
      paint.setShader(new LinearGradient(0, 0, 0, h, 0xFF000000 | colors[3], 0xFF000000 | colors[4], Shader.TileMode.CLAMP));
      c.drawRoundRect(box, 16 * d, 16 * d, paint);
      paint.setShader(null);

      c.save();
      c.translate(w / 2, h * .42f + (chosen ? wave * 3 * d : 0));
      c.scale(1, .62f);
      c.rotate(45);
      float cell = 13 * d;
      paint.setColor(0xFF000000 | colors[2]);
      c.drawRect(-cell * 2 - 4 * d, -cell * 2 - 4 * d, cell * 2 + 4 * d, cell * 2 + 4 * d, paint);
      for (int i = 0; i < 16; i++) {
        paint.setColor(0xFF000000 | colors[(i / 4 + i % 4) % 2]);
        float x = (i % 4 - 2) * cell, y = (i / 4 - 2) * cell;
        c.drawRect(x, y, x + cell, y + cell, paint);
      }
      c.restore();

      paint.setColor(Color.WHITE);
      paint.setTypeface(Typeface.create(Typeface.SERIF, Typeface.BOLD));
      paint.setTextSize(13 * d);
      paint.setTextAlign(Paint.Align.CENTER);
      c.drawText(getContentDescription().toString(), w / 2, h - 14 * d, paint);
      paint.setStyle(Paint.Style.STROKE);
      paint.setStrokeWidth(chosen ? (3.5f + wave) * d : 1 * d);
      paint.setColor(chosen ? Popup.GOLD : 0x66FFFFFF);
      c.drawRoundRect(box, 16 * d, 16 * d, paint);
    }
  }

  /** Ubin menu utama: lencana ikon, judul, keterangan; masuk dengan memantul dan mengecil saat ditekan. */
  static View tile(Context c, int icon, String title, String subtitle, int color, int order, Runnable action) {
    LinearLayout tile = new LinearLayout(c);
    tile.setGravity(Gravity.CENTER_VERTICAL);
    GradientDrawable bg = new GradientDrawable(GradientDrawable.Orientation.TL_BR,
        new int[] {Popup.mix(color, Color.WHITE, .28f), color, Popup.mix(color, Color.BLACK, .45f)});
    bg.setCornerRadius(Popup.dp(c, 20));
    bg.setStroke(Popup.dp(c, 2), 0x88FFFFFF);
    tile.setBackground(bg);
    tile.setElevation(Popup.dp(c, 8));
    int pad = Popup.dp(c, 10);
    tile.setPadding(pad, pad, pad, pad);

    ImageView badge = new ImageView(c);
    badge.setImageDrawable(c.getDrawable(icon));
    GradientDrawable circle = Popup.round(c, 0x40000000, 30);
    circle.setStroke(Popup.dp(c, 2), Popup.GOLD);
    badge.setBackground(circle);
    badge.setPadding(Popup.dp(c, 9), Popup.dp(c, 9), Popup.dp(c, 9), Popup.dp(c, 9));
    tile.addView(badge, new LinearLayout.LayoutParams(Popup.dp(c, 46), Popup.dp(c, 46)));

    LinearLayout words = Popup.column(c);
    words.setPadding(Popup.dp(c, 9), 0, 0, 0);
    TextView head = Popup.text(c, title, 15, Color.WHITE);
    head.setTypeface(Typeface.create(Typeface.SERIF, Typeface.BOLD));
    head.setGravity(Gravity.START);
    head.setShadowLayer(3, 0, 2, 0x99000000);
    TextView sub = Popup.text(c, subtitle, 11, 0xE6FFFFFF);
    sub.setGravity(Gravity.START);
    words.addView(head);
    words.addView(sub);
    tile.addView(words, new LinearLayout.LayoutParams(0, -2, 1));

    return pressable(tile, title + ". " + subtitle, order, action);
  }

  /** Membuat tampilan bisa ditekan: mengecil saat disentuh, memantul saat dilepas. */
  private static View pressable(View tile, String description, int order, Runnable action) {
    tile.setContentDescription(description);
    tile.setClickable(true);
    tile.setFocusable(true);
    tile.setOnTouchListener((v, e) -> {
      int a = e.getActionMasked();
      if (a == android.view.MotionEvent.ACTION_DOWN) v.animate().scaleX(.93f).scaleY(.93f).setStartDelay(0).setDuration(80).start();
      else if (a == android.view.MotionEvent.ACTION_UP || a == android.view.MotionEvent.ACTION_CANCEL)
        v.animate().scaleX(1).scaleY(1).setStartDelay(0).setDuration(220).setInterpolator(new OvershootInterpolator(4)).start();
      return false;
    });
    tile.setOnClickListener(v -> {
      Popup.clickSound.run();
      action.run();
    });
    tile.setTag(order);
    return tile;
  }

  /** Tombol utama selebar layar: lencana besar yang berdenyut dan tanda panah. */
  static View hero(Context c, int icon, String title, String subtitle, int color, int order, Runnable action) {
    LinearLayout box = new LinearLayout(c);
    box.setGravity(Gravity.CENTER_VERTICAL);
    GradientDrawable bg = new GradientDrawable(GradientDrawable.Orientation.LEFT_RIGHT,
        new int[] {Popup.mix(color, Color.BLACK, .25f), color, Popup.mix(color, Color.WHITE, .3f)});
    bg.setCornerRadius(Popup.dp(c, 26));
    bg.setStroke(Popup.dp(c, 2), Popup.GOLD);
    box.setBackground(bg);
    box.setElevation(Popup.dp(c, 12));
    box.setClipChildren(false); // lencana yang berdenyut tidak terpotong
    box.setClipToPadding(false);
    box.setPadding(Popup.dp(c, 12), Popup.dp(c, 12), Popup.dp(c, 14), Popup.dp(c, 12));

    ImageView badge = badge(c, icon, 0x55000000, 14);
    box.addView(badge, new LinearLayout.LayoutParams(Popup.dp(c, 60), Popup.dp(c, 60)));
    pulse(badge);

    LinearLayout words = Popup.column(c);
    words.setPadding(Popup.dp(c, 14), 0, Popup.dp(c, 8), 0);
    words.addView(label(c, title, 21, Color.WHITE, true));
    words.addView(label(c, subtitle, 12, 0xF2FFFFFF, false));
    box.addView(words, new LinearLayout.LayoutParams(0, -2, 1));

    ImageView arrow = badge(c, R.drawable.ic_play, 0xFFFFD67A, 9);
    arrow.setColorFilter(0xFF3B2405);
    box.addView(arrow, new LinearLayout.LayoutParams(Popup.dp(c, 36), Popup.dp(c, 36)));
    return pressable(box, title + ". " + subtitle, order, action);
  }

  /** Kartu tegak: lencana ikon di atas, judul dan keterangan di tengah. */
  static View card(Context c, int icon, String title, String subtitle, int color, int order, Runnable action) {
    LinearLayout box = Popup.column(c);
    box.setGravity(Gravity.CENTER_HORIZONTAL);
    GradientDrawable bg = new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,
        new int[] {Popup.mix(color, Color.WHITE, .22f), color, Popup.mix(color, Color.BLACK, .55f)});
    bg.setCornerRadius(Popup.dp(c, 22));
    bg.setStroke(Popup.dp(c, 2), 0x77FFFFFF);
    box.setBackground(bg);
    box.setElevation(Popup.dp(c, 8));
    box.setPadding(Popup.dp(c, 6), Popup.dp(c, 12), Popup.dp(c, 6), Popup.dp(c, 10));
    box.addView(badge(c, icon, 0x48000000, 11), new LinearLayout.LayoutParams(Popup.dp(c, 50), Popup.dp(c, 50)));
    TextView head = label(c, title, 14, Color.WHITE, true);
    head.setGravity(Gravity.CENTER);
    head.setSingleLine(true);
    Popup.addRow(box, head, 7);
    TextView sub = label(c, subtitle, 11, 0xDDFFFFFF, false);
    sub.setGravity(Gravity.CENTER);
    sub.setSingleLine(true);
    Popup.addRow(box, sub, 1);
    return pressable(box, title + ". " + subtitle, order, action);
  }

  /** Satu tombol di bilah bawah: lingkaran berwarna dengan nama di bawahnya. */
  static View nav(Context c, int icon, String name, int color, int order, Runnable action) {
    LinearLayout box = Popup.column(c);
    box.setGravity(Gravity.CENTER_HORIZONTAL);
    ImageView round = new ImageView(c);
    round.setImageDrawable(Popup.badge(c, icon, color));
    box.addView(round, new LinearLayout.LayoutParams(Popup.dp(c, 46), Popup.dp(c, 46)));
    TextView text = label(c, name, 11, 0xFFEDE9FE, false);
    text.setGravity(Gravity.CENTER);
    text.setSingleLine(true);
    Popup.addRow(box, text, 4);
    return pressable(box, name, order, action);
  }

  private static ImageView badge(Context c, int icon, int fill, int padDp) {
    ImageView v = new ImageView(c);
    v.setImageDrawable(c.getDrawable(icon));
    GradientDrawable circle = Popup.round(c, fill, 40);
    circle.setStroke(Popup.dp(c, 2), Popup.GOLD);
    v.setBackground(circle);
    int p = Popup.dp(c, padDp);
    v.setPadding(p, p, p, p);
    return v;
  }

  private static TextView label(Context c, String value, float size, int color, boolean title) {
    TextView t = Popup.text(c, value, size, color);
    t.setGravity(Gravity.START);
    if (title) {
      t.setTypeface(Typeface.create(Typeface.SERIF, Typeface.BOLD));
      t.setShadowLayer(3, 0, 2, 0x99000000);
    }
    return t;
  }

  private static void pulse(View v) {
    ValueAnimator beat = ValueAnimator.ofFloat(1, 1.09f);
    beat.setDuration(850);
    beat.setRepeatCount(ValueAnimator.INFINITE);
    beat.setRepeatMode(ValueAnimator.REVERSE);
    beat.addUpdateListener(a -> {
      v.setScaleX((float) a.getAnimatedValue());
      v.setScaleY((float) a.getAnimatedValue());
    });
    v.addOnAttachStateChangeListener(new View.OnAttachStateChangeListener() {
      @Override public void onViewAttachedToWindow(View view) { beat.start(); }
      @Override public void onViewDetachedFromWindow(View view) { beat.cancel(); }
    });
  }

  /** Mainkan ulang animasi masuk ubin. */
  static void enter(View tile) {
    int order = tile.getTag() instanceof Integer ? (Integer) tile.getTag() : 0;
    tile.animate().cancel();
    tile.setAlpha(0);
    tile.setTranslationY(Popup.dp(tile.getContext(), 40));
    tile.setScaleX(.8f);
    tile.setScaleY(.8f);
    tile.animate().alpha(1).translationY(0).scaleX(1).scaleY(1).setStartDelay(80 + order * 70L).setDuration(420)
        .setInterpolator(new OvershootInterpolator(1.6f)).start();
  }
}
