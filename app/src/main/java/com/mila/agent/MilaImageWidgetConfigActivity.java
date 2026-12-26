package com.mila.agent;

import android.app.Activity;
import android.appwidget.AppWidgetManager;
import android.content.ContentUris;
import android.content.Intent;
import android.database.Cursor;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.net.Uri;
import android.os.Bundle;
import android.provider.ContactsContract;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;

/** Contact setup uses ACTION_PICK and a temporary URI grant; Mila does not request READ_CONTACTS. */
public final class MilaImageWidgetConfigActivity extends Activity {
    private static final int REQUEST_CONTACT = 7401;
    private int widgetId = AppWidgetManager.INVALID_APPWIDGET_ID;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        setResult(RESULT_CANCELED);
        widgetId = getIntent().getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID);
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) { finish(); return; }
        launchSystemContactPicker();
    }

    private void launchSystemContactPicker() {
        try {
            Intent pick = new Intent(Intent.ACTION_PICK);
            pick.setDataAndType(ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                    ContactsContract.CommonDataKinds.Phone.CONTENT_TYPE);
            pick.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
            startActivityForResult(pick, REQUEST_CONTACT);
        } catch (Exception error) {
            android.widget.Toast.makeText(this, "No contacts picker is available", android.widget.Toast.LENGTH_LONG).show();
            finish();
        }
    }

    @Override protected void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request, result, data);
        if (request != REQUEST_CONTACT) return;
        if (result != RESULT_OK || data == null || data.getData() == null) { finish(); return; }
        Uri selectedPhone = data.getData();
        String name = "";
        String number = "";
        String photoUri = "";
        long contactId = -1L;
        try (Cursor cursor = getContentResolver().query(selectedPhone,
                new String[]{ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                        ContactsContract.CommonDataKinds.Phone.NUMBER,
                        ContactsContract.CommonDataKinds.Phone.CONTACT_ID,
                        ContactsContract.CommonDataKinds.Phone.PHOTO_URI},
                null, null, null)) {
            if (cursor == null || !cursor.moveToFirst()) throw new IllegalStateException("The selected contact is no longer available");
            name = value(cursor, ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME);
            number = value(cursor, ContactsContract.CommonDataKinds.Phone.NUMBER);
            String rawId = value(cursor, ContactsContract.CommonDataKinds.Phone.CONTACT_ID);
            try { contactId = Long.parseLong(rawId); } catch (NumberFormatException ignored) { contactId = -1L; }
            photoUri = value(cursor, ContactsContract.CommonDataKinds.Phone.PHOTO_URI);
        } catch (Exception error) {
            android.widget.Toast.makeText(this, "Could not read the selected contact: " + error.getMessage(), android.widget.Toast.LENGTH_LONG).show();
            finish(); return;
        }
        if (number.trim().isEmpty()) {
            android.widget.Toast.makeText(this, "This contact has no phone number. Choose a contact with a number.", android.widget.Toast.LENGTH_LONG).show();
            finish(); return;
        }
        try {
            android.content.SharedPreferences prefs = getSharedPreferences(MilaImageWidgetProvider.PREFS, MODE_PRIVATE);
            prefs.edit()
                    .putString(MilaImageWidgetProvider.KEY_NAME_PREFIX + widgetId, name.trim())
                    .putString(MilaImageWidgetProvider.KEY_NUMBER_PREFIX + widgetId, number.trim())
                    .apply();
            File photo = MilaImageWidgetProvider.imageFile(this, widgetId);
            boolean saved = false;
            if (!photoUri.isEmpty()) saved = saveContactPhoto(Uri.parse(photoUri), photo);
            if (!saved && contactId >= 0L) {
                Uri contactUri = ContentUris.withAppendedId(ContactsContract.Contacts.CONTENT_URI, contactId);
                try (InputStream in = ContactsContract.Contacts.openContactPhotoInputStream(getContentResolver(), contactUri, true)) {
                    if (in != null) saved = savePhotoBytes(readBounded(in, 5 * 1024 * 1024), photo);
                } catch (Exception ignored) { }
            }
            if (!saved && photo.exists()) photo.delete();
            AppWidgetManager manager = AppWidgetManager.getInstance(this);
            MilaImageWidgetProvider.updateOne(this, manager, widgetId);
            setResult(RESULT_OK, new Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId));
        } catch (Exception error) {
            android.widget.Toast.makeText(this, "Could not save the contact widget: " + error.getMessage(), android.widget.Toast.LENGTH_LONG).show();
        } finally {
            finish();
        }
    }

    private boolean saveContactPhoto(Uri source, File destination) {
        try (InputStream in = getContentResolver().openInputStream(source)) {
            return in != null && savePhotoBytes(readBounded(in, 5 * 1024 * 1024), destination);
        } catch (Exception ignored) { return false; }
    }

    private boolean savePhotoBytes(byte[] bytes, File destination) {
        Bitmap bitmap = null;
        try {
            BitmapFactory.Options bounds = new BitmapFactory.Options();
            bounds.inJustDecodeBounds = true;
            BitmapFactory.decodeByteArray(bytes, 0, bytes.length, bounds);
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0 || (long) bounds.outWidth * bounds.outHeight > 20_000_000L) return false;
            BitmapFactory.Options options = new BitmapFactory.Options();
            int largest = Math.max(bounds.outWidth, bounds.outHeight);
            while (largest / options.inSampleSize > 512 && options.inSampleSize < 128) options.inSampleSize *= 2;
            bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.length, options);
            if (bitmap == null) return false;
            int edge = Math.max(bitmap.getWidth(), bitmap.getHeight());
            if (edge > 512) {
                float scale = 512f / edge;
                Bitmap scaled = Bitmap.createScaledBitmap(bitmap, Math.max(1, Math.round(bitmap.getWidth() * scale)),
                        Math.max(1, Math.round(bitmap.getHeight() * scale)), true);
                if (scaled != bitmap) { bitmap.recycle(); bitmap = scaled; }
            }
            File parent = destination.getParentFile();
            if (parent != null && !parent.exists() && !parent.mkdirs()) return false;
            try (FileOutputStream out = new FileOutputStream(destination)) {
                if (!bitmap.compress(Bitmap.CompressFormat.JPEG, 86, out)) return false;
                out.flush();
            }
            return true;
        } catch (Exception ignored) {
            if (destination.exists()) destination.delete();
            return false;
        } finally {
            if (bitmap != null) bitmap.recycle();
        }
    }

    private static String value(Cursor cursor, String column) {
        int index = cursor.getColumnIndex(column);
        return index < 0 || cursor.isNull(index) ? "" : cursor.getString(index);
    }

    private static byte[] readBounded(InputStream input, int maximum) throws java.io.IOException {
        ByteArrayOutputStream output = new ByteArrayOutputStream();
        byte[] buffer = new byte[8192];
        int count;
        while ((count = input.read(buffer)) != -1) {
            if (output.size() + count > maximum) throw new java.io.IOException("Contact photo is larger than 5 MB");
            output.write(buffer, 0, count);
        }
        return output.toByteArray();
    }
}
