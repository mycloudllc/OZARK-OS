package com.ozarkmountain.ozark_remote

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

// The radio's hotspot has no internet unless it shares LTE, so Android flags it
// "no internet" and keeps mobile data as the default network, also while wireless
// Android Auto runs over that hotspot. The app's connections to the radio
// (10.42.0.1) would then go out over mobile data and never arrive. The app needs
// no internet itself (the radio checks for updates on its own), so while the
// phone is on Wi-Fi, all of the app's traffic goes over Wi-Fi. Bluetooth isn't
// affected.
class MainActivity : FlutterActivity() {
    private var connectivity: ConnectivityManager? = null
    private var wifi: Network? = null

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

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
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

    override fun onDestroy() {
        try {
            connectivity?.unregisterNetworkCallback(callback)
        } catch (e: RuntimeException) {
        }
        bind(null)
        super.onDestroy()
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
