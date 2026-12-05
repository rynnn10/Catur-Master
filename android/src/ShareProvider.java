package com.riyan.caturmaster;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.ParcelFileDescriptor;
import android.provider.OpenableColumns;
import java.io.File;
import java.io.FileNotFoundException;

/** Memberi aplikasi lain (medsos, pemasang Android) akses baca ke APK di cache/apk, hanya itu. */
public class ShareProvider extends ContentProvider {
  static File folder(Context context) {
    File f = new File(context.getCacheDir(), "apk");
    f.mkdirs();
    return f;
  }

  static Uri uri(File file) {
    return Uri.parse("content://com.riyan.caturmaster.berkas/" + Uri.encode(file.getName()));
  }

  private File resolve(Uri uri) throws FileNotFoundException {
    String name = uri.getLastPathSegment();
    // tolak nama yang mencoba keluar dari folder (mis. "../")
    if (name == null || name.contains("/") || name.startsWith(".")) throw new FileNotFoundException();
    File f = new File(folder(getContext()), name);
    if (!f.isFile()) throw new FileNotFoundException(name);
    return f;
  }

  @Override
  public ParcelFileDescriptor openFile(Uri uri, String mode) throws FileNotFoundException {
    if (!"r".equals(mode)) throw new FileNotFoundException("hanya baca");
    return ParcelFileDescriptor.open(resolve(uri), ParcelFileDescriptor.MODE_READ_ONLY);
  }

  /** Nama berkas yang dilihat aplikasi penerima berasal dari sini. */
  @Override
  public Cursor query(Uri uri, String[] projection, String s, String[] args, String order) {
    String[] columns = projection != null ? projection : new String[] {OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE};
    MatrixCursor cursor = new MatrixCursor(columns);
    try {
      File f = resolve(uri);
      Object[] row = new Object[columns.length];
      for (int i = 0; i < columns.length; i++)
        row[i] = OpenableColumns.DISPLAY_NAME.equals(columns[i]) ? f.getName()
            : OpenableColumns.SIZE.equals(columns[i]) ? f.length() : null;
      cursor.addRow(row);
    } catch (FileNotFoundException ignored) {
      // kursor kosong
    }
    return cursor;
  }

  @Override public boolean onCreate() { return true; }
  @Override public String getType(Uri uri) { return "application/vnd.android.package-archive"; }
  @Override public Uri insert(Uri uri, ContentValues values) { return null; }
  @Override public int delete(Uri uri, String s, String[] args) { return 0; }
  @Override public int update(Uri uri, ContentValues values, String s, String[] args) { return 0; }
}
