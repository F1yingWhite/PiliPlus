package com.example.piliplus;

import static com.example.piliplus.MediaHelper.getCustomRemoteAction;
import static com.example.piliplus.MediaHelper.getRemoteAction;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.app.PictureInPictureParams;
import android.app.RemoteAction;
import android.app.SearchManager;
import android.content.ActivityNotFoundException;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.content.pm.ShortcutInfo;
import android.content.pm.ShortcutManager;
import android.content.pm.verify.domain.DomainVerificationManager;
import android.content.pm.verify.domain.DomainVerificationUserState;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Point;
import android.graphics.Rect;
import android.graphics.Typeface;
import android.graphics.drawable.Icon;
import android.media.session.PlaybackState;
import android.net.Uri;
import android.os.Build;
import android.provider.MediaStore;
import android.provider.Settings;
import android.util.Rational;
import android.util.Xml;
import android.view.WindowManager;
import android.view.WindowMetrics;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.annotation.RequiresApi;

import com.github.dart_lang.jni_flutter.JniFlutterPlugin;

import org.xmlpull.v1.XmlPullParser;

import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.lang.ref.WeakReference;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;

public final class AndroidHelper {
    public static volatile boolean isFoldable;

    public static volatile boolean isPipAvailable;

    public static volatile boolean isPipMode = false;

    private static volatile boolean featuresResolved = false;

    private static volatile Rational lastPipAspectRatio = new Rational(16, 9);

    private static volatile boolean lastPipAutoEnter = false;

    private static volatile boolean lastPipIsLive = false;

    private static volatile boolean lastPipIsPlaying = false;

    static {
        resolveSystemFeatures(getContext());
    }

    private AndroidHelper() {
    }

    static void resolveSystemFeatures(@Nullable Context context) {
        if (featuresResolved || context == null) {
            return;
        }
        PackageManager pm = context.getPackageManager();
        if (pm == null) {
            return;
        }
        isFoldable = Build.VERSION.SDK_INT >= Build.VERSION_CODES.R
                && pm.hasSystemFeature(PackageManager.FEATURE_SENSOR_HINGE_ANGLE);
        isPipAvailable = pm.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE);
        featuresResolved = true;
    }

    @Nullable
    private static Context getContext() {
        Context context = JniFlutterPlugin.getApplicationContext();
        if (context != null) {
            return context;
        }
        Activity activity = HostActivity.get();
        return activity != null ? activity.getApplicationContext() : null;
    }

    @Nullable
    private static Activity getLiveActivity(long engineId) {
        Activity activity = null;
        try {
            activity = JniFlutterPlugin.getActivity(engineId);
        } catch (NullPointerException ignored) {
        }
        if (activity != null && !activity.isFinishing() && !activity.isDestroyed()) {
            return activity;
        }
        activity = HostActivity.get();
        if (activity != null && !activity.isFinishing() && !activity.isDestroyed()) {
            return activity;
        }
        return null;
    }

    public static int sdkInt() {
        return Build.VERSION.SDK_INT;
    }

    public static void back() {
        Activity activity = HostActivity.get();
        if (activity != null && !activity.isFinishing() && activity.moveTaskToBack(false)) {
            return;
        }
        Context context = getContext();
        if (context == null) {
            return;
        }
        Intent intent = new Intent(Intent.ACTION_MAIN);
        intent.addCategory(Intent.CATEGORY_HOME);
        intent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        try {
            context.startActivity(intent);
        } catch (ActivityNotFoundException | SecurityException ignored) {
        }
    }

    public static void biliSendCommAntifraud(
            int action, long oid, int type, long rpId, long root, long parent, long ctime, @NonNull String commentText,
            String pictures, @NonNull String sourceId, long uid, @NonNull String cookie
    ) {
        Context context = getContext();
        if (context == null) {
            return;
        }
        Intent intent = new Intent();
        intent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        intent.setComponent(new ComponentName(
                "icu.freedomIntrovert.biliSendCommAntifraud",
                "icu.freedomIntrovert.biliSendCommAntifraud.ByXposedLaunchedActivity"
        ));
        intent.putExtra("action", action);
        intent.putExtra("oid", oid);
        intent.putExtra("type", type);
        intent.putExtra("rpid", rpId);
        intent.putExtra("root", root);
        intent.putExtra("parent", parent);
        intent.putExtra("ctime", ctime);
        intent.putExtra("comment_text", commentText);
        if (pictures != null) {
            intent.putExtra("pictures", pictures);
        }
        intent.putExtra("source_id", sourceId);
        intent.putExtra("uid", uid);
        ArrayList<String> cookiesList = new ArrayList<>(1);
        cookiesList.add(cookie);
        intent.putStringArrayListExtra("cookies", cookiesList);
        try {
            context.startActivity(intent);
        } catch (ActivityNotFoundException | SecurityException ignored) {
        }
    }

    public static void openLinkVerifySettings() {
        Context context = getContext();
        if (context == null) {
            return;
        }
        Uri uri = Uri.parse("package:" + context.getPackageName());
        try {
            Intent intent;
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                intent = new Intent(Settings.ACTION_APP_OPEN_BY_DEFAULT_SETTINGS, uri);
            } else {
                intent = new Intent(Intent.ACTION_MAIN, uri);
                intent.setClassName(
                        "com.android.settings",
                        "com.android.settings.applications.InstalledAppOpenByDefaultActivity"
                );
            }
            intent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            context.startActivity(intent);
        } catch (Exception ignored) {
            Intent intent = new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, uri);
            intent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            try {
                context.startActivity(intent);
            } catch (ActivityNotFoundException | SecurityException ignoredFallback) {
            }
        }
    }

    public static boolean openMusic(@NonNull String title, String artist, String album) {
        Context context = getContext();
        if (context == null) {
            return false;
        }
        Intent intent = new Intent(MediaStore.INTENT_ACTION_MEDIA_SEARCH);
        intent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        intent.putExtra(SearchManager.QUERY, title);
        intent.putExtra(MediaStore.EXTRA_MEDIA_TITLE, title);
        if (artist != null) {
            intent.putExtra(MediaStore.EXTRA_MEDIA_ARTIST, artist);
        }
        if (album != null) {
            intent.putExtra(MediaStore.EXTRA_MEDIA_ALBUM, album);
        }
        intent.addCategory(Intent.CATEGORY_DEFAULT);

        try {
            context.startActivity(intent);
            return true;
        } catch (ActivityNotFoundException | SecurityException ignored) {
        }

        try {
            intent.setAction(MediaStore.INTENT_ACTION_MEDIA_PLAY_FROM_SEARCH);
            context.startActivity(intent);
            return true;
        } catch (ActivityNotFoundException | SecurityException ignored) {
        }

        return false;
    }

    private static Rational clampPipAspectRatio(int width, int height) {
        if (width <= 0 || height <= 0) {
            return new Rational(16, 9);
        }
        if ((long) width * 239L < (long) height * 100L) {
            return new Rational(100, 239);
        }
        if ((long) width * 100L > (long) height * 239L) {
            return new Rational(239, 100);
        }
        return new Rational(width, height);
    }

    public static void enterPip(long engineId, int width, int height, boolean autoEnter, boolean isLive, boolean isPlaying) {
        if (!isPipAvailable || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return;
        }
        Activity activity = getLiveActivity(engineId);
        if (activity == null) {
            return;
        }
        try {
            Rational aspectRatio = clampPipAspectRatio(width, height);
            lastPipAspectRatio = aspectRatio;
            lastPipIsLive = isLive;
            lastPipIsPlaying = isPlaying;
            if (autoEnter) {
                lastPipAutoEnter = true;
            }
            PictureInPictureParams.Builder builder = new PictureInPictureParams.Builder()
                    .setAspectRatio(lastPipAspectRatio);
            setPipActions(activity, builder, isLive, isPlaying);
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                builder.setAutoEnterEnabled(lastPipAutoEnter);
            }
            if (autoEnter) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    activity.setPictureInPictureParams(builder.build());
                }
            } else {
                activity.enterPictureInPictureMode(builder.build());
            }
        } catch (IllegalArgumentException | IllegalStateException | SecurityException | UnsupportedOperationException ignored) {
        }
    }

    public static void updatePipAspectRatio(long engineId, int width, int height) {
        if (!isPipAvailable || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return;
        }
        Activity activity = getLiveActivity(engineId);
        if (activity == null) {
            return;
        }
        try {
            lastPipAspectRatio = clampPipAspectRatio(width, height);
            PictureInPictureParams.Builder builder = new PictureInPictureParams.Builder()
                    .setAspectRatio(lastPipAspectRatio);
            setPipActions(activity, builder, lastPipIsLive, lastPipIsPlaying);
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                builder.setAutoEnterEnabled(lastPipAutoEnter);
            }
            activity.setPictureInPictureParams(builder.build());
        } catch (IllegalArgumentException | IllegalStateException | SecurityException | UnsupportedOperationException ignored) {
        }
    }

    public static void updatePipActions(long engineId, boolean isLive, boolean isPlaying) {
        if (!isPipAvailable || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return;
        }
        Activity activity = getLiveActivity(engineId);
        if (activity == null) {
            return;
        }
        try {
            lastPipIsLive = isLive;
            lastPipIsPlaying = isPlaying;
            PictureInPictureParams.Builder builder = new PictureInPictureParams.Builder()
                    .setAspectRatio(lastPipAspectRatio);
            setPipActions(activity, builder, isLive, isPlaying);
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                builder.setAutoEnterEnabled(lastPipAutoEnter);
            }
            activity.setPictureInPictureParams(builder.build());
        } catch (IllegalArgumentException | IllegalStateException | SecurityException | UnsupportedOperationException ignored) {
        }
    }

    @RequiresApi(api = Build.VERSION_CODES.O)
    private static void setPipActions(Context context, PictureInPictureParams.Builder builder, boolean isLive, boolean isPlaying) {
        ArrayList<RemoteAction> actionList = new ArrayList<>(3);
        if (isLive) {
            actionList.add(getCustomRemoteAction(context, R.drawable.ic_player_refresh, 0, "ACTION_REFRESH"));
        } else {
            actionList.add(getRemoteAction(context, R.drawable.ic_player_rewind_10s, "ACTION_REWIND", PlaybackState.ACTION_REWIND));
        }
        if (isPlaying) {
            actionList.add(getRemoteAction(context, R.drawable.ic_player_pause, "ACTION_PAUSE", PlaybackState.ACTION_PAUSE));
        } else {
            actionList.add(getRemoteAction(context, R.drawable.ic_player_play, "ACTION_PLAY", PlaybackState.ACTION_PLAY));
        }
        if (isLive) {
            actionList.add(getCustomRemoteAction(context, R.drawable.ic_state_danmaku, 1, "ACTION_DM"));
        } else {
            actionList.add(getRemoteAction(context, R.drawable.ic_player_fast_forward_10s, "ACTION_FAST_FORWARD", PlaybackState.ACTION_FAST_FORWARD));
        }
        builder.setActions(actionList);
    }

    public static void disableAutoEnterPip(long engineId) {
        if (!isPipAvailable || Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return;
        }
        Activity activity = getLiveActivity(engineId);
        if (activity == null) {
            return;
        }
        try {
            lastPipAutoEnter = false;
            lastPipIsPlaying = false;
            PictureInPictureParams.Builder builder = new PictureInPictureParams.Builder()
                    .setAspectRatio(lastPipAspectRatio)
                    .setAutoEnterEnabled(false);
            setPipActions(activity, builder, lastPipIsLive, lastPipIsPlaying);
            activity.setPictureInPictureParams(builder.build());
        } catch (IllegalArgumentException | IllegalStateException | SecurityException | UnsupportedOperationException ignored) {
        }
    }

    public static int[] maxScreenSize() {
        Activity activity = HostActivity.get();
        Context context = activity != null ? activity : getContext();
        if (context == null) {
            return null;
        }
        try {
            WindowManager wm = activity != null
                    ? activity.getWindowManager()
                    : context.getSystemService(WindowManager.class);
            if (wm == null && activity != null) {
                Context appContext = getContext();
                if (appContext != null) {
                    context = appContext;
                    wm = appContext.getSystemService(WindowManager.class);
                }
            }
            if (wm == null) {
                return null;
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                WindowMetrics metrics = wm.getMaximumWindowMetrics();
                float density = Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE
                        ? metrics.getDensity()
                        : 0f;
                if (density <= 0f) {
                    density = context.getResources().getDisplayMetrics().density;
                }
                if (density <= 0f) {
                    return null;
                }
                Rect maxBounds = metrics.getBounds();
                return new int[]{Math.round(maxBounds.width() / density), Math.round(maxBounds.height() / density)};
            } else {
                float density = context.getResources().getDisplayMetrics().density;
                if (density <= 0f) {
                    return null;
                }
                Point realSize = new Point();
                wm.getDefaultDisplay().getRealSize(realSize);
                return new int[]{Math.round(realSize.x / density), Math.round(realSize.y / density)};
            }
        } catch (Exception ignored) {
            return null;
        }
    }

    public static void createShortcut(@NonNull String id, @NonNull String uri, @NonNull String label, @NonNull String icon) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Context context = getContext();
            if (context == null) {
                return;
            }
            Context appContext = context.getApplicationContext();
            final Context finalContext = appContext != null ? appContext : context;
            new Thread(() -> {
                try {
                    ShortcutManager shortcutManager = finalContext.getSystemService(ShortcutManager.class);
                    if (shortcutManager == null) {
                        return;
                    }
                    boolean alreadyPinned = false;
                    List<ShortcutInfo> pinnedShortcuts = shortcutManager.getPinnedShortcuts();
                    if (pinnedShortcuts != null) {
                        for (ShortcutInfo existing : pinnedShortcuts) {
                            if (id.equals(existing.getId())) {
                                alreadyPinned = true;
                                break;
                            }
                        }
                    }
                    if (!alreadyPinned && !shortcutManager.isRequestPinShortcutSupported()) {
                        return;
                    }
                    Bitmap bitmap = decodeSampledBitmap(icon, 256);
                    Icon shortcutIcon = bitmap != null
                            ? Icon.createWithAdaptiveBitmap(bitmap)
                            : Icon.createWithResource(finalContext, R.mipmap.ic_launcher);
                    ShortcutInfo shortcut = new ShortcutInfo.Builder(finalContext, id)
                            .setShortLabel(label)
                            .setIcon(shortcutIcon)
                            .setIntent(new Intent(Intent.ACTION_VIEW, Uri.parse(uri)).setPackage(finalContext.getPackageName()))
                            .build();
                    if (alreadyPinned) {
                        shortcutManager.updateShortcuts(Collections.singletonList(shortcut));
                    } else {
                        shortcutManager.requestPinShortcut(shortcut, null);
                    }
                } catch (Exception ignored) {
                }
            }, "piliplus-shortcut").start();
        }
    }

    @Nullable
    private static Bitmap decodeSampledBitmap(@NonNull String path, int maxSize) {
        BitmapFactory.Options bounds = new BitmapFactory.Options();
        bounds.inJustDecodeBounds = true;
        BitmapFactory.decodeFile(path, bounds);
        int width = bounds.outWidth;
        int height = bounds.outHeight;
        if (width <= 0 || height <= 0) {
            return null;
        }
        int inSampleSize = 1;
        while ((width / inSampleSize) > maxSize || (height / inSampleSize) > maxSize) {
            inSampleSize *= 2;
        }
        BitmapFactory.Options decodeOpts = new BitmapFactory.Options();
        decodeOpts.inSampleSize = inSampleSize;
        Bitmap decoded = BitmapFactory.decodeFile(path, decodeOpts);
        if (decoded == null) {
            return null;
        }
        int decodedWidth = decoded.getWidth();
        int decodedHeight = decoded.getHeight();
        if (decodedWidth > maxSize || decodedHeight > maxSize) {
            float scale = Math.min((float) maxSize / decodedWidth, (float) maxSize / decodedHeight);
            int targetWidth = Math.max(1, Math.round(decodedWidth * scale));
            int targetHeight = Math.max(1, Math.round(decodedHeight * scale));
            Bitmap scaled = Bitmap.createScaledBitmap(decoded, targetWidth, targetHeight, true);
            if (scaled != decoded) {
                decoded.recycle();
            }
            return scaled;
        }
        return decoded;
    }

    private static void parseFontFamiliesFromXml(String path, LinkedHashSet<String> result) {
        File file = new File(path);
        if (!file.isFile() || !file.canRead()) {
            return;
        }
        try (InputStream is = new FileInputStream(file)) {
            XmlPullParser parser = Xml.newPullParser();
            parser.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, false);
            parser.setInput(is, null);
            int eventType = parser.getEventType();
            while (eventType != XmlPullParser.END_DOCUMENT) {
                if (eventType == XmlPullParser.START_TAG) {
                    String tag = parser.getName();
                    if ("family".equals(tag) || "alias".equals(tag)) {
                        String name = parser.getAttributeValue(null, "name");
                        if (name != null && !name.isEmpty()) {
                            result.add(name);
                        }
                    }
                }
                eventType = parser.next();
            }
        } catch (Exception ignored) {
        }
    }

    @SuppressWarnings("unchecked")
    public static String[] fontFamilies() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            Map<String, Typeface> systemFontMap = null;
            try {
                @SuppressLint("BlockedPrivateApi") Method method = Typeface.class.getDeclaredMethod("getSystemFontMap");
                method.setAccessible(true);
                systemFontMap = (Map<String, Typeface>) method.invoke(null);
            } catch (Exception ignored) {
                try {
                    @SuppressLint("DiscouragedPrivateApi") Field field = Typeface.class.getDeclaredField("sSystemFontMap");
                    field.setAccessible(true);
                    systemFontMap = (Map<String, Typeface>) field.get(null);
                } catch (Exception ignored0) {
                }
            }
            if (null != systemFontMap && !systemFontMap.isEmpty()) {
                return systemFontMap.keySet().toArray(new String[0]);
            }
        }
        LinkedHashSet<String> families = new LinkedHashSet<>();
        parseFontFamiliesFromXml("/system/etc/font_fallback.xml", families);
        parseFontFamiliesFromXml("/system/etc/fonts.xml", families);
        parseFontFamiliesFromXml("/product/etc/fonts_customization.xml", families);
        parseFontFamiliesFromXml("/system_ext/etc/fonts_customization.xml", families);
        parseFontFamiliesFromXml("/vendor/etc/fonts_customization.xml", families);
        if (!families.isEmpty()) {
            return families.toArray(new String[0]);
        }
        return null;
    }

    public static void updateDocProvider(boolean enabled) {
        Context context = getContext();
        if (context == null) {
            return;
        }
        PackageManager pm = context.getPackageManager();
        if (pm == null) {
            return;
        }
        final ComponentName componentName = new ComponentName(context, BiliDocumentsProvider.class);
        final int state = enabled ? PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                : PackageManager.COMPONENT_ENABLED_STATE_DISABLED;
        pm.setComponentEnabledSetting(componentName, state, PackageManager.DONT_KILL_APP);
    }

    @RequiresApi(api = Build.VERSION_CODES.S)
    public static boolean isDomainVerified(@NonNull String domain) {
        try {
            Context context = getContext();
            if (context == null) return false;
            DomainVerificationManager manager =
                    context.getSystemService(DomainVerificationManager.class);
            if (manager == null) return false;
            DomainVerificationUserState userState =
                    manager.getDomainVerificationUserState(context.getPackageName());
            if (userState == null) return false;
            Map<String, Integer> hostToStateMap = userState.getHostToStateMap();
            Integer stateValue = hostToStateMap.get(domain);
            if (stateValue == null) return false;
            return stateValue == DomainVerificationUserState.DOMAIN_STATE_VERIFIED ||
                    stateValue == DomainVerificationUserState.DOMAIN_STATE_SELECTED;
        } catch (Exception ignored) {
        }
        return false;
    }

    public static String openUrl(@NonNull String url) {
        Context context = getContext();
        if (context == null) {
            return "context unavailable";
        }
        String pkg = context.getPackageName();
        PackageManager pm = context.getPackageManager();
        if (pm == null) {
            return "package manager unavailable";
        }

        try {
            Uri parsedUri = Uri.parse(url);
            Intent intent = new Intent(Intent.ACTION_VIEW, parsedUri);
            intent.addCategory(Intent.CATEGORY_BROWSABLE);
            intent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK);

            String scheme = parsedUri.getScheme();
            if ("http".equalsIgnoreCase(scheme) || "https".equalsIgnoreCase(scheme)) {
                Intent browserProbe = new Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com"));
                browserProbe.addCategory(Intent.CATEGORY_BROWSABLE);
                ResolveInfo defaultBrowser;
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    defaultBrowser = pm.resolveActivity(
                            browserProbe,
                            PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_DEFAULT_ONLY)
                    );
                } else {
                    defaultBrowser = pm.resolveActivity(browserProbe, PackageManager.MATCH_DEFAULT_ONLY);
                }
                if (defaultBrowser != null && defaultBrowser.activityInfo != null) {
                    String browserPkg = defaultBrowser.activityInfo.packageName;
                    if (browserPkg != null
                            && !browserPkg.isEmpty()
                            && !pkg.equals(browserPkg)
                            && !"android".equals(browserPkg)
                            && !"com.android.intentresolver".equals(browserPkg)) {
                        Intent browserIntent = new Intent(intent).setPackage(browserPkg);
                        try {
                            context.startActivity(browserIntent);
                            return null;
                        } catch (ActivityNotFoundException | SecurityException ignored) {
                        }
                    }
                }
            }

            List<ResolveInfo> resolveInfos;
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                resolveInfos = pm.queryIntentActivities(
                        intent,
                        PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_ALL)
                );
            } else {
                resolveInfos = pm.queryIntentActivities(intent, PackageManager.MATCH_ALL);
            }

            ArrayList<Intent> external = new ArrayList<>();
            ArrayList<ComponentName> ownComponents = new ArrayList<>();
            for (ResolveInfo info : resolveInfos) {
                if (info.activityInfo == null) {
                    continue;
                }
                String packageName = info.activityInfo.packageName;
                ComponentName component = new ComponentName(packageName, info.activityInfo.name);
                if (pkg.equals(packageName)) {
                    ownComponents.add(component);
                } else {
                    external.add(new Intent(intent).setComponent(component));
                }
            }
            if (external.isEmpty()) {
                return "package not found";
            } else if (external.size() == 1) {
                context.startActivity(external.get(0));
            } else {
                Intent chooser = Intent.createChooser(intent, null);
                if (!ownComponents.isEmpty()) {
                    ComponentName[] excludedOwnComponents = ownComponents.toArray(new ComponentName[0]);
                    chooser.putExtra(Intent.EXTRA_EXCLUDE_COMPONENTS, excludedOwnComponents);
                }
                chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                context.startActivity(chooser);
            }
            return null;
        } catch (Exception e) {
            return e.toString();
        }
    }

    public static String manufacturer() {
        return Build.MANUFACTURER;
    }

    public static boolean isChromeOS() {
        Context context = getContext();
        PackageManager pm = context != null ? context.getPackageManager() : null;
        if (pm != null) {
            if (Build.VERSION.SDK_INT >= 27 && pm.hasSystemFeature(PackageManager.FEATURE_PC)) {
                return true;
            }
            if (pm.hasSystemFeature("org.chromium.arc")
                    || pm.hasSystemFeature("org.chromium.arc.device_management")) {
                return true;
            }
        }
        return Build.DEVICE != null && Build.DEVICE.matches(".+_cheets|cheets_.+");
    }

    static final class HostActivity {
        private static volatile WeakReference<Activity> current;

        private HostActivity() {
        }

        static void set(@Nullable Activity activity) {
            current = activity != null ? new WeakReference<>(activity) : null;
            if (activity != null) {
                Context appContext = activity.getApplicationContext();
                resolveSystemFeatures(appContext != null ? appContext : activity);
            }
        }

        static void clear(@NonNull Activity activity) {
            WeakReference<Activity> ref = current;
            if (ref != null && ref.get() == activity) {
                current = null;
            }
        }

        @Nullable
        static Activity get() {
            WeakReference<Activity> ref = current;
            if (ref == null) {
                return null;
            }
            Activity activity = ref.get();
            if (activity == null || activity.isFinishing() || activity.isDestroyed()) {
                return null;
            }
            return activity;
        }
    }

    public static final class ToDart {
        public static volatile Runnable onUserLeaveHint;
        public static volatile Runnable onConfigurationChanged;
        public static volatile Runnable onPictureInPictureModeChanged;

        private ToDart() {
        }
    }
}
