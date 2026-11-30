package com.example.frontend

import android.content.Intent
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // 알림 설정(SETTINGS-06): 앱 알림 권한 확인과 기기의 앱 알림 설정 화면 열기
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cardroute/notifications")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "areEnabled" ->
                        result.success(NotificationManagerCompat.from(this).areNotificationsEnabled())
                    "openSettings" -> {
                        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        startActivity(intent)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
