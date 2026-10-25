package com.aiclass.native_ink

import android.content.Context
import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Rect
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.PixelCopy
import android.view.View
import android.view.ViewGroup
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/** 注册原生手写画布（docs/tech/native-ink.md）。 */
class NativeInkPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware {
    private var channel: MethodChannel? = null
    private var activity: Activity? = null

    override fun onAttachedToActivity(binding: ActivityPluginBinding) { activity = binding.activity }
    override fun onDetachedFromActivityForConfigChanges() { activity = null }
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) { activity = binding.activity }
    override fun onDetachedFromActivity() { activity = null }

    private fun flutterView(view: View): FlutterView? {
        if (view is FlutterView) return view
        if (view is ViewGroup) for (i in 0 until view.childCount) {
            flutterView(view.getChildAt(i))?.let { return it }
        }
        return null
    }

    private fun captureWindow(result: MethodChannel.Result) {
        val current = activity
        val view = current?.window?.decorView?.let { flutterView(it) }
        if (Build.VERSION.SDK_INT < 26 || current == null || view == null || view.width == 0 || view.height == 0) {
            result.error("capture_unavailable", "Window capture unavailable", null)
            return
        }
        val point = IntArray(2)
        view.getLocationInWindow(point)
        val rect = Rect(point[0], point[1], point[0] + view.width, point[1] + view.height)
        val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
        val main = Handler(Looper.getMainLooper())
        try {
            PixelCopy.request(current.window, rect, bitmap, { status ->
                if (status != PixelCopy.SUCCESS) {
                    bitmap.recycle()
                    result.error("capture_failed", "Window capture failed", status)
                } else thread(name = "circle-capture") {
                    try {
                        val bytes = ByteArrayOutputStream().use { output ->
                            bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)
                            output.toByteArray()
                        }
                        main.post { result.success(bytes) }
                    } catch (error: Exception) {
                        main.post { result.error("capture_failed", error.message, null) }
                    } finally { bitmap.recycle() }
                }
            }, main)
        } catch (error: Exception) {
            bitmap.recycle()
            result.error("capture_failed", error.message, null)
        }
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, "native_ink").also {
            it.setMethodCallHandler(this)
        }
        binding.platformViewRegistry.registerViewFactory(
            "native_ink/view",
            NativeInkViewFactory(binding.binaryMessenger),
        )
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "canCaptureWindow" -> result.success(Build.VERSION.SDK_INT >= 26)
            "captureWindow" -> captureWindow(result)
            // Jetpack Ink 支持 API 23 及以上（App 的 minSdk 是 24）
            "isAvailable" -> result.success(true)
            else -> result.notImplemented()
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
    }
}

private class NativeInkViewFactory(
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        NativeInkPlatformView(context, viewId, messenger)
}
