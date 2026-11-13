package com.aiclass.aiclass_pad

import android.content.Context
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * 板书讲解的语音（docs/tech/explain-agent.md 第 7 节「语音」）：系统的 TextToSpeech 念中文，
 * 念到哪用 `onRangeStart`（安卓 8.0 起，看语音引擎支不支持）报给 Dart（lib/core/platform/speech_engine.dart）。
 *
 * 同一时刻只念一段（QUEUE_FLUSH）；被掐掉的那一段不再回调。引擎初始化是异步的：好之前来的请求排队，
 * 好了按顺序处理。规则（编号、语速、能不能念）在 [SpeechRules]，有单元测试。
 */
class SpeechChannel(context: Context, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, NAME)
    private val main = Handler(Looper.getMainLooper())
    private val pending = mutableListOf<() -> Unit>()

    /** 引擎初始化的结果；null 表示还没好。 */
    private var status: Int? = null

    /** 允许回调 Dart 的那一段（最近一次 speak 的编号）。 */
    private var current: Int? = null
    private lateinit var tts: TextToSpeech

    private val listener = object : UtteranceProgressListener() {
        override fun onStart(utteranceId: String?) = report("onStart", utteranceId)

        override fun onDone(utteranceId: String?) = report("onDone", utteranceId)

        @Deprecated("Deprecated in Java")
        override fun onError(utteranceId: String?) =
            report("onError", utteranceId, mapOf("message" to "error"))

        override fun onError(utteranceId: String?, errorCode: Int) =
            report("onError", utteranceId, mapOf("message" to "error $errorCode"))

        override fun onRangeStart(utteranceId: String?, start: Int, end: Int, frame: Int) =
            report("onProgress", utteranceId, mapOf("start" to start, "end" to end))

        override fun onStop(utteranceId: String?, interrupted: Boolean) {}
    }

    init {
        channel.setMethodCallHandler(this)
        tts = TextToSpeech(context.applicationContext) { code ->
            main.post {
                status = code
                if (code == SpeechRules.SUCCESS) tts.setOnUtteranceProgressListener(listener)
                val queued = pending.toList()
                pending.clear()
                queued.forEach { it() }
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "available" -> whenReady {
                result.success(SpeechRules.usable(status, languageStatus(localeOf(call))))
            }
            "speak" -> {
                val id = call.argument<Int>("id")
                val text = call.argument<String>("text")
                if (id == null || text == null) {
                    result.error("bad_args", "id and text are required", null)
                    return
                }
                val rate = call.argument<Double>("rate") ?: 1.0
                val locale = localeOf(call)
                current = id // 后来的请求先占住，排队中被新的请求顶掉的不再念
                whenReady {
                    if (current == id) speak(id, text, rate, locale)
                    result.success(null)
                }
            }
            "stop" -> {
                current = null
                if (status == SpeechRules.SUCCESS) tts.stop()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** 引擎拆掉时调用。 */
    fun dispose() {
        channel.setMethodCallHandler(null)
        pending.clear()
        current = null
        tts.stop()
        tts.shutdown()
    }

    private fun whenReady(action: () -> Unit) {
        if (status == null) pending.add(action) else action()
    }

    private fun speak(id: Int, text: String, rate: Double, locale: Locale) {
        if (status != SpeechRules.SUCCESS || !SpeechRules.languageOk(tts.setLanguage(locale))) {
            current = null
            channel.invokeMethod("onError", mapOf("id" to id, "message" to "no voice"))
            return
        }
        tts.setSpeechRate(SpeechRules.rate(rate))
        tts.speak(text, TextToSpeech.QUEUE_FLUSH, Bundle(), SpeechRules.utteranceId(id))
    }

    private fun languageStatus(locale: Locale): Int =
        if (status == SpeechRules.SUCCESS) tts.isLanguageAvailable(locale) else SpeechRules.LANG_NOT_SUPPORTED

    private fun localeOf(call: MethodCall): Locale =
        Locale.forLanguageTag(call.argument<String>("language") ?: "zh-CN")

    /** 语音引擎的回调在它自己的线程上：回到主线程，只把最近一段的事件交给 Dart。 */
    private fun report(method: String, utteranceId: String?, extra: Map<String, Any> = emptyMap()) {
        val id = SpeechRules.idOf(utteranceId) ?: return
        main.post {
            if (id != current) return@post
            if (method == "onDone" || method == "onError") current = null
            channel.invokeMethod(method, extra + ("id" to id))
        }
    }

    companion object {
        const val NAME = "aiclass/speech"
    }
}

/** [SpeechChannel] 里不碰安卓接口的规则，单独测试（SpeechRulesTest）。 */
object SpeechRules {
    /** TextToSpeech.SUCCESS / LANG_AVAILABLE / LANG_NOT_SUPPORTED 的值（照抄，测试里不用加载安卓类）。 */
    const val SUCCESS = 0
    const val LANG_AVAILABLE = 0
    const val LANG_NOT_SUPPORTED = -2

    private const val PREFIX = "explain-"

    fun utteranceId(id: Int) = "$PREFIX$id"

    /** 回调里的 utteranceId 换回 Dart 给的编号；不是我们发的就是 null。 */
    fun idOf(utteranceId: String?): Int? =
        if (utteranceId == null || !utteranceId.startsWith(PREFIX)) null
        else utteranceId.substring(PREFIX.length).toIntOrNull()

    /** Dart 的语速倍数（1 是正常）换成 TextToSpeech 的语速，夹在 0.5～2。 */
    fun rate(speed: Double): Float = speed.coerceIn(0.5, 2.0).toFloat()

    /** isLanguageAvailable / setLanguage 的返回值：能不能念（缺数据、不支持都不行）。 */
    fun languageOk(code: Int): Boolean = code >= LANG_AVAILABLE

    fun usable(initStatus: Int?, languageCode: Int): Boolean =
        initStatus == SUCCESS && languageOk(languageCode)
}
