package com.soulchat.app;

import android.app.Activity;
import android.os.Bundle;
import android.webkit.WebView;
import android.content.Intent;
import android.webkit.JavascriptInterface;
import android.webkit.WebViewClient;

public class MainActivity extends Activity {
  private WebView w;

  @Override protected void onCreate(Bundle b) {
    super.onCreate(b);
    w = new WebView(this);
    w.getSettings().setJavaScriptEnabled(true);
    w.getSettings().setDomStorageEnabled(true);
    w.setBackgroundColor(0xFF0E0524);
    w.addJavascriptInterface(new AuthRedirectBridge(), "AndroidAuth");
    w.setWebViewClient(new WebViewClient() {
      @Override public void onPageFinished(WebView view, String url) {
        view.loadUrl("javascript:if(window.handleAndroidAuthRedirect)handleAndroidAuthRedirect()");
      }
    });
    setContentView(w);
    w.loadUrl("file:///android_asset/index.html");
  }

  @Override protected void onNewIntent(Intent intent) {
    super.onNewIntent(intent);
    setIntent(intent);
    if (w != null) w.loadUrl("javascript:if(window.handleAndroidAuthRedirect)handleAndroidAuthRedirect()");
  }

  private class AuthRedirectBridge {
    @JavascriptInterface
    public String getAuthRedirectUrl() {
      Intent intent = getIntent();
      if (intent == null || intent.getData() == null) return "";
      return intent.getData().toString();
    }
  }
}
