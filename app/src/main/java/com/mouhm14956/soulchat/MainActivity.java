package com.mouhm14956.soulchat;

import android.app.Activity;
import android.Manifest;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.os.Bundle;
import android.view.ViewGroup;
import android.webkit.PermissionRequest;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebChromeClient;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import java.io.IOException;
import java.net.URLConnection;

public class MainActivity extends Activity {
    private static final String ASSET_HOST = "appassets.androidplatform.net";
    private static final String ASSET_PREFIX = "/assets/";
    private static final int REQUEST_AUDIO_PERMISSION = 100;
    private PermissionRequest pendingAudioRequest;
    private WebView webView;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().setStatusBarColor(Color.rgb(14, 5, 36));
        getWindow().setNavigationBarColor(Color.rgb(29, 13, 66));

        webView = new WebView(this);
        webView.setLayoutParams(new ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT));

        WebSettings settings = webView.getSettings();
        settings.setJavaScriptEnabled(true);
        settings.setDomStorageEnabled(true);
        settings.setAllowFileAccess(false);
        settings.setAllowContentAccess(false);

        webView.setWebChromeClient(new WebChromeClient() {
            @Override
            public void onPermissionRequest(PermissionRequest request) {
                runOnUiThread(() -> {
                    if (!isLocalOrigin(request.getOrigin().getHost())
                            || !requestsAudioOnly(request)) {
                        request.deny();
                        return;
                    }
                    if (checkSelfPermission(Manifest.permission.RECORD_AUDIO)
                            == PackageManager.PERMISSION_GRANTED) {
                        request.grant(request.getResources());
                        return;
                    }
                    if (pendingAudioRequest != null) {
                        pendingAudioRequest.deny();
                    }
                    pendingAudioRequest = request;
                    requestPermissions(
                            new String[]{Manifest.permission.RECORD_AUDIO},
                            REQUEST_AUDIO_PERMISSION);
                });
            }
        });

        webView.setWebViewClient(new WebViewClient() {
            @Override
            public WebResourceResponse shouldInterceptRequest(
                    WebView view, WebResourceRequest request) {
                if (!ASSET_HOST.equals(request.getUrl().getHost())) {
                    return super.shouldInterceptRequest(view, request);
                }

                String path = request.getUrl().getPath();
                if (path == null || !path.startsWith(ASSET_PREFIX)) {
                    return null;
                }
                String assetPath = "www/" + path.substring(ASSET_PREFIX.length());
                try {
                    String mimeType = URLConnection.guessContentTypeFromName(assetPath);
                    if (mimeType == null) {
                        mimeType = "text/html";
                    }
                    return new WebResourceResponse(
                            mimeType, "UTF-8", getAssets().open(assetPath));
                } catch (IOException exception) {
                    return null;
                }
            }
        });

        setContentView(webView);
        webView.loadUrl("https://" + ASSET_HOST + ASSET_PREFIX + "index.html");
    }

    @Override
    public void onBackPressed() {
        if (webView == null) {
            super.onBackPressed();
            return;
        }
        webView.evaluateJavascript(
                "if (typeof go === 'function' && V === 'room') { go('home'); true; } else { false; }",
                result -> {
                    if (!"true".equals(result)) {
                        super.onBackPressed();
                    }
                });
    }

    private boolean isLocalOrigin(String host) {
        return ASSET_HOST.equals(host);
    }

    private boolean requestsAudioOnly(PermissionRequest request) {
        String[] resources = request.getResources();
        return resources.length == 1
                && PermissionRequest.RESOURCE_AUDIO_CAPTURE.equals(resources[0]);
    }

    @Override
    public void onRequestPermissionsResult(
            int requestCode, String[] permissions, int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        if (requestCode != REQUEST_AUDIO_PERMISSION || pendingAudioRequest == null) {
            return;
        }
        if (grantResults.length > 0
                && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
            pendingAudioRequest.grant(pendingAudioRequest.getResources());
        } else {
            pendingAudioRequest.deny();
        }
        pendingAudioRequest = null;
    }
}
