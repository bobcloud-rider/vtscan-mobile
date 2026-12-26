package com.example.vtscan_android

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * MainActivity - register semua native channel untuk VTScan Mobile V7
 *
 * 1. "app_control"     -> minimize app (FIX #4: back di tab Scan -> moveTaskToBack)
 * 2. "vtguard"         -> control VtGuardService (start/stop/status/resetKnown/checkNow)
 * 3. "vtguard_events"  -> threat JSON dari service -> Dart (via static callback threatSink)
 *
 * CATATAN: channel "vtguard" HARUS di-register di MainActivity (app process),
 * bukan di service. Service tidak bisa menerima MethodChannel call saat belum jalan.
 */
class MainActivity : FlutterActivity() {

    private val appControlChannel = "app_control"
    private val guardChannel = "vtguard"
    private val eventChannel = "vtguard_events"

    private var eventSink: EventChannel.EventSink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // ---------- 1. minimize app (FIX #4) ----------
        MethodChannel(messenger, appControlChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "minimize" -> {
                    // Move task to background: app tetap jalan (process alive,
                    // Guard service tetap aktif), hanya tidak di foreground.
                    moveTaskToBack(true)
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        }

        // ---------- 2. guard service control ----------
        MethodChannel(messenger, guardChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val roots = call.argument<ArrayList<String>>("roots")
                        ?: arrayListOf()
                    val apiKey = call.argument<String>("apiKey") ?: ""
                    val intent = Intent(this, VtGuardService::class.java).apply {
                        putStringArrayListExtra("roots", roots)
                        putExtra("apiKey", apiKey)
                    }
                    startService(intent)
                    result.success(true)
                }

                "stop" -> {
                    stopService(Intent(this, VtGuardService::class.java))
                    result.success(true)
                }

                "status" -> {
                    val svc = VtGuardService.instance
                    result.success(
                        mapOf(
                            "state" to (if (svc != null) "running" else "stopped"),
                            "knownCount" to (svc?.knownCount ?: 0),
                            "roots" to (svc?.rootsList ?: emptyList()),
                            "known" to (svc?.knownCount ?: 0),
                        )
                    )
                }

                "resetKnown" -> {
                    VtGuardService.instance?.resetKnown()
                    result.success(true)
                }

                "checkNow" -> {
                    VtGuardService.instance?.checkNow()
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }

        // ---------- 3. threat events: service -> Dart ----------
        EventChannel(messenger, eventChannel).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                    eventSink = sink
                    // service memanggil callback ini (static) untuk push threat JSON
                    VtGuardService.threatSink = { json ->
                        eventSink?.success(json)
                    }
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                    VtGuardService.threatSink = null
                }
            }
        )
    }
}
