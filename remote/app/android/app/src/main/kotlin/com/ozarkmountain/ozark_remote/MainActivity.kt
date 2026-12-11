package com.ozarkmountain.ozark_remote

import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

// The app's screen. It shows the process's one Flutter engine (Engine.kt)
// rather than making its own, so closing the screen doesn't stop the app's
// Dart side: with Stay connected on (RadioService), the link to the radio
// carries on. The links that need Android (Wi-Fi binding, Bluetooth Classic)
// are in RadioLink.kt; notifications, calls and the background service in
// PhoneBridge.kt.
class MainActivity : FlutterActivity() {
    override fun provideFlutterEngine(context: Context): FlutterEngine = Engine.get(context)

    // The engine outlives the screen
    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onResume() {
        super.onResume()
        PhoneBridge.activity = this
    }

    override fun onPause() {
        if (PhoneBridge.activity == this) PhoneBridge.activity = null
        super.onPause()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        PhoneBridge.onPermissions(requestCode)
    }
}
