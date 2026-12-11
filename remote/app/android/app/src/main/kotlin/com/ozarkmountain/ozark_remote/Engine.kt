package com.ozarkmountain.ozark_remote

import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

// One Flutter engine for the app's whole process, not one per screen: the
// Dart side (the link to the radio) keeps running with the app's screen
// closed, while the background service (RadioService) keeps the process
// alive, so notifications and calls still reach the radio. MainActivity
// shows this engine when it opens.
object Engine {
    private const val ID = "ozark"

    fun get(context: Context): FlutterEngine {
        FlutterEngineCache.getInstance().get(ID)?.let { return it }
        val app = context.applicationContext
        val engine = FlutterEngine(app)  // registers the plugins
        val messenger = engine.dartExecutor.binaryMessenger
        RadioLink.attach(app, messenger)
        PhoneBridge.attach(app, messenger)
        // The phone's time zone as an IANA name ("America/Chicago"), for the radio's clock
        MethodChannel(messenger, "ozark/system").setMethodCallHandler { call, result ->
            when (call.method) {
                "timezone" -> result.success(java.util.TimeZone.getDefault().id)
                else -> result.notImplemented()
            }
        }
        engine.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        FlutterEngineCache.getInstance().put(ID, engine)
        return engine
    }

    // Running already (without starting it): for the notification listener,
    // which only forwards while the app is up
    fun running(): FlutterEngine? = FlutterEngineCache.getInstance().get(ID)
}
