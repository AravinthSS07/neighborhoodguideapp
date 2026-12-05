package com.innovotribe.locallens

import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.innovotribe.locallens/app_check_debug"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "getDebugSecret") {
                try {
                    val secret = getOrGenerateDebugSecret()
                    result.success(secret)
                } catch (e: Exception) {
                    result.error("ERROR", e.localizedMessage, null)
                }
            } else {
                result.notImplemented()
            }
        }
    }

    private fun getOrGenerateDebugSecret(): String {
        val secretKey = "com.google.firebase.appcheck.debug.DEBUG_SECRET"

        // 1. Scan shared_prefs directory for any Firebase App Check debug preference file
        try {
            val sharedPrefsDir = File(applicationContext.applicationInfo.dataDir, "shared_prefs")
            if (sharedPrefsDir.exists() && sharedPrefsDir.isDirectory) {
                val files = sharedPrefsDir.listFiles()
                if (files != null) {
                    for (file in files) {
                        if (file.name.contains("com.google.firebase.appcheck.debug")) {
                            val prefName = file.name.substringBeforeLast(".xml")
                            val sp = applicationContext.getSharedPreferences(prefName, Context.MODE_PRIVATE)
                            val existingSecret = sp.getString(secretKey, null)
                            if (!existingSecret.isNullOrEmpty()) {
                                return existingSecret
                            }
                        }
                    }
                }
            }
        } catch (_: Exception) {}

        // 2. Pre-generate and seed into Firebase's persistenceKey store so DebugAppCheckProvider will pick it up
        try {
            val appClass = Class.forName("com.google.firebase.FirebaseApp")
            val getInstanceMethod = appClass.getMethod("getInstance")
            val app = getInstanceMethod.invoke(null)
            val getPersistenceKeyMethod = appClass.getMethod("getPersistenceKey")
            val persistenceKey = getPersistenceKeyMethod.invoke(app) as String
            val prefName = "com.google.firebase.appcheck.debug.store.$persistenceKey"
            val sp = applicationContext.getSharedPreferences(prefName, Context.MODE_PRIVATE)
            var secret = sp.getString(secretKey, null)
            if (secret.isNullOrEmpty()) {
                secret = UUID.randomUUID().toString()
                sp.edit().putString(secretKey, secret).commit()
            }
            return secret
        } catch (_: Exception) {}

        // 3. Fallback: store in dedicated app preference so tester has a deterministic UUID
        val fallbackSp = applicationContext.getSharedPreferences("locallens_appcheck_debug", Context.MODE_PRIVATE)
        var fallbackSecret = fallbackSp.getString("token", null)
        if (fallbackSecret.isNullOrEmpty()) {
            fallbackSecret = UUID.randomUUID().toString()
            fallbackSp.edit().putString("token", fallbackSecret).commit()
        }
        return fallbackSecret
    }
}
