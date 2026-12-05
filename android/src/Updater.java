package com.riyan.caturmaster;

import android.app.Activity;
import android.app.Dialog;
import android.content.ClipData;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import android.widget.Button;
import android.widget.ProgressBar;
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
  private Dialog dialog;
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
    new Popup(activity, "Ajak Temanmu!", R.drawable.ic_share, Popup.GREEN)
        .message("Sebarkan Catur Master dan cari lawan tangguh.")
        .button("Kirim file APK", R.drawable.ic_update, Popup.GREEN, this::shareApk)
        .button("Bagikan tautan unduhan", R.drawable.ic_share, Popup.SKY, () -> send(new Intent(Intent.ACTION_SEND)
            .setType("text/plain").putExtra(Intent.EXTRA_TEXT, "♟ Main Catur Master 3D! Unduh di sini: " + PAGE)))
        .button("Batal", 0, Popup.GREY, () -> {})
        .show();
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
    Popup popup = new Popup(activity, "Jejak Pembaruan", R.drawable.ic_update, Popup.SKY)
        .message("Versi terpasang: v" + version());
    try (InputStream in = activity.getResources().openRawResource(R.raw.riwayat);
         Scanner s = new Scanner(in, "UTF-8")) {
      int[] colors = {Popup.ORANGE, Popup.SKY, Popup.PURPLE, Popup.GREEN, Popup.PINK};
      int i = 0;
      for (String block : s.useDelimiter("\\A").next().replace("\r", "").split("(?m)^## ")) {
        if (block.trim().isEmpty()) continue;
        String[] lines = block.split("\n", 2);
        boolean installed = lines[0].startsWith(version() + " ");
        popup.add(Popup.section(activity, (i == 0 ? "🚀 " : "📦 ") + "Versi " + lines[0] + (installed ? "  ✅" : ""),
            colors[i % colors.length], lines.length > 1 ? lines[1].trim() : ""), 10);
        i++;
      }
    } catch (Exception e) {
      popup.message("Riwayat tidak tersedia.");
    }
    popup.button("Tutup", 0, Popup.GREY, () -> {}).show();
  }

  // ---------- update ----------
  private static HttpURLConnection open(String url) throws IOException {
    HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
    c.setConnectTimeout(15000);
    c.setReadTimeout(30000);
    c.setRequestProperty("User-Agent", "CaturMaster");
    return c;
  }

  /** Dipanggil tiap aplikasi dibuka; popup hanya muncul bila ada versi baru. Gagal atau offline: diam. */
  void check() {
    long now = System.currentTimeMillis();
    if (busy || (dialog != null && dialog.isShowing()) || now - lastCheck < 60_000) return; // GitHub membatasi 60 permintaan per jam
    lastCheck = now;
    busy = true;
    new Thread(() -> {
      String tag = null, notes = "", url = null;
      boolean failed = false;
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
        } else failed = code != 404; // 404: belum ada rilis
      } catch (Exception e) {
        failed = true;
      }
      String found = tag, body = notes, link = url;
      boolean retry = failed;
      activity.runOnUiThread(() -> {
        busy = false;
        if (retry) lastCheck = 0; // coba lagi saat aplikasi dibuka berikutnya
        if (activity.isFinishing()) return;
        if (found != null && link != null && Version.newer(found, version())) offer(found, body, link);
      });
    }).start();
  }

  private void offer(String tag, String notes, String url) {
    ProgressBar bar = new ProgressBar(activity, null, android.R.attr.progressBarStyleHorizontal);
    bar.setProgressTintList(android.content.res.ColorStateList.valueOf(Popup.GOLD));
    bar.setVisibility(ProgressBar.GONE);
    Popup popup = new Popup(activity, "Versi Baru!", R.drawable.ic_update, Popup.GREEN)
        .message("v" + version() + "  ➜  v" + tag)
        .add(Popup.section(activity, "🎁 Yang baru", Popup.GREEN, notes), 10)
        .add(bar, 10)
        .message("Data tetap ada. Jangan uninstall.");
    File[] ready = {null};
    Button[] later = {null}, go = {null};
    go[0] = popup.addButton("Update sekarang", R.drawable.ic_update, Popup.GREEN, () -> {
      if (ready[0] != null) {
        install(ready[0]);
        return;
      }
      go[0].setEnabled(false);
      later[0].setEnabled(false);
      popup.setCancelable(false);
      go[0].setText("Mengunduh…");
      bar.setVisibility(ProgressBar.VISIBLE);
      download(tag, url, bar, (file, error) -> {
        popup.setCancelable(true);
        go[0].setEnabled(true);
        later[0].setEnabled(true);
        if (error != null) {
          go[0].setText("Coba lagi");
          toast("Unduhan gagal: " + error);
        } else {
          ready[0] = file;
          go[0].setText("Pasang");
          install(file);
        }
      });
    });
    later[0] = popup.addButton("Nanti saja", 0, Popup.GREY, popup::dismiss);
    popup.setCanceledOnTouchOutside(false);
    dialog = popup;
    popup.show();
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
