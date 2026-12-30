package com.example.tvremote

import android.content.Context
import android.hardware.ConsumerIrManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        val ir = getSystemService(Context.CONSUMER_IR_SERVICE) as? ConsumerIrManager
        MethodChannel(engine.dartExecutor.binaryMessenger, "ir").setMethodCallHandler { call, result ->
            when (call.method) {
                "has" -> result.success(ir?.hasIrEmitter() == true)
                "send" -> try {
                    ir!!.transmit(call.argument<Int>("freq")!!, call.argument<List<Int>>("pattern")!!.toIntArray())
                    result.success(null)
                } catch (e: Exception) { result.error("ir", e.message, null) }
                else -> result.notImplemented()
            }
        }
    }
}
