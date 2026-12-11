package com.ozarkmountain.ozark_remote

import android.app.Notification
import android.os.Build
import android.os.Bundle
import android.os.Parcelable
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

// Android's Notification access for Ozark Remote (Settings > Notifications >
// Device & app notifications): the phone's notifications from the apps chosen
// in the app's Settings, on to the radio while the app is running (PhoneBridge).
// Nothing is kept or sent anywhere else.
class OzarkNotificationListener : NotificationListenerService() {

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (Engine.running() == null) return
        if (sbn.packageName == packageName || sbn.packageName !in PhoneBridge.allowedApps()) return
        val n = sbn.notification ?: return
        // Not the ones that are status rather than news: a group's summary,
        // an ongoing one (music, navigation, a download), a call (the radio
        // gets calls on their own)
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        if (n.flags and Notification.FLAG_ONGOING_EVENT != 0) return
        if (n.category == Notification.CATEGORY_CALL || n.category == Notification.CATEGORY_TRANSPORT ||
            n.category == Notification.CATEGORY_PROGRESS) return

        val extras = n.extras ?: return
        val (title, text) = words(extras)
        if (title.isBlank() && text.isBlank()) return

        PhoneBridge.notification(mapOf(
            "id" to sbn.key,
            "app" to sbn.packageName,
            "app_name" to PhoneBridge.appName(sbn.packageName),
            "title" to title.take(120),
            "text" to text.take(400),
            "time_ms" to sbn.postTime,
        ))
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        if (Engine.running() == null) return
        PhoneBridge.notificationRemoved(sbn.key)
    }

    // A chat's newest message (and who sent it, in a group), or the
    // notification's title and text
    private fun words(extras: Bundle): Pair<String, String> {
        val title = (extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE)
            ?: extras.getCharSequence(Notification.EXTRA_TITLE))?.toString() ?: ""
        val messages = messages(extras)
        if (messages.isNotEmpty()) {
            val last = messages.last()
            val text = last.getCharSequence("text")?.toString() ?: ""
            val sender = senderName(last)
            val group = extras.getCharSequence(Notification.EXTRA_CONVERSATION_TITLE) != null
            return title to (if (group && sender.isNotEmpty() && sender != title) "$sender: $text" else text)
        }
        val text = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: extras.getCharSequence(Notification.EXTRA_TEXT))?.toString() ?: ""
        return title to text
    }

    @Suppress("DEPRECATION")
    private fun messages(extras: Bundle): List<Bundle> {
        val raw: Array<Parcelable>? = extras.getParcelableArray(Notification.EXTRA_MESSAGES)
        return raw?.filterIsInstance<Bundle>() ?: emptyList()
    }

    @Suppress("DEPRECATION")
    private fun senderName(message: Bundle): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val person = message.getParcelable<android.app.Person>("sender_person")
            if (person?.name != null) return person.name.toString()
        }
        return message.getCharSequence("sender")?.toString() ?: ""
    }
}
