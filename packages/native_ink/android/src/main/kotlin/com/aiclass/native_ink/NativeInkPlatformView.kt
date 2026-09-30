package com.aiclass.native_ink

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Matrix
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.ink.authoring.InProgressStrokeId
import androidx.ink.authoring.InProgressStrokesFinishedListener
import androidx.ink.authoring.InProgressStrokesView
import androidx.ink.brush.Brush
import androidx.ink.brush.InputToolType
import androidx.ink.brush.StockBrushes
import androidx.ink.rendering.android.canvas.CanvasStrokeRenderer
import androidx.ink.strokes.MutableStrokeInputBatch
import androidx.ink.strokes.Stroke
import androidx.ink.strokes.StrokeInput
import androidx.input.motionprediction.MotionEventPredictor
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.platform.PlatformView
import java.util.UUID

/**
 * Jetpack Ink 画布。笔迹数据、撤销重做、橡皮命中都由 Dart 管理，这里只负责书写和显示：
 * - 正在写的一笔：InProgressStrokesView（安卓 10 及以上前缓冲渲染）+ 运动预测
 * - 写完的一笔：移交给 [FinishedStrokesView] 自绘，生成 ID 后通过 strokeFinished 发给 Dart
 * - 橡皮：把橡皮经过的位置发给 Dart
 *
 * 与 Dart 交换的坐标是逻辑像素（物理像素 / density），与 Flutter 一致。
 */
internal class NativeInkPlatformView(
    context: Context,
    viewId: Int,
    messenger: BinaryMessenger,
) : PlatformView, InProgressStrokesFinishedListener {
    private val density = context.resources.displayMetrics.density
    private val channel = MethodChannel(messenger, "native_ink/$viewId")
    private val root = FrameLayout(context)
    private val finished = FinishedStrokesView(context)
    private val inProgress = InProgressStrokesView(context)
    private val predictor = MotionEventPredictor.newInstance(root)
    private val brushFamily = StockBrushes.pressurePen()

    /** 触摸点 → 正在写的笔画。 */
    private val active = mutableMapOf<Int, InProgressStrokeId>()

    /** 正在写的笔画里，哪些是手指（不是笔）写的。 */
    private val fingerStrokes = mutableSetOf<Int>()
    private var color = 0xFF000000.toInt()
    private var widthDp = 3f
    private var erasing = false
    private var stylusOnly = false
    private var stylusReported = false

    init {
        val fill = ViewGroup.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT,
        )
        root.addView(finished, fill)
        root.addView(inProgress, fill)
        inProgress.addFinishedStrokesListener(this)
        @SuppressLint("ClickableViewAccessibility")
        root.setOnTouchListener { view, event -> onTouch(view, event) }
        channel.setMethodCallHandler { call, result -> handle(call, result) }
    }

    override fun getView(): View = root

    override fun dispose() {
        channel.setMethodCallHandler(null)
        inProgress.removeFinishedStrokesListener(this)
    }

    private fun brush(argb: Int = color, dp: Float = widthDp): Brush =
        Brush.createWithColorIntArgb(brushFamily, argb, dp * density, 0.1f)

    // ---------------------------------------------------------------- 触摸

    private fun onTouch(view: View, event: MotionEvent): Boolean {
        val index = event.actionIndex
        val pointerId = event.getPointerId(index)
        val tool = event.getToolType(index)
        val isStylus = tool == MotionEvent.TOOL_TYPE_STYLUS || tool == MotionEvent.TOOL_TYPE_ERASER
        if (isStylus && !stylusReported) {
            stylusReported = true
            channel.invokeMethod("stylusDetected", null)
        }
        // 只用笔书写时，手指、手掌的触摸不留痕迹
        if (stylusOnly && !isStylus) return false

        if (erasing || tool == MotionEvent.TOOL_TYPE_ERASER) {
            val action = event.actionMasked
            if (action == MotionEvent.ACTION_DOWN || action == MotionEvent.ACTION_MOVE) {
                channel.invokeMethod(
                    "eraseAt",
                    mapOf("x" to event.getX(index) / density, "y" to event.getY(index) / density),
                )
            }
            return true
        }

        predictor.record(event)
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN -> {
                // 拿到未经合并的触摸事件，延迟更低
                view.requestUnbufferedDispatch(event)
                active[pointerId] = inProgress.startStroke(event, pointerId, brush())
                if (!isStylus) fingerStrokes.add(pointerId)
            }
            MotionEvent.ACTION_MOVE -> {
                val predicted = predictor.predict()
                for ((id, strokeId) in active) {
                    inProgress.addToStroke(event, id, strokeId, predicted)
                }
                predicted?.recycle()
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP -> {
                active.remove(pointerId)?.let { inProgress.finishStroke(event, pointerId, it) }
                fingerStrokes.remove(pointerId)
            }
            MotionEvent.ACTION_CANCEL -> cancelStrokes(event) { true }
        }
        return true
    }

    override fun onStrokesFinished(strokes: Map<InProgressStrokeId, Stroke>) {
        for (stroke in strokes.values) {
            val id = UUID.randomUUID().toString()
            finished.add(id, stroke)
            channel.invokeMethod("strokeFinished", mapOf("stroke" to encode(id, stroke)))
        }
        // 与 finished.add 在同一帧内移交，避免闪烁
        inProgress.removeFinishedStrokes(strokes.keys)
    }

    // ---------------------------------------------------------------- Dart → 原生

    /**
     * 取消正在写的笔画。工具切换是异步到达的：切到橡皮、开启防误触时，已经按下的那一笔
     * 不再继续，否则它会一直停在"正在写"的图层上。
     */
    private fun cancelStrokes(event: MotionEvent? = null, which: (pointerId: Int) -> Boolean) {
        val cancel = active.keys.filter(which)
        for (pointerId in cancel) {
            active.remove(pointerId)?.let { inProgress.cancelStroke(it, event) }
            fingerStrokes.remove(pointerId)
        }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "setTool" -> {
                if (call.argument<String>("tool") == "eraser") {
                    erasing = true
                    cancelStrokes { true }
                } else {
                    erasing = false
                    color = call.argument<Number>("color")?.toInt() ?: color
                    widthDp = call.argument<Number>("width")?.toFloat() ?: widthDp
                }
            }
            "setStylusOnly" -> {
                stylusOnly = call.argument<Boolean>("value") ?: false
                if (stylusOnly) cancelStrokes { it in fingerStrokes }
            }
            "setStrokes" -> finished.replace(
                call.argument<List<Map<String, Any?>>>("strokes").orEmpty().mapNotNull(::decode),
            )
            "addStroke" -> call.argument<Map<String, Any?>>("stroke")?.let(::decode)?.let {
                finished.add(it.first, it.second)
            }
            "removeStrokes" -> finished.remove(call.argument<List<String>>("ids").orEmpty())
            "clear" -> finished.replace(emptyList())
            else -> {
                result.notImplemented()
                return
            }
        }
        result.success(null)
    }

    // ---------------------------------------------------------------- 编解码

    private fun encode(id: String, stroke: Stroke): Map<String, Any> {
        val inputs = stroke.inputs
        val scratch = StrokeInput()
        val points = DoubleArray(inputs.size * 3)
        for (i in 0 until inputs.size) {
            inputs.populate(i, scratch)
            points[i * 3] = (scratch.x / density).toDouble()
            points[i * 3 + 1] = (scratch.y / density).toDouble()
            // 手指输入没有压力，按 0.5 上报（与 Flutter 版画布一致）
            points[i * 3 + 2] = if (scratch.hasPressure) scratch.pressure.toDouble() else 0.5
        }
        return mapOf("id" to id, "color" to color, "width" to widthDp.toDouble(), "points" to points)
    }

    private fun decode(map: Map<String, Any?>): Pair<String, Stroke>? {
        val id = map["id"] as? String ?: return null
        val points = map["points"] as? DoubleArray ?: return null
        val argb = (map["color"] as? Number)?.toInt() ?: color
        val dp = (map["width"] as? Number)?.toFloat() ?: widthDp
        val batch = MutableStrokeInputBatch()
        val input = StrokeInput()
        for (i in 0 until points.size / 3) {
            // 参数顺序：x, y, 时间, 工具, 笔画单位长度, 压力, 倾角, 方位角
            input.update(
                (points[i * 3] * density).toFloat(),
                (points[i * 3 + 1] * density).toFloat(),
                i * 8L,
                InputToolType.STYLUS,
                StrokeInput.NO_STROKE_UNIT_LENGTH,
                points[i * 3 + 2].toFloat(),
                StrokeInput.NO_TILT,
                StrokeInput.NO_ORIENTATION,
            )
            // 重复的点等不合法的输入会被拒绝：跳过这个点即可
            runCatching { batch.add(input) }
        }
        if (batch.size == 0) return null
        return id to Stroke(brush(argb, dp), batch)
    }
}

/** 已经写完的笔迹：按顺序自绘。 */
private class FinishedStrokesView(context: Context) : View(context) {
    private val renderer = CanvasStrokeRenderer.create()
    private val strokes = LinkedHashMap<String, Stroke>()
    private val identity = Matrix()

    fun add(id: String, stroke: Stroke) {
        strokes[id] = stroke
        invalidate()
    }

    fun replace(items: List<Pair<String, Stroke>>) {
        strokes.clear()
        for ((id, stroke) in items) strokes[id] = stroke
        invalidate()
    }

    fun remove(ids: Collection<String>) {
        for (id in ids) strokes.remove(id)
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        for (stroke in strokes.values) renderer.draw(canvas, stroke, identity)
    }
}
