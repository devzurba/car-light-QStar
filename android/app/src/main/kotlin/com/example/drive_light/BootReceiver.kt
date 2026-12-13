package com.example.drive_light

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return

        // Flutter SharedPreferences stores values with the "flutter." prefix
        // in a file named "FlutterSharedPreferences".
        val prefs = context.getSharedPreferences(
            "FlutterSharedPreferences", Context.MODE_PRIVATE
        )
        val autoLaunch = prefs.getBoolean("flutter.auto_launch", false)

        if (autoLaunch) {
            val launchIntent = context.packageManager
                .getLaunchIntentForPackage(context.packageName)
                ?.apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
            launchIntent?.let { context.startActivity(it) }
        }
    }
}
