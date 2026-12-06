package com.example.kharcha_lens

import android.app.Notification
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import io.flutter.plugin.common.EventChannel

/**
 * Listens for financial app push notifications (GPay, PhonePe, Paytm, CRED,
 * Amazon, BHIM) and forwards their text payload to Flutter over
 * `com.kharchalens/capture_events`.
 */
class KharchaNotificationListener : NotificationListenerService() {

    companion object {
        @Volatile
        var eventSink: EventChannel.EventSink? = null

        private val mainHandler = Handler(Looper.getMainLooper())

        private val FINANCIAL_PACKAGES = setOf(
            // Google Pay (GPay)
            "com.google.android.apps.nbu.paisa.user",
            // PhonePe
            "com.phonepe.app",
            "com.phonepe.app.business",
            // Paytm
            "net.one97.paytm",
            "com.paytm.business",
            // CRED
            "com.dreamplug.androidapp",
            // Amazon / Amazon Pay
            "in.amazon.mShop.android.shopping",
            // BHIM UPI
            "in.org.npci.upiapp",
        )
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val statusBarNotification = sbn ?: return
        val pkg = statusBarNotification.packageName ?: return
        if (pkg !in FINANCIAL_PACKAGES) return

        val extras = statusBarNotification.notification?.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim().orEmpty()
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim().orEmpty()

        val coreBody = bigText.ifEmpty { text }
        if (coreBody.isEmpty() && title.isEmpty()) return

        val body = when {
            title.isEmpty() -> coreBody
            coreBody.isEmpty() -> title
            coreBody.contains(title, ignoreCase = true) -> coreBody
            else -> "$title: $coreBody"
        }

        val payload = mapOf(
            "body" to body,
            "sender" to pkg,
            "timestampMs" to statusBarNotification.postTime,
            "source" to "notification",
            "packageName" to pkg,
        )

        mainHandler.post {
            eventSink?.success(payload)
        }
    }
}
