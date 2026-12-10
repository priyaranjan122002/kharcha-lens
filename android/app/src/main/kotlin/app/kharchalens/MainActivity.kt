package app.kharchalens

import android.Manifest
import android.app.KeyguardManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
import android.provider.Settings
import android.provider.Telephony
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {

    companion object {
        private const val CAPTURE_CHANNEL = "com.kharchalens/capture"
        private const val CAPTURE_EVENTS_CHANNEL = "com.kharchalens/capture_events"
        private const val BIOMETRICS_CHANNEL = "com.kharchalens/biometrics"

        private const val REQ_SMS_PERMISSION = 4101
        private const val REQ_CONTACTS_PERMISSION = 4102
        private const val MAX_SMS_BACKLOG = 10000
    }

    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    private var pendingSmsPermissionResult: MethodChannel.Result? = null
    private var pendingContactsPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CAPTURE_EVENTS_CHANNEL
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                KharchaNotificationListener.eventSink = events
            }

            override fun onCancel(arguments: Any?) {
                KharchaNotificationListener.eventSink = null
            }
        })

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CAPTURE_CHANNEL
        ).setMethodCallHandler { call, result ->
            handleCaptureCall(call, result)
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BIOMETRICS_CHANNEL
        ).setMethodCallHandler { call, result ->
            handleBiometricsCall(call, result)
        }
    }

    private fun handleCaptureCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isNotificationAccessEnabled" -> {
                result.success(isNotificationAccessEnabled())
            }

            "openNotificationAccessSettings" -> {
                try {
                    val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(intent)
                    result.success(true)
                } catch (_: Exception) {
                    result.success(false)
                }
            }

            "openExternalUrl" -> {
                val url = call.argument<String>("url")?.trim().orEmpty()
                val valid = url.startsWith("https://") || url.startsWith("http://")
                if (!valid) {
                    result.success(false)
                    return
                }
                try {
                    val intent = Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url)).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(intent)
                    result.success(true)
                } catch (_: Exception) {
                    result.success(false)
                }
            }

            "hasSmsPermission" -> {
                result.success(hasSmsPermission())
            }

            "requestSmsPermission" -> {
                if (hasSmsPermission()) {
                    result.success(true)
                } else {
                    pendingSmsPermissionResult?.success(false)
                    pendingSmsPermissionResult = result
                    ActivityCompat.requestPermissions(
                        this,
                        arrayOf(
                            Manifest.permission.READ_SMS,
                            Manifest.permission.RECEIVE_SMS,
                        ),
                        REQ_SMS_PERMISSION
                    )
                }
            }

            "hasContactsPermission" -> {
                result.success(hasContactsPermission())
            }

            "requestContactsPermission" -> {
                if (hasContactsPermission()) {
                    result.success(true)
                } else {
                    pendingContactsPermissionResult?.success(false)
                    pendingContactsPermissionResult = result
                    ActivityCompat.requestPermissions(
                        this,
                        arrayOf(Manifest.permission.READ_CONTACTS),
                        REQ_CONTACTS_PERMISSION
                    )
                }
            }

            "readSmsBacklog" -> {
                val sinceMs = call.argument<Number>("sinceMs")?.toLong()
                if (!hasSmsPermission()) {
                    result.success(emptyList<Map<String, Any>>())
                    return
                }
                ioExecutor.execute {
                    val messages = querySmsInbox(sinceMs)
                    mainHandler.post { result.success(messages) }
                }
            }

            "resolveContact" -> {
                val phone = call.argument<String>("phone")?.trim().orEmpty()
                if (phone.isEmpty() || !hasContactsPermission()) {
                    result.success(null)
                    return
                }
                ioExecutor.execute {
                    val name = lookupContactName(phone)
                    mainHandler.post { result.success(name) }
                }
            }

            else -> result.notImplemented()
        }
    }

    private fun handleBiometricsCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isBiometricAvailable" -> {
                result.success(isBiometricOrDeviceSecureAvailable())
            }

            "authenticate" -> {
                val reason = call.argument<String>("reason")
                    ?: "Verify your identity to access KharchaLens"
                authenticateWithBiometrics(reason, result)
            }

            else -> result.notImplemented()
        }
    }

    private fun isNotificationAccessEnabled(): Boolean {
        val enabledListeners = Settings.Secure.getString(
            contentResolver,
            "enabled_notification_listeners"
        ) ?: return false
        val expectedComponent = ComponentName(
            this,
            KharchaNotificationListener::class.java
        ).flattenToString()
        return enabledListeners.split(":").any {
            it.equals(expectedComponent, ignoreCase = true)
        }
    }

    private fun hasSmsPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.READ_SMS
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun hasContactsPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.READ_CONTACTS
        ) == PackageManager.PERMISSION_GRANTED
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        when (requestCode) {
            REQ_SMS_PERMISSION -> {
                pendingSmsPermissionResult?.success(granted)
                pendingSmsPermissionResult = null
            }

            REQ_CONTACTS_PERMISSION -> {
                pendingContactsPermissionResult?.success(granted)
                pendingContactsPermissionResult = null
            }
        }
    }

    private fun querySmsInbox(sinceMs: Long?): List<Map<String, Any>> {
        val results = mutableListOf<Map<String, Any>>()
        val projection = arrayOf(
            Telephony.Sms.ADDRESS,
            Telephony.Sms.BODY,
            Telephony.Sms.DATE,
        )
        val selection = if (sinceMs != null) "${Telephony.Sms.DATE} >= ?" else null
        val selectionArgs = if (sinceMs != null) arrayOf(sinceMs.toString()) else null

        try {
            contentResolver.query(
                Telephony.Sms.Inbox.CONTENT_URI,
                projection,
                selection,
                selectionArgs,
                "${Telephony.Sms.DATE} DESC"
            )?.use { cursor ->
                val addressIdx = cursor.getColumnIndex(Telephony.Sms.ADDRESS)
                val bodyIdx = cursor.getColumnIndex(Telephony.Sms.BODY)
                val dateIdx = cursor.getColumnIndex(Telephony.Sms.DATE)

                while (cursor.moveToNext() && results.size < MAX_SMS_BACKLOG) {
                    val sender = if (addressIdx >= 0) cursor.getString(addressIdx).orEmpty() else ""
                    val body = if (bodyIdx >= 0) cursor.getString(bodyIdx).orEmpty() else ""
                    val timestampMs = if (dateIdx >= 0) cursor.getLong(dateIdx) else 0L

                    if (body.isNotBlank()) {
                        results.add(
                            mapOf(
                                "body" to body,
                                "sender" to sender,
                                "timestampMs" to timestampMs,
                                "source" to "sms",
                            )
                        )
                    }
                }
            }
        } catch (_: Exception) {
            return emptyList()
        }
        return results
    }

    private fun lookupContactName(rawPhone: String): String? {
        val targetDigits = normalizeLast10(rawPhone) ?: return null
        val projection = arrayOf(
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
            ContactsContract.CommonDataKinds.Phone.NUMBER,
        )

        try {
            contentResolver.query(
                ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
                projection,
                null,
                null,
                null
            )?.use { cursor ->
                val nameIdx = cursor.getColumnIndex(
                    ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME
                )
                val numberIdx = cursor.getColumnIndex(
                    ContactsContract.CommonDataKinds.Phone.NUMBER
                )
                while (cursor.moveToNext()) {
                    val number = if (numberIdx >= 0) cursor.getString(numberIdx).orEmpty() else ""
                    val candidateDigits = normalizeLast10(number)
                    if (candidateDigits == targetDigits) {
                        val name = if (nameIdx >= 0) cursor.getString(nameIdx)?.trim() else null
                        if (!name.isNullOrEmpty()) {
                            return name
                        }
                    }
                }
            }
        } catch (_: Exception) {
            return null
        }
        return null
    }

    private fun normalizeLast10(raw: String): String? {
        val digits = raw.filter { it.isDigit() }
        if (digits.length < 10) return null
        return digits.takeLast(10)
    }

    private fun isBiometricOrDeviceSecureAvailable(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val biometricManager = getSystemService(BiometricManager::class.java)
            if (biometricManager != null) {
                val status = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    biometricManager.canAuthenticate(
                        BiometricManager.Authenticators.BIOMETRIC_STRONG or
                            BiometricManager.Authenticators.DEVICE_CREDENTIAL
                    )
                } else {
                    @Suppress("DEPRECATION")
                    biometricManager.canAuthenticate()
                }
                if (status == BiometricManager.BIOMETRIC_SUCCESS) {
                    return true
                }
            }
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val keyguardManager = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            return keyguardManager?.isDeviceSecure == true
        }
        return false
    }

    private fun authenticateWithBiometrics(reason: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                val builder = BiometricPrompt.Builder(this)
                    .setTitle("KharchaLens")
                    .setSubtitle(reason)

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    builder.setAllowedAuthenticators(
                        BiometricManager.Authenticators.BIOMETRIC_STRONG or
                            BiometricManager.Authenticators.DEVICE_CREDENTIAL
                    )
                } else {
                    builder.setNegativeButton("Cancel", mainExecutor) { _, _ ->
                        result.success(false)
                    }
                }

                val prompt = builder.build()
                val cancellationSignal = CancellationSignal()
                prompt.authenticate(
                    cancellationSignal,
                    mainExecutor,
                    object : BiometricPrompt.AuthenticationCallback() {
                        override fun onAuthenticationSucceeded(
                            authResult: BiometricPrompt.AuthenticationResult?,
                        ) {
                            result.success(true)
                        }

                        override fun onAuthenticationError(
                            errorCode: Int,
                            errString: CharSequence?,
                        ) {
                            result.success(false)
                        }
                    }
                )
                return
            } catch (_: Exception) {
                // Fall back to Dart App PIN gate instead of bypassing authentication.
            }
        }

        result.success(false)
    }
}
