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
import java.util.Scanner;

/** Bagikan APK, riwayat versi, dan update lewat GitHub Releases (repo publik, tanpa token). */
final class Updater {
  private static final String REPO = "rynnn10/Catur-Master";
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
    new Popup(activity, T.s("Ajak Temanmu!", "Invite Friends!"), R.drawable.ic_share, Popup.GREEN)
        .message(T.s("Sebarkan Catur Master dan cari lawan tangguh.", "Spread Catur Master and find worthy rivals."))
        .button(T.s("Kirim file APK", "Send APK file"), R.drawable.ic_update, Popup.GREEN, this::shareApk)
        .button(T.s("Bagikan tautan unduhan", "Share download link"), R.drawable.ic_share, Popup.SKY, () -> send(new Intent(Intent.ACTION_SEND)
            .setType("text/plain").putExtra(Intent.EXTRA_TEXT, T.s("Main Catur Master 3D! Unduh di sini: ", "Play Catur Master 3D! Download: ") + PAGE)))
        .button(T.s("Batal", "Cancel"), 0, Popup.GREY, () -> {})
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
          .putExtra(Intent.EXTRA_TEXT, T.s("Catur Master 3D. Versi terbaru: ", "Catur Master 3D. Latest version: ") + PAGE)
          .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
      intent.setClipData(ClipData.newUri(activity.getContentResolver(), apk.getName(), uri));
      send(intent);
    } catch (Exception e) {
      toast(T.s("Gagal menyiapkan APK: ", "Could not prepare APK: ") + e.getMessage());
    }
  }

  private void send(Intent intent) {
    activity.startActivity(Intent.createChooser(intent, T.s("Bagikan Catur Master", "Share Catur Master")));
  }

  // ---------- riwayat versi ----------
  void history() {
    Popup popup = new Popup(activity, T.s("Jejak Pembaruan", "Update History"), R.drawable.ic_update, Popup.SKY)
        .message(T.s("Versi terpasang: v", "Installed version: v") + version());
    try (InputStream in = activity.getResources().openRawResource(R.raw.riwayat);
         Scanner s = new Scanner(in, "UTF-8")) {
      int[] colors = {Popup.ORANGE, Popup.SKY, Popup.PURPLE, Popup.GREEN, Popup.PINK};
      int i = 0;
      for (String block : s.useDelimiter("\\A").next().replace("\r", "").split("(?m)^## ")) {
        if (block.trim().isEmpty()) continue;
        String[] lines = block.split("\n", 2);
        boolean installed = lines[0].startsWith(version() + " ");
        String[] head = lines[0].trim().split(" \\(");
        String when = head.length > 1 ? "\n" + Art.date(head[1].replace(")", "")) : "";
        android.text.SpannableString title = new android.text.SpannableString(T.s("Versi ", "Version ") + head[0] + when);
        title.setSpan(new android.text.style.RelativeSizeSpan(0.7f), title.length() - when.length(), title.length(), 0);
        popup.add(Popup.section(activity, installed ? R.drawable.ic_check : i == 0 ? R.drawable.ic_rocket : R.drawable.ic_box,
            title,
            colors[i % colors.length], lines.length > 1 ? lines[1].trim() : ""), 10);
        i++;
      }
    } catch (Exception e) {
      popup.message(T.s("Riwayat tidak tersedia.", "History unavailable."));
    }
    popup.button(T.s("Tutup", "Close"), 0, Popup.GREY, () -> {}).show();
  }

  // ---------- update ----------
  private static HttpURLConnection open(String url) throws IOException {
    HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
    c.setConnectTimeout(15000);
    c.setReadTimeout(30000);
    c.setRequestProperty("User-Agent", "CaturMaster");
    return c;
  }

  /**
   * Dipanggil tiap aplikasi dibuka; popup hanya muncul bila ada versi baru. Gagal atau offline: diam.
   * Memakai alamat web rilis, bukan api.github.com: API dibatasi 60 permintaan per jam per IP
   * (di jaringan seluler IP dipakai bersama) lalu menjawab 403.
   */
  void check() {
    long now = System.currentTimeMillis();
    if (busy || (dialog != null && dialog.isShowing()) || now - lastCheck < 60_000) return;
    lastCheck = now;
    busy = true;
    new Thread(() -> {
      String tag = null, notes = "";
      boolean failed = false;
      try {
        HttpURLConnection c = open(PAGE);
        c.setInstanceFollowRedirects(false);
        int code = c.getResponseCode();
        if (code / 100 == 3) tag = Version.fromLocation(c.getHeaderField("Location"));
        else failed = true;
        if (tag != null && Version.newer(tag, version())) notes = read(DOWNLOADS + "v" + tag + "/catatan.txt");
      } catch (Exception e) {
        failed = true;
      }
      String found = tag, body = notes;
      boolean retry = failed;
      activity.runOnUiThread(() -> {
        busy = false;
        if (retry) lastCheck = 0; // coba lagi saat aplikasi dibuka berikutnya
        if (activity.isFinishing() || found == null || !Version.newer(found, version())) return;
        offer(found, body, DOWNLOADS + "v" + found + "/CaturMaster-v" + found + ".apk");
      });
    }).start();
  }

  /** Catatan rilis; kosong kalau tidak ada, karena update tetap bisa ditawarkan. */
  private static String read(String url) {
    try {
      HttpURLConnection c = open(url);
      if (c.getResponseCode() != 200) return "";
      try (Scanner s = new Scanner(c.getInputStream(), "UTF-8")) {
        return s.useDelimiter("\\A").hasNext() ? s.next().trim() : "";
      }
    } catch (IOException e) {
      return "";
    }
  }

  private void offer(String tag, String notes, String url) {
    ProgressBar bar = new ProgressBar(activity, null, android.R.attr.progressBarStyleHorizontal);
    bar.setProgressTintList(android.content.res.ColorStateList.valueOf(Popup.GOLD));
    bar.setVisibility(ProgressBar.GONE);
    Popup popup = new Popup(activity, T.s("Versi Baru!", "New Version!"), R.drawable.ic_update, Popup.GREEN)
        .message("v" + version() + "  ➜  v" + tag)
        .add(Popup.section(activity, R.drawable.ic_gift, T.s("Yang baru", "What is new"), Popup.GREEN, "• " + notes), 10)
        .add(bar, 10)
        .message(T.s("Data tetap ada. Jangan uninstall.", "Your data is kept. Do not uninstall."));
    File[] ready = {null};
    Button[] later = {null}, go = {null};
    go[0] = popup.addButton(T.s("Update sekarang", "Update now"), R.drawable.ic_update, Popup.GREEN, () -> {
      if (ready[0] != null) {
        install(ready[0]);
        return;
      }
      go[0].setEnabled(false);
      later[0].setEnabled(false);
      popup.setCancelable(false);
      go[0].setText(T.s("Mengunduh…", "Downloading…"));
      bar.setVisibility(ProgressBar.VISIBLE);
      download(tag, url, bar, (file, error) -> {
        popup.setCancelable(true);
        go[0].setEnabled(true);
        later[0].setEnabled(true);
        if (error != null) {
          go[0].setText(T.s("Coba lagi", "Try again"));
          toast(T.s("Unduhan gagal: ", "Download failed: ") + error);
        } else {
          ready[0] = file;
          go[0].setText(T.s("Pasang", "Install"));
          install(file);
        }
      });
    });
    later[0] = popup.addButton(T.s("Nanti saja", "Later"), 0, Popup.GREY, popup::dismiss);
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
      toast(T.s("Aktifkan \"Izinkan dari sumber ini\", kembali, lalu tekan Pasang.", "Enable \"Allow from this source\", come back, then tap Install."));
      activity.startActivity(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
          Uri.parse("package:" + activity.getPackageName())));
      return;
    }
    activity.startActivity(new Intent(Intent.ACTION_VIEW)
        .setDataAndType(ShareProvider.uri(apk), "application/vnd.android.package-archive")
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION));
  }
}
