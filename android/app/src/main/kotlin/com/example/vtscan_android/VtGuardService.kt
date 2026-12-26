package com.example.vtscan_android

import android.app.*
import android.content.*
import android.content.pm.ServiceInfo
import android.os.*
import android.util.Log
import java.io.*
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.*
import java.util.concurrent.Executors
import org.json.JSONObject

/**
 * VtGuardService - Background Download Protection untuk VTScan Mobile
 *
 * Berjalan sebagai foreground service, independen dari proses UI app.
 * Memantau SEMUA storage root (internal + SD card), mendeteksi file baru via
 * FileObserver (event-driven) + safety-net poll, hash SHA-256, lookup VirusTotal,
 * dan menampilkan notifikasi ancaman.
 *
 * Komunikasi dengan Flutter (semua channel di-register di MainActivity):
 *   - MethodChannel "vtguard"      : start / stop / status / resetKnown / checkNow
 *   - EventChannel  "vtguard_events" : threat JSON ke app saat app terbuka
 *     (service -> Dart via static callback VtGuardService.threatSink)
 *
 * Mirror logic dari DownloadGuardService (Dart) di lib/main.dart.
 * Hanya pakai framework API (android.app) - tidak butuh androidx.
 */
class VtGuardService : Service() {

    companion object {
        /** Instans service saat berjalan (null jika tidak jalan) - dipakai MainActivity */
        @Volatile
        var instance: VtGuardService? = null

        /** Callback untuk push threat JSON ke Dart (diisi MainActivity via EventChannel) */
        @Volatile
        var threatSink: ((String) -> Unit)? = null
    }

    private val TAG = "VtGuardService"

    private val channelGuard = "vtscan_guard"
    private val channelThreat = "vtscan_threats"
    private val notifIdGuard = 1001

    private val executor = Executors.newSingleThreadExecutor()

    private var apiKey: String = ""
    private val roots = mutableListOf<String>()
    private val knownFiles = LinkedHashSet<String>()
    private val observers = mutableListOf<FileObserver>()
    private val inFlight = mutableSetOf<String>()
    private val debounceTimers = mutableMapOf<String, Handler>()

    private var lastCheck = 0L
    private val recentRequests = ArrayDeque<Long>()

    private var safetyPollHandler: Handler? = null
    private var knownSaveHandler: Handler? = null
    private var knownDirty = false

    // ---------- Lifecycle ----------

    override fun onCreate() {
        super.onCreate()
        Log.i(TAG, "onCreate")
        instance = this
        createChannels()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        intent?.let {
            val r = it.getStringArrayListExtra("roots")
            val k = it.getStringExtra("apiKey") ?: ""
            if (r != null && r.isNotEmpty()) {
                roots.clear()
                roots.addAll(r.filter { p -> File(p).exists() })
            }
            apiKey = k
        }
        if (roots.isEmpty()) roots.addAll(defaultRoots())

        startForegroundCompat()
        startWatching()
        return START_STICKY
    }

    override fun onDestroy() {
        Log.i(TAG, "onDestroy")
        observers.forEach { try { it.stopWatching() } catch (_: Exception) {} }
        observers.clear()
        safetyPollHandler?.removeCallbacksAndMessages(null)
        knownSaveHandler?.removeCallbacksAndMessages(null)
        if (knownDirty) saveKnown()
        executor.shutdown()
        instance = null
        // hapus notifikasi foreground (API 24+: STOP_FOREGROUND_REMOVE)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            stopForeground(true)
        }
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    // ---------- Public API (dipakai MainActivity via channel) ----------

    /** Jumlah file yang di-ignore (known) */
    val knownCount: Int get() = knownFiles.size

    /** Root storage yang dipantau */
    val rootsList: List<String> get() = roots.toList()

    /** Reset known files (file lama di-ignore lagi) */
    fun resetKnown() {
        knownFiles.clear()
        saveKnown()
        updateGuardNotification()
    }

    /** Cek file baru sekarang (dipakai channel "checkNow") */
    fun checkNow() {
        executor.execute { checkAllNewFiles() }
    }

    // ---------- Foreground notification ----------

    private fun startForegroundCompat() {
        createChannels()
        val notif = buildGuardNotification()
        // API 29+: 3-arg startForeground dengan type (wajib untuk targetSdk 34+)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                notifIdGuard, notif,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
            )
        } else {
            startForeground(notifIdGuard, notif)
        }
    }

    private fun openAppPendingIntent(): PendingIntent {
        val openIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            this, 0, openIntent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
    }

    private fun buildGuardNotification(): Notification {
        return Notification.Builder(this, channelGuard)
            .setContentTitle("VTScan Guard aktif")
            .setContentText("Melindungi penyimpanan - pantau ${roots.size} root storage")
            .setSmallIcon(R.mipmap.launcher_icon)
            .setOngoing(true)
            .setContentIntent(openAppPendingIntent())
            .build()
    }

    private fun updateGuardNotification() {
        val nm = getSystemService(NotificationManager::class.java)
        nm.notify(
            notifIdGuard,
            Notification.Builder(this, channelGuard)
                .setContentTitle("VTScan Guard aktif")
                .setContentText(
                    "Melindungi penyimpanan - ${knownFiles.size} file di-ignore, pantau ${roots.size} root"
                )
                .setSmallIcon(R.mipmap.launcher_icon)
                .setOngoing(true)
                .setContentIntent(openAppPendingIntent())
                .build()
        )
    }

    private fun createChannels() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val nm = getSystemService(NotificationManager::class.java)
        val g = NotificationChannel(
            channelGuard, "VTScan Guard", NotificationManager.IMPORTANCE_LOW
        ).apply { description = "Notifikasi layanan perlindungan download" }
        nm.createNotificationChannel(g)
        val t = NotificationChannel(
            channelThreat, "Notifikasi Ancaman", NotificationManager.IMPORTANCE_HIGH
        ).apply { description = "Notifikasi file berbahaya yang terdeteksi" }
        nm.createNotificationChannel(t)
    }

    // ---------- Watching ----------

    private fun defaultRoots(): List<String> {
        val list = mutableListOf<String>()
        val main = File("/storage/emulated/0")
        if (main.exists()) list.add(main.absolutePath)
        // kartu SD / volume storage lain
        try {
            File("/storage").listFiles()?.forEach { f ->
                if (f.isDirectory && f.absolutePath != "/storage/emulated" && f.exists()) {
                    list.add(f.absolutePath)
                }
            }
        } catch (_: Exception) {}
        return list
    }

    private fun startWatching() {
        if (observers.isNotEmpty()) return
        loadKnown()
        roots.forEach { root ->
            if (File(root).isDirectory) {
                val obs = object : FileObserver(
                    root, CREATE or MODIFY or MOVED_TO or CLOSE_WRITE
                ) {
                    override fun onEvent(event: Int, path: String?) {
                        path ?: return
                        handleFileEvent(File(root, path))
                    }
                }
                obs.startWatching()
                observers.add(obs)
            }
        }
        // safety-net: setiap 5 menit cari file baru yang belum known
        // (menangkap file di folder dalam yang tidak terdeteksi FileObserver).
        // NOTE: walkTopDown di storage besar mahal - batasi max 200 file recent per cycle.
        safetyPollHandler = Handler(Looper.getMainLooper()).also { h ->
            h.postDelayed({
                executor.execute { checkAllNewFiles() }
                safetyPollHandler?.postDelayed({
                    executor.execute { checkAllNewFiles() }
                }, 300_000)
            }, 300_000)
        }
        updateGuardNotification()
    }

    private fun handleFileEvent(file: File) {
        if (!file.isFile) return
        val path = file.absolutePath
        if (isSkipped(path)) return
        if (knownFiles.contains(path) || inFlight.contains(path)) return
        // tunggu file stabil (cek size 2x) - stabilisasi DI EXECUTOR, bukan main thread
        // (Thread.sleep di main thread -> ANR risk)
        val h = Handler(Looper.getMainLooper())
        debounceTimers[path]?.removeCallbacksAndMessages(null)
        debounceTimers[path] = h
        h.postDelayed({
            debounceTimers.remove(path)
            executor.execute {
                try {
                    val sz1 = file.length()
                    if (sz1 == 0L) {
                        knownFiles.add(path)
                        saveKnownSoon()
                        return@execute
                    }
                    Thread.sleep(800)
                    val sz2 = file.length()
                    if (sz1 != sz2) return@execute // masih ditulis
                    scanFile(file)
                } catch (_: Exception) {}
            }
        }, 800)
    }

    private fun isSkipped(path: String): Boolean {
        val lower = path.lowercase()
        if (lower.endsWith(".crdownload") || lower.endsWith(".tmp") ||
            lower.endsWith(".part") || lower.endsWith(".pending") ||
            lower.endsWith(".download")
        ) return true
        if (lower.contains("/.thumbnails/") || lower.contains("/.cache/") ||
            lower.contains("/android/data/") || lower.contains("/android/obb/")
        ) return true
        return false
    }

    private fun checkAllNewFiles() {
        lastCheck = System.currentTimeMillis()
        val now = lastCheck
        var scanned = 0
        roots.forEach { root ->
            try {
                val dir = File(root)
                if (!dir.exists()) return@forEach
                dir.walkTopDown().forEach { ent ->
                    if (scanned >= 200) return@forEach // batas per cycle
                    if (ent.isFile) {
                        val p = ent.absolutePath
                        if (isSkipped(p) || knownFiles.contains(p) || inFlight.contains(p))
                            return@forEach
                        // hanya file yang dimodifikasi dalam 10 menit terakhir
                        if (now - ent.lastModified() > 10 * 60 * 1000) return@forEach
                        knownFiles.add(p)
                        scanned++
                        executor.execute { scanFile(ent) }
                    }
                }
            } catch (_: Exception) {}
        }
        saveKnownSoon()
    }

    // ---------- Scanning ----------

    private fun scanFile(file: File) {
        val path = file.absolutePath
        try {
            inFlight.add(path)
            val sha = sha256(file)
            knownFiles.add(path)
            saveKnownSoon()

            if (apiKey.isEmpty()) return // tanpa key: tidak lookup VT, tidak notif

            if (!rateAllowed()) return

            val vt = vtLookup(sha) ?: return
            consumeQuota(1)

            val vclass = when {
                vt.malicious > 0 -> "bad"
                vt.suspicious > 0 -> "warn"
                else -> "good"
            }
            val verdict = when (vclass) {
                "bad" -> "MALICIOUS"
                "warn" -> "SUSPICIOUS"
                else -> "LIKELY CLEAN"
            }

            val event = JSONObject().apply {
                put("path", path)
                put("name", file.name)
                put("sha256", sha)
                put("size", file.length())
                put("vclass", vclass)
                put("verdict", verdict)
                put("malicious", vt.malicious)
                put("suspicious", vt.suspicious)
                put("enginesTotal", vt.enginesTotal)
                put("threatLabel", vt.threatLabel)
                put("permalink", "https://www.virustotal.com/gui/file/$sha")
                put("time", System.currentTimeMillis())
            }
            // push ke Dart via static callback (di-register MainActivity via EventChannel)
            threatSink?.invoke(event.toString())

            if (vclass == "bad" || vclass == "warn") {
                showThreatNotification(
                    file.name, verdict, vt.malicious, vt.enginesTotal, vclass
                )
            }
        } catch (e: Exception) {
            Log.w(TAG, "scanFile error: ${e.message}")
        } finally {
            inFlight.remove(path)
        }
    }

    private data class VtInfo(
        val status: String,
        val malicious: Int,
        val suspicious: Int,
        val enginesTotal: Int,
        val threatLabel: String
    )

    private fun sha256(file: File): String {
        val md = MessageDigest.getInstance("SHA-256")
        val buf = ByteArray(8 * 1024 * 1024) // 8 MiB, sama seperti Dart
        file.inputStream().use { input ->
            while (true) {
                val n = input.read(buf)
                if (n < 0) break
                md.update(buf, 0, n)
            }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }

    private fun vtLookup(sha: String): VtInfo? {
        val url = URL("https://www.virustotal.com/api/v3/files/$sha")
        val conn = (url.openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = 45_000
            readTimeout = 45_000
            setRequestProperty("x-apikey", apiKey)
            setRequestProperty("accept", "application/json")
            setRequestProperty("User-Agent", "vtscan-mobile/1.0")
        }
        try {
            val code = conn.responseCode
            if (code == 404) return VtInfo("unknown", 0, 0, 0, "")
            if (code == 401 || code != 200) return null
            val body = conn.inputStream.bufferedReader().readText()
            val data = JSONObject(body)
            val attrs =
                data.optJSONObject("data")?.optJSONObject("attributes") ?: return null
            val stats = attrs.optJSONObject("last_analysis_stats")
            val malicious = stats?.optInt("malicious", 0) ?: 0
            val suspicious = stats?.optInt("suspicious", 0) ?: 0
            val keys = listOf(
                "malicious", "suspicious", "undetected", "harmless",
                "timeout", "failure", "type-unsupported"
            )
            val total = keys.sumOf { stats?.optInt(it, 0) ?: 0 }
            val label = attrs.optJSONObject("popular_threat_classification")
                ?.optString("suggested_threat_label", "") ?: ""
            return VtInfo("found", malicious, suspicious, total, label)
        } catch (e: Exception) {
            Log.w(TAG, "vtLookup error: ${e.message}")
            return null
        } finally {
            conn.disconnect()
        }
    }

    private fun rateAllowed(): Boolean {
        val now = System.currentTimeMillis()
        while (recentRequests.isNotEmpty() && now - recentRequests.first() > 60_000) {
            recentRequests.removeFirst()
        }
        if (recentRequests.size >= 4) return false
        recentRequests.addLast(now)
        return true
    }

    // ---------- Quota (sinkron dengan QuotaTracker Dart via FlutterSharedPreferences) ----------

    private fun consumeQuota(n: Int) {
        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
            val sdf = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            sdf.timeZone = TimeZone.getTimeZone("UTC")
            val today = sdf.format(Date())
            val month = today.substring(0, 7)
            var day = prefs.getString("quota_day", "") ?: ""
            var mon = prefs.getString("quota_month", "") ?: ""
            var dayUsed = prefs.getInt("quota_day_used", 0)
            var monUsed = prefs.getInt("quota_month_used", 0)
            if (day != today) { day = today; dayUsed = 0 }
            if (mon != month) { mon = month; monUsed = 0 }
            dayUsed += n
            monUsed += n
            prefs.edit()
                .putString("quota_day", day)
                .putString("quota_month", mon)
                .putInt("quota_day_used", dayUsed)
                .putInt("quota_month_used", monUsed)
                .apply()
        } catch (_: Exception) {}
    }

    // ---------- Known files persistence (file-based, untuk semua storage) ----------

    private fun knownFile(): File = File(filesDir, "vtguard_known.txt")

    private fun loadKnown() {
        try {
            val f = knownFile()
            if (f.exists()) {
                f.bufferedReader().useLines { lines ->
                    lines.forEach { line ->
                        val p = line.trim()
                        if (p.isNotEmpty()) knownFiles.add(p)
                    }
                }
            }
        } catch (_: Exception) {}
    }

    /**
     * Simpan known files secara delayed (30s) - jangan tulis tiap event.
     * Jika tidak ada scheduler, knownFiles tidak pernah di-persist.
     */
    private fun saveKnownSoon() {
        knownDirty = true
        knownSaveHandler?.removeCallbacksAndMessages(null)
        knownSaveHandler = Handler(Looper.getMainLooper())
        knownSaveHandler?.postDelayed({
            if (knownDirty) saveKnown()
        }, 30_000)
    }

    private fun saveKnown() {
        try {
            val f = knownFile()
            val list = knownFiles.toList().takeLast(20000)
            f.bufferedWriter().use { w ->
                list.forEach { w.write(it); w.newLine() }
            }
            knownDirty = false
        } catch (_: Exception) {}
    }

    // ---------- Threat notification ----------

    private fun showThreatNotification(
        name: String, verdict: String, malicious: Int, total: Int, vclass: String
    ) {
        val title = when (vclass) {
            "bad" -> "🚨 File Berbahaya Terdeteksi!"
            "warn" -> "⚠️ File Mencurigakan!"
            else -> "❓ File Terdeteksi"
        }
        val notifId = (System.currentTimeMillis() and 0x7fffffff).toInt()
        val notif = Notification.Builder(this, channelThreat)
            .setContentTitle(title)
            .setContentText("$name • $verdict • ${malicious}/$total engine")
            .setSmallIcon(R.mipmap.launcher_icon)
            .setPriority(Notification.PRIORITY_HIGH)
            .setContentIntent(openAppPendingIntent())
            .setAutoCancel(true)
            .build()
        getSystemService(NotificationManager::class.java).notify(notifId, notif)
    }
}
