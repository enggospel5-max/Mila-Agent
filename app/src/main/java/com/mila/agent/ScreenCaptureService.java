package com.mila.agent;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.graphics.Bitmap;
import android.graphics.PixelFormat;
import android.hardware.display.DisplayManager;
import android.hardware.display.VirtualDisplay;
import android.media.Image;
import android.media.ImageReader;
import android.media.projection.MediaProjection;
import android.media.projection.MediaProjectionManager;
import android.os.Build;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.IBinder;
import android.util.DisplayMetrics;
import android.view.WindowManager;

import java.nio.ByteBuffer;

/** User-authorized local screen capture used only for OCR, image and color matching. */
public class ScreenCaptureService extends Service {
    static final String ACTION_START = "com.mila.agent.SCREEN_CAPTURE_START";
    static final String ACTION_STOP = "com.mila.agent.SCREEN_CAPTURE_STOP";
    static final String EXTRA_RESULT_CODE = "capture_result_code";
    static final String EXTRA_RESULT_DATA = "capture_result_data";
    private static final String CHANNEL = "mila_screen_capture";
    private MediaProjection projection;
    private VirtualDisplay display;
    private ImageReader reader;
    private HandlerThread thread;
    private Handler handler;
    private static volatile boolean running;

    public static boolean isRunning() { return running && ScreenRecognition.hasFrame(); }

    @Override public void onCreate() {
        super.onCreate();
        createChannel();
        thread = new HandlerThread("MilaScreenCapture"); thread.start(); handler = new Handler(thread.getLooper());
    }

    @Override public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent == null || ACTION_STOP.equals(intent.getAction())) { stopSelf(); return START_NOT_STICKY; }
        if (!ACTION_START.equals(intent.getAction())) return START_NOT_STICKY;
        int resultCode = intent.getIntExtra(EXTRA_RESULT_CODE, 0);
        Intent data = getIntentExtra(intent, EXTRA_RESULT_DATA);
        if (data == null) { stopSelf(); return START_NOT_STICKY; }
        Notification.Builder notificationBuilder = Build.VERSION.SDK_INT >= 26
                ? new Notification.Builder(this, CHANNEL) : new Notification.Builder(this);
        Notification notification = notificationBuilder
                .setSmallIcon(android.R.drawable.ic_menu_view)
                .setContentTitle("Mila screen recognition active")
                .setContentText("Screen frames stay on this device for your automation")
                .setOngoing(true).build();
        if (Build.VERSION.SDK_INT >= 29) startForeground(48, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION);
        else startForeground(48, notification);
        try {
            MediaProjectionManager manager = (MediaProjectionManager) getSystemService(Context.MEDIA_PROJECTION_SERVICE);
            projection = manager.getMediaProjection(resultCode, data);
            if (projection == null) { stopSelf(); return START_NOT_STICKY; }
            projection.registerCallback(new MediaProjection.Callback() {
                @Override public void onStop() { releaseResources(); projection = null; stopSelf(); }
            }, handler);
            DisplayMetrics metrics = new DisplayMetrics();
            WindowManager wm = (WindowManager) getSystemService(WINDOW_SERVICE);
            if (Build.VERSION.SDK_INT >= 30) {
                android.view.WindowMetrics m = wm.getCurrentWindowMetrics();
                android.graphics.Rect bounds = m.getBounds(); metrics.widthPixels = bounds.width(); metrics.heightPixels = bounds.height();
                metrics.densityDpi = getResources().getDisplayMetrics().densityDpi;
            } else wm.getDefaultDisplay().getRealMetrics(metrics);
            int width = metrics.widthPixels, height = metrics.heightPixels, density = metrics.densityDpi;
            reader = ImageReader.newInstance(width, height, PixelFormat.RGBA_8888, 2);
            reader.setOnImageAvailableListener(this::onImageAvailable, handler);
            display = projection.createVirtualDisplay("MilaScreen", width, height, density,
                    DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, reader.getSurface(), null, handler);
            running = display != null;
        } catch (Exception ex) { releaseCapture(); stopSelf(); }
        return START_NOT_STICKY;
    }

    @SuppressWarnings("deprecation")
    private Intent getIntentExtra(Intent source, String key) {
        if (Build.VERSION.SDK_INT >= 33) return source.getParcelableExtra(key, Intent.class);
        return source.getParcelableExtra(key);
    }

    private void onImageAvailable(ImageReader imageReader) {
        Image image = null;
        try {
            image = imageReader.acquireLatestImage();
            if (image == null) return;
            Image.Plane[] planes = image.getPlanes();
            if (planes.length == 0) return;
            ByteBuffer buffer = planes[0].getBuffer();
            int pixelStride = planes[0].getPixelStride(), rowStride = planes[0].getRowStride();
            int rowPadding = rowStride - pixelStride * image.getWidth();
            Bitmap padded = Bitmap.createBitmap(image.getWidth() + rowPadding / pixelStride,
                    image.getHeight(), Bitmap.Config.ARGB_8888);
            padded.copyPixelsFromBuffer(buffer);
            Bitmap cropped = Bitmap.createBitmap(padded, 0, 0, image.getWidth(), image.getHeight());
            if (cropped != padded) padded.recycle();
            ScreenRecognition.setLatestFrame(cropped);
        } catch (Exception ignored) { }
        finally { if (image != null) image.close(); }
    }

    private void createChannel() {
        if (Build.VERSION.SDK_INT >= 26) {
            NotificationChannel c = new NotificationChannel(CHANNEL, "Mila screen recognition", NotificationManager.IMPORTANCE_LOW);
            ((NotificationManager) getSystemService(NOTIFICATION_SERVICE)).createNotificationChannel(c);
        }
    }

    private void releaseResources() {
        running = false;
        try { if (display != null) display.release(); } catch (Exception ignored) { }
        display = null;
        try { if (reader != null) reader.close(); } catch (Exception ignored) { }
        reader = null;
        ScreenRecognition.clearFrame();
    }

    private void releaseCapture() {
        MediaProjection current = projection;
        projection = null;
        releaseResources();
        try { if (current != null) current.stop(); } catch (Exception ignored) { }
    }

    @Override public void onDestroy() {
        releaseCapture();
        if (thread != null) { thread.quitSafely(); thread = null; }
        super.onDestroy();
    }

    @Override public IBinder onBind(Intent intent) { return null; }
}
