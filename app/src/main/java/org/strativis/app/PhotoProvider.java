package org.strativis.app;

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

/**
 * Gives the camera app a place to write the outcrop photo (in the app cache),
 * so the photo can be used to pick a colour or attach to a bed. Only this app
 * can read it.
 */
public class PhotoProvider extends ContentProvider {

    public static final String AUTHORITY = BuildConfig.APPLICATION_ID + ".photo";
    private static final String FILE_NAME = "outcrop_photo.jpg";

    public static Uri photoUri() {
        return Uri.parse("content://" + AUTHORITY + "/" + FILE_NAME);
    }

    public static void clearPhoto(Context context) {
        if (context != null) {
            File f = new File(context.getCacheDir(), FILE_NAME);
            if (f.exists()) {
                //noinspection ResultOfMethodCallIgnored
                f.delete();
            }
        }
    }

    public static boolean hasPhoto(Context context) {
        if (context == null) {
            return false;
        }
        File f = new File(context.getCacheDir(), FILE_NAME);
        return f.exists() && f.length() > 0;
    }

    private File photoFile() {
        Context ctx = getContext();
        if (ctx == null) {
            throw new IllegalStateException("PhotoProvider context unavailable");
        }
        return new File(ctx.getCacheDir(), FILE_NAME);
    }

    @Override
    public boolean onCreate() {
        return true;
    }

    @Override
    public ParcelFileDescriptor openFile(Uri uri, String mode) throws FileNotFoundException {
        int m = ParcelFileDescriptor.parseMode(mode);
        if (mode != null && mode.indexOf('w') >= 0) {
            // Ensure "rw" camera writers truncate any previous JPEG instead of leaving trailing bytes
            m |= ParcelFileDescriptor.MODE_CREATE | ParcelFileDescriptor.MODE_TRUNCATE;
        }
        return ParcelFileDescriptor.open(photoFile(), m);
    }

    @Override
    public Cursor query(Uri uri, String[] projection, String selection, String[] args, String sort) {
        String[] cols = projection != null && projection.length > 0
            ? projection
            : new String[] {OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE};
        Object[] row = new Object[cols.length];
        long size = photoFile().length();
        for (int i = 0; i < cols.length; i++) {
            if (OpenableColumns.DISPLAY_NAME.equals(cols[i])) {
                row[i] = FILE_NAME;
            } else if (OpenableColumns.SIZE.equals(cols[i])) {
                row[i] = size;
            } else {
                row[i] = null;
            }
        }
        MatrixCursor c = new MatrixCursor(cols, 1);
        c.addRow(row);
        return c;
    }

    @Override
    public String getType(Uri uri) {
        return "image/jpeg";
    }

    @Override
    public Uri insert(Uri uri, ContentValues values) {
        return null;
    }

    @Override
    public int delete(Uri uri, String selection, String[] args) {
        return photoFile().delete() ? 1 : 0;
    }

    @Override
    public int update(Uri uri, ContentValues values, String selection, String[] args) {
        return 0;
    }
}
