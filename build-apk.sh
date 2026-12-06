#!/bin/bash
set -euo pipefail

# Run from the extracted source directory.
: "${ANDROID_SDK_ROOT:=${ANDROID_HOME:-}}"
if [[ -z "$ANDROID_SDK_ROOT" ]]; then echo "Set ANDROID_SDK_ROOT or ANDROID_HOME" >&2; exit 1; fi

echo "=== [1/6] Building Web Application with Vite ==="
npm run build

BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/applebot-native-build.XXXXXXXX")"
trap 'rm -rf "$BUILD_DIR"' EXIT
mkdir -p "$BUILD_DIR/src/com/applebot/app" \
  "$BUILD_DIR/res/values" \
  "$BUILD_DIR/res/mipmap-mdpi" \
  "$BUILD_DIR/res/mipmap-hdpi" \
  "$BUILD_DIR/res/mipmap-xhdpi" \
  "$BUILD_DIR/res/mipmap-xxhdpi" \
  "$BUILD_DIR/res/mipmap-xxxhdpi" \
  "$BUILD_DIR/assets" \
  "$BUILD_DIR/gen" \
  "$BUILD_DIR/obj" \
  "$BUILD_DIR/compiled_res"

echo "=== [2/6] Preparing Android Manifest & Resources ==="
cat <<'EOF' > "$BUILD_DIR/AndroidManifest.xml"
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="com.applebot.app"
    android:versionCode="1"
    android:versionName="1.0.0">

    <uses-sdk
        android:minSdkVersion="26"
        android:targetSdkVersion="34" />

    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
    <uses-permission android:name="android.permission.VIBRATE" />

    <application
        android:allowBackup="true"
        android:icon="@mipmap/ic_launcher"
        android:roundIcon="@mipmap/ic_launcher"
        android:label="@string/app_name"
        android:theme="@style/AppTheme"
        android:hardwareAccelerated="true"
        android:supportsRtl="true">
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:configChanges="orientation|screenSize|keyboardHidden|screenLayout"
            android:screenOrientation="portrait"
            android:windowSoftInputMode="adjustResize">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
EOF

cat <<'EOF' > "$BUILD_DIR/res/values/strings.xml"
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">APPLE BOT</string>
</resources>
EOF

cat <<'EOF' > "$BUILD_DIR/res/values/colors.xml"
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="colorPrimary">#04150d</color>
    <color name="colorPrimaryDark">#020b07</color>
    <color name="colorAccent">#10b981</color>
</resources>
EOF

cat <<'EOF' > "$BUILD_DIR/res/values/styles.xml"
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="AppTheme" parent="@android:style/Theme.DeviceDefault.NoActionBar">
        <item name="android:statusBarColor">#04150d</item>
        <item name="android:navigationBarColor">#020b07</item>
        <item name="android:windowBackground">#04150d</item>
    </style>
</resources>
EOF

# Launcher icons
# Generate crisp launcher icons from the 1024x1024 master icon
convert public/icon-1024.png -resize 48x48 "$BUILD_DIR/res/mipmap-mdpi/ic_launcher.png"
convert public/icon-1024.png -resize 72x72 "$BUILD_DIR/res/mipmap-hdpi/ic_launcher.png"
convert public/icon-1024.png -resize 96x96 "$BUILD_DIR/res/mipmap-xhdpi/ic_launcher.png"
convert public/icon-1024.png -resize 144x144 "$BUILD_DIR/res/mipmap-xxhdpi/ic_launcher.png"
convert public/icon-1024.png -resize 192x192 "$BUILD_DIR/res/mipmap-xxxhdpi/ic_launcher.png"

echo "=== [3/6] Copying Dist Assets to Android Assets ==="
cp -r dist/* "$BUILD_DIR/assets/"
rm -f "$BUILD_DIR/assets/"*.apk

echo "=== [4/6] Creating Native Android Activity ==="
cat <<'EOF' > "$BUILD_DIR/src/com/applebot/app/MainActivity.java"
package com.applebot.app;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.view.View;
import android.view.Window;
import android.view.WindowManager;
import android.webkit.ConsoleMessage;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Toast;

public class MainActivity extends Activity {
    private WebView webView;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        // Customize status bar and navigation bar color
        Window window = getWindow();
        window.clearFlags(WindowManager.LayoutParams.FLAG_TRANSLUCENT_STATUS);
        window.addFlags(WindowManager.LayoutParams.FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS);
        window.setStatusBarColor(Color.parseColor("#04150d"));
        window.setNavigationBarColor(Color.parseColor("#020b07"));

        // Setup WebView
        webView = new WebView(this);
        webView.setBackgroundColor(Color.parseColor("#04150d"));
        setContentView(webView);

        setupWebView();
        webView.loadUrl("file:///android_asset/index.html");
    }

    private void setupWebView() {
        WebSettings settings = webView.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setDatabaseEnabled(true);
        settings.setAllowFileAccess(true);
        settings.setAllowContentAccess(true);
        settings.setAllowFileAccessFromFileURLs(true);
        settings.setAllowUniversalAccessFromFileURLs(true);
        settings.setMediaPlaybackRequiresUserGesture(false);
        settings.setUseWideViewPort(true);
        settings.setLoadWithOverviewMode(true);
        settings.setSupportZoom(false);
        settings.setBuiltInZoomControls(false);
        settings.setDisplayZoomControls(false);
        settings.setCacheMode(WebSettings.LOAD_DEFAULT);

        webView.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onConsoleMessage(ConsoleMessage cm) {
                return true;
            }
        });

        webView.setWebViewClient(new WebViewClient() {
            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                return handleUrl(request.getUrl().toString());
            }

            @Override
            public boolean shouldOverrideUrlLoading(WebView view, String url) {
                return handleUrl(url);
            }

            private boolean handleUrl(String url) {
                if (url == null) return false;

                // Handle custom deep-link schemes (e.g. onexbet://)
                if (!url.startsWith("http://") && !url.startsWith("https://") && !url.startsWith("file://")) {
                    try {
                        Intent intent = new Intent(Intent.ACTION_VIEW, Uri.parse(url));
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                        startActivity(intent);
                        return true;
                    } catch (ActivityNotFoundException e) {
                        Toast.makeText(MainActivity.this, "\u062a\u0637\u0628\u064a\u0642 1XBET \u063a\u064a\u0631 \u0645\u062b\u0628\u062a \u0639\u0644\u0649 \u0647\u0630\u0627 \u0627\u0644\u062c\u0647\u0627\u0632", Toast.LENGTH_SHORT).show();
                        return true;
                    } catch (Exception e) {
                        return true;
                    }
                }
                return false;
            }
        });
    }

    @Override
    public void onBackPressed() {
        if (webView != null && webView.canGoBack()) {
            webView.goBack();
        } else {
            super.onBackPressed();
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (webView != null) webView.onResume();
    }

    @Override
    protected void onPause() {
        if (webView != null) webView.onPause();
        super.onPause();
    }

    @Override
    protected void onDestroy() {
        if (webView != null) {
            webView.destroy();
            webView = null;
        }
        super.onDestroy();
    }
}
EOF

echo "=== [5/6] Compiling Resources & Bytecode ==="
AAPT2="${ANDROID_SDK_ROOT}/build-tools/34.0.0/aapt2"
D8="${ANDROID_SDK_ROOT}/build-tools/34.0.0/d8"
ZIPALIGN="${ANDROID_SDK_ROOT}/build-tools/34.0.0/zipalign"
APKSIGNER="${ANDROID_SDK_ROOT}/build-tools/34.0.0/apksigner"
ANDROID_JAR="${ANDROID_SDK_ROOT}/platforms/android-34/android.jar"

cd "$BUILD_DIR"
$AAPT2 compile --dir res -o compiled_res/
$AAPT2 link \
  -I "$ANDROID_JAR" \
  --manifest AndroidManifest.xml \
  -A assets \
  --java gen \
  -o base.apk \
  --auto-add-overlay \
  compiled_res/*.flat

javac -encoding UTF-8 -cp "$ANDROID_JAR":gen -d obj src/com/applebot/app/MainActivity.java gen/com/applebot/app/R.java
$D8 --release --min-api 26 --output . obj/com/applebot/app/*.class
zip -u base.apk classes.dex

echo "=== [6/6] Aligning & Signing APK ==="
$ZIPALIGN -v -p 4 base.apk aligned.apk >/dev/null

# A fresh, disposable signing key makes this an installable build for testing.
# It cannot be used to update an APK signed with a different key.
KEYSTORE="$BUILD_DIR/applebot-debug.keystore"
KEYSTORE_PASSWORD="$(openssl rand -hex 24)"
export KEYSTORE_PASSWORD
keytool -genkeypair -keystore "$KEYSTORE" -alias applebot -keyalg RSA -keysize 2048 \
  -validity 10000 -storepass "$KEYSTORE_PASSWORD" -keypass "$KEYSTORE_PASSWORD" \
  -dname "CN=APPLE BOT Debug" -noprompt
"$APKSIGNER" sign --ks "$KEYSTORE" --ks-key-alias applebot \
  --ks-pass env:KEYSTORE_PASSWORD --key-pass env:KEYSTORE_PASSWORD \
  --out APPLE-BOT.apk aligned.apk
$APKSIGNER verify --verbose APPLE-BOT.apk

# Deliver to project root, public, and dist
cd - >/dev/null
cp "$BUILD_DIR/APPLE-BOT.apk" ./APPLE-BOT.apk
cp "$BUILD_DIR/APPLE-BOT.apk" ./public/APPLE-BOT.apk
cp "$BUILD_DIR/APPLE-BOT.apk" ./dist/APPLE-BOT.apk

echo "SUCCESS: APPLE-BOT.apk built and delivered!"
ls -lh ./APPLE-BOT.apk
