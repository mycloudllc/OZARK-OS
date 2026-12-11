package com.ozarkmountain.ozark_remote

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors

// The ways to the radio that need Android itself, for the whole process (so
// they keep working with the app's screen closed):
//
// Wi-Fi: the radio's hotspot has no internet unless it shares LTE, so Android
// flags it "no internet" and keeps mobile data as the default network, also
// while wireless Android Auto runs over that hotspot. The app's connections to
// the radio (10.42.0.1) would then go out over mobile data and never arrive.
// The app needs no internet itself (the radio checks for updates on its own),
// so while the phone is on Wi-Fi, all of the app's traffic goes over Wi-Fi.
// Bluetooth isn't affected.
//
// Bluetooth Classic ("ozark/classic", Dart side lib/protocol/classic_transport.dart):
// an RFCOMM socket to the radio's Ozark Remote profile, found by its UUID.
// Faster than Bluetooth LE (EDR).
object RadioLink {
    private var context: Context? = null
    private var connectivity: ConnectivityManager? = null
    private var wifi: Network? = null

    // One link at a time. Connecting and writing block, so they run on their
    // own thread; reading runs on another.
    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    @Volatile private var socket: BluetoothSocket? = null
    private var events: EventChannel.EventSink? = null

    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            wifi = network
            bind(network)
        }

        override fun onLost(network: Network) {
            if (network == wifi) {
                wifi = null
                bind(null)
            }
        }
    }

    fun attach(app: Context, messenger: BinaryMessenger) {
        if (context == null) {
            context = app
            val cm = app.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            connectivity = cm
            // Any Wi-Fi, with or without internet (the radio's hotspot has none)
            val request = NetworkRequest.Builder()
                .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                .build()
            try {
                cm.registerNetworkCallback(request, callback)
            } catch (e: RuntimeException) {
                // No permission or too many callbacks: carry on with the default network
            }
        }

        MethodChannel(messenger, "ozark/classic").setMethodCallHandler { call, result ->
            when (call.method) {
                "connect" -> classicConnect(call.argument<String>("address") ?: "", call.argument<String>("uuid") ?: "", result)
                "write" -> classicWrite(call.arguments as? ByteArray, result)
                "close" -> {
                    classicClose()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "ozark/classic/events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
                events = sink
            }

            override fun onCancel(arguments: Any?) {
                events = null
            }
        })
    }

    private fun mayConnect(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            context?.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED

    @SuppressLint("MissingPermission")  // checked in mayConnect()
    private fun classicConnect(address: String, uuid: String, result: MethodChannel.Result) {
        val adapter = (context?.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter
        when {
            adapter == null -> return result.error("unavailable", "No Bluetooth on this phone", null)
            !mayConnect() -> return result.error("permission", "Bluetooth permission not granted", null)
            !adapter.isEnabled -> return result.error("off", "Bluetooth is off", null)
        }
        classicClose()
        io.execute {
            try {
                val device = adapter!!.getRemoteDevice(address)
                // A discovery in progress slows connecting down a lot
                try {
                    adapter.cancelDiscovery()
                } catch (e: SecurityException) {
                }
                val s = device.createRfcommSocketToServiceRecord(UUID.fromString(uuid))
                s.connect()
                socket = s
                startReading(s)
                main.post { result.success(true) }
            } catch (e: Exception) {
                main.post { result.error("failed", e.message ?: "Couldn't connect", null) }
            }
        }
    }

    private fun startReading(s: BluetoothSocket) {
        Thread {
            val buffer = ByteArray(16384)
            try {
                val input = s.inputStream
                while (true) {
                    val n = input.read(buffer)
                    if (n < 0) break
                    val bytes = buffer.copyOf(n)
                    main.post { events?.success(mapOf("data" to bytes)) }
                }
            } catch (e: IOException) {
                // The link went away
            }
            main.post {
                if (socket == s) socket = null
                events?.success(mapOf("closed" to true))
            }
        }.apply {
            name = "ozark-classic-read"
            isDaemon = true
            start()
        }
    }

    private fun classicWrite(bytes: ByteArray?, result: MethodChannel.Result) {
        val s = socket
        if (s == null || bytes == null) return result.error("closed", "Not connected", null)
        io.execute {
            try {
                s.outputStream.write(bytes)
                s.outputStream.flush()
                main.post { result.success(null) }
            } catch (e: IOException) {
                main.post { result.error("failed", e.message ?: "Couldn't send", null) }
            }
        }
    }

    private fun classicClose() {
        val s = socket ?: return
        socket = null
        try {
            s.close()  // the reader sees the end and reports "closed"
        } catch (e: IOException) {
        }
    }

    @Suppress("DEPRECATION")
    private fun bind(network: Network?) {
        val cm = connectivity ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            cm.bindProcessToNetwork(network)
        } else {
            ConnectivityManager.setProcessDefaultNetwork(network)
        }
    }
}
