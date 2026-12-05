package com.riyan.caturmaster;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.ClipData;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.Scanner;
import org.json.JSONArray;
import org.json.JSONObject;

/** Bagikan APK, riwayat versi, dan update lewat GitHub Releases (repo publik, tanpa token). */
final class Updater {
  private static final String REPO = "rynnn10/Catur-Master";
  private static final String LATEST = "https://api.github.com/repos/" + REPO + "/releases/latest";
  private static final String DOWNLOADS = "https://github.com/" + REPO + "/releases/download/";
  static final String PAGE = "https://github.com/" + REPO + "/releases/latest";

  private final Activity activity;
  private AlertDialog dialog;
  private long lastCheck;
  private boolean busy;

  Updater(Activity activity) {
    this.activity = activity;
  }

  String version() {
    try {
      return activity.getPackageManager().getPackageInfo(activity.getPackageName(), 0).versionName;
    } catch (Exception e) {
      return "0";
    }
  }

  private void toast(String text) {
    Toast.makeText(activity, text, Toast.LENGTH_LONG).show();
  }

  private static void copy(InputStream in, OutputStream out) throws IOException {
    byte[] buffer = new byte[65536];
    for (int n; (n = in.read(buffer)) > 0; ) out.write(buffer, 0, n);
  }

  /** Sisakan hanya berkas yang sedang dipakai supaya cache tidak membengkak. */
  private File freshFile(String name) {
    File[] old = ShareProvider.folder(activity).listFiles();
    if (old != null) for (File f : old) f.delete();
    return new File(ShareProvider.folder(activity), name);
  }

  // ---------- bagikan ----------
  void share() {
    new AlertDialog.Builder(activity).setTitle("Bagikan aplikasi")
        .setItems(new String[] {"Kirim file APK", "Bagikan tautan unduhan"}, (d, which) -> {
          if (which == 0) shareApk();
          else send(new Intent(Intent.ACTION_SEND).setType("text/plain")
              .putExtra(Intent.EXTRA_TEXT, "Main Catur Master 3D! Unduh di sini: " + PAGE));
        }).show();
  }

  /** APK terpasang bernama base.apk, jadi disalin dulu dengan nama yang jelas. */
  private void shareApk() {
    try {
      File apk = freshFile("CaturMaster-v" + version() + ".apk");
      try (InputStream in = new FileInputStream(activity.getApplicationInfo().sourceDir);
           OutputStream out = new FileOutputStream(apk)) {
        copy(in, out);
      }
      Uri uri = ShareProvider.uri(apk);
      Intent intent = new Intent(Intent.ACTION_SEND).setType("application/vnd.android.package-archive")
          .putExtra(Intent.EXTRA_STREAM, uri)
          .putExtra(Intent.EXTRA_TEXT, "Catur Master 3D. Versi terbaru: " + PAGE)
          .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
      intent.setClipData(ClipData.newUri(activity.getContentResolver(), apk.getName(), uri));
      send(intent);
    } catch (Exception e) {
      toast("Gagal menyiapkan APK: " + e.getMessage());
    }
  }

  private void send(Intent intent) {
    activity.startActivity(Intent.createChooser(intent, "Bagikan Catur Master"));
  }

  // ---------- riwayat versi ----------
  void history() {
    String text;
    try (InputStream in = activity.getResources().openRawResource(R.raw.riwayat);
         Scanner s = new Scanner(in, "UTF-8")) {
      text = s.useDelimiter("\\A").next().replaceAll("(?m)^## (.*)$", "━━  Versi $1  ━━");
    } catch (Exception e) {
      text = "Riwayat tidak tersedia.";
    }
    TextView view = new TextView(activity);
    view.setText(text);
    view.setTextSize(15);
    int pad = Math.round(22 * activity.getResources().getDisplayMetrics().density);
    view.setPadding(pad, pad / 2, pad, pad / 2);
    ScrollView scroll = new ScrollView(activity);
    scroll.addView(view);
    new AlertDialog.Builder(activity).setTitle("Riwayat pembaruan (terpasang v" + version() + ")").setView(scroll)
        .setPositiveButton("Cek pembaruan", (d, w) -> check(true))
        .setNegativeButton("Tutup", null).show();
  }

  // ---------- update ----------
  private static HttpURLConnection open(String url) throws IOException {
    HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
    c.setConnectTimeout(15000);
    c.setReadTimeout(30000);
    c.setRequestProperty("User-Agent", "CaturMaster");
    return c;
  }

  /** manual = diminta pengguna, jadi hasil "tidak ada" dan galat ikut ditampilkan. */
  void check(boolean manual) {
    long now = System.currentTimeMillis();
    if (busy || (dialog != null && dialog.isShowing()) || (!manual && now - lastCheck < 3600_000)) return;
    lastCheck = now;
    busy = true;
    if (manual) toast("Memeriksa pembaruan…");
    new Thread(() -> {
      String error = null, tag = null, notes = "", url = null;
      try {
        HttpURLConnection c = open(LATEST);
        int code = c.getResponseCode();
        if (code == 200) {
          JSONObject release;
          try (Scanner s = new Scanner(c.getInputStream(), "UTF-8")) {
            release = new JSONObject(s.useDelimiter("\\A").next());
          }
          JSONArray assets = release.getJSONArray("assets");
          for (int i = 0; i < assets.length(); i++) {
            JSONObject a = assets.getJSONObject(i);
            if (a.getString("name").endsWith(".apk")) url = a.getString("browser_download_url");
          }
          tag = release.getString("tag_name").replaceFirst("^v", "");
          notes = release.optString("body", "").trim();
        } else if (code != 404) error = "server menjawab " + code; // 404: belum ada rilis
      } catch (Exception e) {
        error = "periksa koneksi internet";
      }
      String failure = error, found = tag, body = notes, link = url;
      activity.runOnUiThread(() -> {
        busy = false;
        if (activity.isFinishing()) return;
        if (found != null && link != null && Version.newer(found, version())) offer(found, body, link);
        else if (manual) toast(failure != null ? "Gagal memeriksa: " + failure : "Sudah versi terbaru (v" + version() + ").");
      });
    }).start();
  }

  private void offer(String tag, String notes, String url) {
    LinearLayout box = new LinearLayout(activity);
    box.setOrientation(LinearLayout.VERTICAL);
    int pad = Math.round(22 * activity.getResources().getDisplayMetrics().density);
    box.setPadding(pad, pad / 2, pad, 0);
    TextView info = new TextView(activity);
    info.setText("v" + version() + "  ke  v" + tag + "\n\n" + notes + "\n\nData tetap ada. Jangan uninstall.");
    info.setTextSize(15);
    ScrollView scroll = new ScrollView(activity);
    scroll.addView(info);
    box.addView(scroll, new LinearLayout.LayoutParams(-1, 0, 1));
    ProgressBar bar = new ProgressBar(activity, null, android.R.attr.progressBarStyleHorizontal);
    bar.setVisibility(ProgressBar.GONE);
    box.addView(bar);
    dialog = new AlertDialog.Builder(activity).setTitle("Versi baru tersedia").setView(box)
        .setPositiveButton("Update sekarang", null).setNegativeButton("Nanti", null).create();
    dialog.show();
    AlertDialog current = dialog;
    File[] ready = {null};
    // listener dipasang setelah show() supaya dialog tidak tertutup saat ditekan
    current.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(button -> {
      if (ready[0] != null) {
        install(ready[0]);
        return;
      }
      button.setEnabled(false);
      current.setCancelable(false);
      current.getButton(AlertDialog.BUTTON_NEGATIVE).setEnabled(false);
      bar.setVisibility(ProgressBar.VISIBLE);
      download(tag, url, bar, (file, error) -> {
        current.setCancelable(true);
        current.getButton(AlertDialog.BUTTON_NEGATIVE).setEnabled(true);
        button.setEnabled(true);
        if (error != null) {
          current.getButton(AlertDialog.BUTTON_POSITIVE).setText("Coba lagi");
          toast("Unduhan gagal: " + error);
        } else {
          ready[0] = file;
          current.getButton(AlertDialog.BUTTON_POSITIVE).setText("Pasang");
          install(file);
        }
      });
    });
  }

  private interface Done {
    void accept(File file, String error);
  }

  private void download(String tag, String url, ProgressBar bar, Done done) {
    File apk = freshFile("CaturMaster-v" + tag + ".apk");
    new Thread(() -> {
      String error = null;
      try {
        if (!url.startsWith(DOWNLOADS)) throw new IOException("alamat unduhan tidak dikenal");
        HttpURLConnection c = open(url);
        if (c.getResponseCode() != 200) throw new IOException("server menjawab " + c.getResponseCode());
        long total = c.getContentLength(), got = 0;
        try (InputStream in = c.getInputStream(); OutputStream out = new FileOutputStream(apk)) {
          byte[] buffer = new byte[65536];
          for (int n; (n = in.read(buffer)) > 0; ) {
            out.write(buffer, 0, n);
            got += n;
            if (total > 0) {
              int percent = (int) (got * 100 / total);
              activity.runOnUiThread(() -> bar.setProgress(percent));
            }
          }
        }
        if (total > 0 && got != total) throw new IOException("unduhan terputus");
      } catch (Exception e) {
        android.util.Log.w("CaturUpdate", "unduhan gagal", e);
        apk.delete();
        error = String.valueOf(e.getMessage()); // pesan bisa null; jangan dianggap sukses
      }
      String failure = error;
      activity.runOnUiThread(() -> done.accept(apk, failure));
    }).start();
  }

  /** Android memeriksa tanda tangan: APK dengan kunci berbeda ditolak. */
  private void install(File apk) {
    if (Build.VERSION.SDK_INT >= 26 && !activity.getPackageManager().canRequestPackageInstalls()) {
      toast("Aktifkan \"Izinkan dari sumber ini\", kembali, lalu tekan Pasang.");
      activity.startActivity(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
          Uri.parse("package:" + activity.getPackageName())));
      return;
    }
    activity.startActivity(new Intent(Intent.ACTION_VIEW)
        .setDataAndType(ShareProvider.uri(apk), "application/vnd.android.package-archive")
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION));
  }
}
