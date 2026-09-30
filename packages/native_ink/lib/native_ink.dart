/// 原生低延迟手写画布（设计见 docs/tech/native-ink.md）。
///
/// - [NativeInkView]：嵌入原生画布（iOS PencilKit / 安卓 Jetpack Ink），背景透明
/// - [NativeInkController]：与画布通信：设置工具、同步笔迹，接收写完的一笔、橡皮位置
/// - [InkStrokeData]：一笔笔迹的数据格式
///
/// 这个包只负责"写"和"画"：笔迹数据、撤销重做、橡皮命中由使用方管理。
library;

export 'src/ink_stroke_data.dart';
export 'src/native_ink_controller.dart';
export 'src/native_ink_view.dart';
