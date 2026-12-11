package com.ozarkmountain.ozark_remote

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
import android.provider.Settings
import android.telecom.TelecomManager
import android.telephony.TelephonyManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

// The phone's notifications and calls, for the radio ("ozark/phone"; Dart
// side lib/phone_link.dart, which sends them on as phone.notify and
// phone.call):
//   notifications: from OzarkNotificationListener, for the apps chosen in
//     the app's Settings (Android's Notification access must be on)
//   calls: the phone's call state, the caller's number and contact name, and
//     Answer / Decline / End tapped on the radio (TelecomManager)
//   heading: which way the truck is going, for the radio's compass when
//     Android Auto isn't guiding: the GPS course (the phone's own compass
//     says which way the phone faces, not the truck), while moving
//   background: RadioService, which keeps the app's process (and the link to
//     the radio) running with its screen closed
object PhoneBridge {
    private const val PREFS = "ozark_phone"
    private const val PERMISSIONS = 4201

    private var context: Context? = null
    private var channel: MethodChannel? = null
    private val main = Handler(Looper.getMainLooper())

    // For permission requests: the app's screen, while it's open
    var activity: Activity? = null
    private var pending: MethodChannel.Result? = null
    private var pendingAsk: String = ""

    // The last notification sent per key, so repeats (Android posts the same
    // one again on small changes) aren't sent again
    private val sent = HashMap<String, String>()

    private var callReceiver: BroadcastReceiver? = null
    private var lastCall = TelephonyManager.EXTRA_STATE_IDLE

    private val callPermissions: Array<String>
        get() = buildList {
            add(Manifest.permission.READ_PHONE_STATE)
            add(Manifest.permission.READ_CALL_LOG)  // the caller's number
            add(Manifest.permission.READ_CONTACTS)  // their name
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) add(Manifest.permission.ANSWER_PHONE_CALLS)
        }.toTypedArray()

    fun attach(app: Context, messenger: BinaryMessenger) {
        context = app
        val ch = MethodChannel(messenger, "ozark/phone")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(status())
                "apps" -> result.success(launchableApps())
                "setApps" -> {
                    @Suppress("UNCHECKED_CAST")
                    val apps = (call.arguments as? List<String>) ?: emptyList()
                    prefs().edit().putStringSet("apps", apps.toSet()).apply()
                    result.success(status())
                }
                "openNotificationAccess" -> {
                    openNotificationAccess()
                    result.success(null)
                }
                "setCalls" -> setCalls(call.arguments == true, result)
                "setHeading" -> setHeading(call.arguments == true, result)
                "setBackground" -> setBackground(call.argument<Boolean>("on") == true, call.argument<String>("radio") ?: "", result)
                "answer", "decline", "end" -> result.success(act(call.method))
                else -> result.notImplemented()
            }
        }
        if (prefs().getBoolean("calls", false) && callsGranted()) watchCalls(true)
        if (headingOn()) watchHeading(true)
    }

    private fun prefs() = context!!.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun allowedApps(): Set<String> = context?.let { prefs().getStringSet("apps", emptySet()) } ?: emptySet()

    private fun status(): Map<String, Any> = mapOf(
        "notificationAccess" to listenerEnabled(),
        "apps" to allowedApps().toList(),
        "calls" to (prefs().getBoolean("calls", false) && callsGranted()),
        "callsGranted" to callsGranted(),
        "heading" to headingOn(),
        "background" to RadioService.running,
        "sdk" to Build.VERSION.SDK_INT,
    )

    // ---- notifications

    private fun listenerEnabled(): Boolean {
        val ctx = context ?: return false
        val enabled = Settings.Secure.getString(ctx.contentResolver, "enabled_notification_listeners") ?: return false
        val me = ComponentName(ctx, OzarkNotificationListener::class.java)
        return enabled.split(':').any { ComponentName.unflattenFromString(it) == me }
    }

    private fun openNotificationAccess() {
        val ctx = activity ?: context ?: return
        val intent = Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS")
        if (ctx !is Activity) intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            ctx.startActivity(intent)
        } catch (e: Exception) {
            ctx.startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    // Apps with a launcher icon, for the Settings list: {package, name}
    private fun launchableApps(): List<Map<String, String>> {
        val pm = context?.packageManager ?: return emptyList()
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val me = context!!.packageName
        return pm.queryIntentActivities(intent, 0)
            .map { it.activityInfo.packageName to it.loadLabel(pm).toString() }
            .filter { it.first != me }
            .distinctBy { it.first }
            .sortedBy { it.second.lowercase() }
            .map { mapOf("package" to it.first, "name" to it.second) }
    }

    fun appName(pkg: String): String {
        val pm = context?.packageManager ?: return pkg
        return try {
            pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
        } catch (e: PackageManager.NameNotFoundException) {
            pkg
        }
    }

    // From the listener: only while the app (its engine) is running
    fun notification(n: Map<String, Any?>) {
        val key = n["id"] as? String ?: return
        val digest = "${n["title"]}\u0000${n["text"]}"
        if (sent[key] == digest) return
        sent[key] = digest
        if (sent.size > 200) sent.clear()
        main.post { channel?.invokeMethod("notification", n) }
    }

    fun notificationRemoved(key: String) {
        if (sent.remove(key) == null) return  // never sent: nothing to take back
        main.post { channel?.invokeMethod("notification_removed", mapOf("id" to key)) }
    }

    // ---- calls

    // Before Android 6, permissions come with installing
    private fun granted(p: String) =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
            context?.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    private fun callsGranted() = callPermissions.all { granted(it) }

    private fun setCalls(on: Boolean, result: MethodChannel.Result) {
        if (!on) {
            prefs().edit().putBoolean("calls", false).apply()
            watchCalls(false)
            return result.success(status())
        }
        if (callsGranted()) {
            prefs().edit().putBoolean("calls", true).apply()
            watchCalls(true)
            return result.success(status())
        }
        ask(callPermissions, "calls", result)
    }

    private fun ask(permissions: Array<String>, what: String, result: MethodChannel.Result) {
        val a = activity
        if (a == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return result.success(status())
        pending?.success(status())
        pending = result
        pendingAsk = what
        a.requestPermissions(permissions, PERMISSIONS)
    }

    // From MainActivity.onRequestPermissionsResult
    fun onPermissions(code: Int) {
        if (code != PERMISSIONS) return
        val result = pending ?: return
        pending = null
        when (pendingAsk) {
            "calls" -> if (callsGranted()) {
                prefs().edit().putBoolean("calls", true).apply()
                watchCalls(true)
            }
            "background" -> startService()
            "heading" -> if (locationGranted()) {
                prefs().edit().putBoolean("heading", true).apply()
                watchHeading(true)
            }
        }
        result.success(status())
    }

    private fun watchCalls(on: Boolean) {
        val ctx = context ?: return
        callReceiver?.let {
            try {
                ctx.unregisterReceiver(it)
            } catch (e: IllegalArgumentException) {
            }
        }
        callReceiver = null
        if (!on) return
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(c: Context, intent: Intent) {
                val state = intent.getStringExtra(TelephonyManager.EXTRA_STATE) ?: return
                @Suppress("DEPRECATION")
                val number = intent.getStringExtra(TelephonyManager.EXTRA_INCOMING_NUMBER) ?: ""
                onCallState(state, number)
            }
        }
        callReceiver = receiver
        val filter = IntentFilter(TelephonyManager.ACTION_PHONE_STATE_CHANGED)
        if (Build.VERSION.SDK_INT >= 33) ctx.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
        else ctx.registerReceiver(receiver, filter)
    }

    // Android sends each change twice (the second time with the number, when
    // the app may read the call log): the first without the number is sent,
    // the second only if it adds the number
    private var lastNumber = ""

    private fun onCallState(state: String, number: String) {
        if (state == lastCall && (number.isEmpty() || number == lastNumber)) return
        val wasRinging = lastCall == TelephonyManager.EXTRA_STATE_RINGING
        lastCall = state
        if (number.isNotEmpty()) lastNumber = number
        val call = when (state) {
            TelephonyManager.EXTRA_STATE_RINGING -> "ringing"
            TelephonyManager.EXTRA_STATE_OFFHOOK -> "active"  // answered, or a call out
            else -> "ended"
        }
        if (call == "ended") lastNumber = ""
        val shown = if (call == "ringing" || wasRinging) lastNumber else ""
        main.post {
            channel?.invokeMethod("call", mapOf("state" to call, "number" to shown, "name" to contactName(shown)))
        }
    }

    private fun contactName(number: String): String {
        val ctx = context ?: return ""
        if (number.isEmpty() || !granted(Manifest.permission.READ_CONTACTS)) return ""
        return try {
            val uri = Uri.withAppendedPath(ContactsContract.PhoneLookup.CONTENT_FILTER_URI, Uri.encode(number))
            ctx.contentResolver.query(uri, arrayOf(ContactsContract.PhoneLookup.DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) it.getString(0) ?: "" else ""
            } ?: ""
        } catch (e: Exception) {
            ""
        }
    }

    // Answer, Decline or End, tapped on the radio
    @SuppressLint("MissingPermission")  // ANSWER_PHONE_CALLS, checked
    @Suppress("DEPRECATION")  // acceptRingingCall/endCall: still the way for an app that isn't the dialer
    private fun act(action: String): Boolean {
        val ctx = context ?: return false
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || !granted(Manifest.permission.ANSWER_PHONE_CALLS)) return false
        val telecom = ctx.getSystemService(Context.TELECOM_SERVICE) as TelecomManager
        return try {
            when (action) {
                "answer" -> {
                    if (lastCall != TelephonyManager.EXTRA_STATE_RINGING) return false
                    telecom.acceptRingingCall()
                    true
                }
                else -> {
                    if (lastCall == TelephonyManager.EXTRA_STATE_IDLE) return false
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return false
                    telecom.endCall()
                }
            }
        } catch (e: SecurityException) {
            false
        }
    }

    // ---- heading

    private var locationListener: LocationListener? = null
    private var lastHeading = -1f
    private var lastHeadingAt = 0L

    fun locationGranted() = granted(Manifest.permission.ACCESS_FINE_LOCATION)

    fun headingOn() = context != null && prefs().getBoolean("heading", false) && locationGranted()

    private fun setHeading(on: Boolean, result: MethodChannel.Result) {
        if (!on) {
            prefs().edit().putBoolean("heading", false).apply()
            watchHeading(false)
            return result.success(status())
        }
        if (locationGranted()) {
            prefs().edit().putBoolean("heading", true).apply()
            watchHeading(true)
            return result.success(status())
        }
        ask(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION), "heading", result)
    }

    @SuppressLint("MissingPermission")  // checked: locationGranted()
    private fun watchHeading(on: Boolean) {
        val ctx = context ?: return
        val manager = ctx.getSystemService(Context.LOCATION_SERVICE) as LocationManager
        locationListener?.let { manager.removeUpdates(it) }
        locationListener = null
        // With Stay connected, the service needs the location type to keep
        // getting it with the app closed: start it again with that
        if (RadioService.running) startService()
        if (!on || !locationGranted()) return
        val listener = LocationListener { onLocation(it) }
        locationListener = listener
        try {
            manager.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000L, 0f, listener, Looper.getMainLooper())
        } catch (e: Exception) {
            locationListener = null
        }
    }

    // A course only means something moving: over about 5 km/h. Sent when it
    // turns 3 degrees or more, or every 20 s (the radio forgets one after 90)
    private fun onLocation(location: Location) {
        if (!location.hasBearing() || !location.hasSpeed() || location.speed < 1.4f) return
        val bearing = location.bearing
        val now = System.currentTimeMillis()
        var turned = Math.abs(bearing - lastHeading)
        if (turned > 180f) turned = 360f - turned
        if (lastHeading >= 0 && turned < 3f && now - lastHeadingAt < 20000L) return
        lastHeading = bearing
        lastHeadingAt = now
        main.post { channel?.invokeMethod("heading", mapOf("heading" to bearing.toDouble())) }
    }

    // ---- background

    private fun setBackground(on: Boolean, radio: String, result: MethodChannel.Result) {
        prefs().edit().putBoolean("background", on).putString("radio", radio).apply()
        if (!on) {
            context?.stopService(Intent(context, RadioService::class.java))
            return result.success(status())
        }
        // Android 13+: the service's notification needs permission to show
        if (Build.VERSION.SDK_INT >= 33 && !granted(Manifest.permission.POST_NOTIFICATIONS)) {
            return ask(arrayOf(Manifest.permission.POST_NOTIFICATIONS), "background", result)
        }
        startService()
        result.success(status())
    }

    fun radioName(): String = context?.let { prefs().getString("radio", "") } ?: ""

    private fun startService() {
        val ctx = context ?: return
        val intent = Intent(ctx, RadioService::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) ctx.startForegroundService(intent)
        else ctx.startService(intent)
    }
}
