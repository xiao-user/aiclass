import 'dart:async';
import 'dart:io';

import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/analytics/analytics.dart';
import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/core/platform/interface_orientation.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/capture/data/frame_sampler.dart';
import 'package:aiclass_pad/features/capture/data/image_pipeline.dart';
import 'package:aiclass_pad/features/capture/data/live_document_detector.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/presentation/capture_flow_controller.dart';
import 'package:aiclass_pad/features/capture/presentation/widgets/scan_result_animation.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/app_preferences.dart';
import 'package:camera/camera.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../../design_system/design_harness.dart';
import '../../support/app_harness.dart';

/// 相机页（capture.md「方向与画面」「自动扫描」）：用假相机和假的实时找边顶替真的，
/// 从打开相机一直点到拍题讲题页，看页面自己的那部分逻辑：方向跟着界面、满屏取景、
/// 拿稳自动拍、扫描动画、不重复拍。
void main() {
  /// 默认的相机平台（第一次要用时才取：创建它要先有 binding）。
  CameraPlatform? originalPlatform;

  /// 纸在预览里的位置：整张在满屏取景里，占画面约三分之一。
  const paper = Quad(
    Offset(0.30, 0.10),
    Offset(0.70, 0.13),
    Offset(0.72, 0.90),
    Offset(0.28, 0.87),
  );

  /// 纸的上边两个角在整帧内，但落在 4:3 满屏预览裁掉的上沿里。
  const cutOff = Quad(
    Offset(0.30, 0.02),
    Offset(0.70, 0.03),
    Offset(0.72, 0.90),
    Offset(0.28, 0.87),
  );

  late Directory directory;
  late _FakeCamera camera;
  late _FakeDetector detector;
  late _FakeInterface interface;
  late _TestClock clock;
  late _Events events;
  late AppHarness h;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('camera_page_test');
    camera = _FakeCamera(directory, _photograph(paper), _frameOf(paper));
    detector = _FakeDetector()..quad = paper;
    interface = _FakeInterface()..current = DeviceOrientation.landscapeRight;
    clock = _TestClock();
    events = _Events();
  });

  tearDown(() {
    final original = originalPlatform;
    if (original != null) CameraPlatform.instance = original;
    directory.deleteSync(recursive: true);
  });

  /// 假时钟和界面时间一起走，每一步 50 毫秒；每一步之后让真的 isolate、文件读写有时间干活
  /// （[real]：等多久。等 isolate 算图的时候放长一点，免得界面的计时先到了）。
  Future<void> run(
    WidgetTester tester,
    int steps, {
    bool Function()? until,
    Duration real = const Duration(milliseconds: 25),
  }) async {
    for (var i = 0; i < steps; i++) {
      clock.time = clock.time.add(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future<void>.delayed(real));
      if (until != null && until()) return;
    }
  }

  /// 打开相机页，等相机和实时找边就绪。
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1180, 820),
    bool autoScan = true,
    ImagePipeline? pipeline,
  }) async {
    originalPlatform ??= CameraPlatform.instance;
    CameraPlatform.instance = camera;
    h = AppHarness(tester);
    await h.start(
      size: size,
      overrides: [
        if (pipeline != null) imagePipelineProvider.overrideWithValue(pipeline),
        liveDocumentDetectorProvider.overrideWithValue(detector),
        interfaceOrientationSourceProvider.overrideWithValue(interface),
        clockProvider.overrideWithValue(clock),
        analyticsProvider.overrideWithValue(events),
        initialPreferencesProvider.overrideWithValue(
          AppPreferences(autoScan: autoScan),
        ),
      ],
    );
    h.go(AppRoutes.capture);
    await run(tester, 10);
  }

  const slow = Duration(milliseconds: 80);

  bool onCamera() => h.location == AppRoutes.capture;
  bool animating() => find.byType(ScanResultAnimation).evaluate().isNotEmpty;

  const aimed = '已对准，可以拍了';
  const holding = '保持不动，马上自动扫描';
  const searching = '把整页拍进来';

  final shutter = find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == '拍照',
  );
  final autoScanButton = find.byWidgetPredicate(
    (w) => w is AppIconButton && w.tooltip == '自动扫描',
  );

  testWidgets('相机按界面方向取景：横屏就是横的；界面转了（含横屏左右翻转）相机跟着转', (tester) async {
    await open(tester);
    expect(camera.locked, [DeviceOrientation.landscapeRight]);

    // 横屏翻转 180°：屏幕尺寸没变，靠定时检查发现
    interface.current = DeviceOrientation.landscapeLeft;
    await run(tester, 14);
    expect(camera.locked.last, DeviceOrientation.landscapeLeft);

    // 转成竖屏
    interface.current = DeviceOrientation.portraitUp;
    tester.view.physicalSize = const Size(820, 1180);
    await run(tester, 14);
    expect(camera.locked.last, DeviceOrientation.portraitUp);

    // 没转就不重复锁
    final count = camera.locked.length;
    await run(tester, 20);
    expect(camera.locked.length, count);
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('读不到界面方向的平台（安卓、鸿蒙）：不锁，保持相机插件自己的做法', (tester) async {
    interface.current = null;
    await open(tester);
    await run(tester, 20);
    expect(camera.locked, isEmpty);
    expect(find.byType(CameraPreview), findsOneWidget);
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('iOS 4:3、1× 铺满屏幕，仅裁掉上下少量画面', (tester) async {
    await open(tester);
    final preview = tester.getRect(find.byType(CameraPreview));
    final screen = Offset.zero & tester.view.physicalSize;
    expect(camera.resolution, ResolutionPreset.max);
    expect(camera.zoomLevels, [1.0]);
    expect(preview.left, closeTo(screen.left, 0.5));
    expect(preview.right, closeTo(screen.right, 0.5));
    expect(preview.top, lessThan(screen.top));
    expect(preview.bottom, greaterThan(screen.bottom));
    expect(preview.height / screen.height, closeTo(1.0793, 0.002));
    expect(preview.width / preview.height, closeTo(4 / 3, 0.01));
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('竖屏 3:4 同样铺满屏幕，不留黑边', (tester) async {
    interface.current = DeviceOrientation.portraitUp;
    await open(tester, size: const Size(820, 1180));
    final preview = tester.getRect(find.byType(CameraPreview));
    final screen = Offset.zero & tester.view.physicalSize;
    expect(preview.left, lessThan(screen.left));
    expect(preview.right, greaterThan(screen.right));
    expect(preview.top, closeTo(screen.top, 0.5));
    expect(preview.bottom, closeTo(screen.bottom, 0.5));
    expect(preview.height / preview.width, closeTo(4 / 3, 0.01));
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('旧预览曾裁掉的左侧纸角，现在可见且可自动拍', (tester) async {
    detector.quad = const Quad(
      Offset(0.05, 0.10),
      Offset(0.70, 0.13),
      Offset(0.72, 0.90),
      Offset(0.04, 0.87),
    );
    await open(tester);
    expect(find.text(holding), findsOneWidget);
    await run(tester, 60, until: () => camera.pictures > 0);
    expect(camera.pictures, 1);
    await run(tester, 120, until: () => !onCamera(), real: slow);
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('整张纸拿稳 0.9 秒自动拍：播扫描动画，进拍题讲题页；纸不动不会再拍，拿走再放回来才会', (tester) async {
    await open(tester);
    expect(find.text(holding), findsOneWidget, reason: '整张纸都看得见：等拿稳');
    expect(camera.pictures, 0);

    await run(tester, 60, until: () => camera.pictures > 0);
    expect(camera.pictures, 1, reason: '拿稳以后自动拍了一张');
    await run(tester, 80, until: animating, real: slow);
    expect(find.byType(ScanResultAnimation), findsOneWidget);
    expect(find.byType(ShutterFlash), findsOneWidget);

    await run(tester, 120, until: () => !onCamera(), real: slow);
    expect(h.location, AppRoutes.solve);
    expect(events.named('capture_shot').single['source'], 'camera');
    final result = events.named('scan_result').single;
    expect(result['trigger'], 'auto');
    expect(result['played'], isTrue);
    expect(result['path'], 'frame', reason: '预览里有整张纸：动画从取景帧算，不等照片');
    expect(
      File(camera.lastPath!).existsSync(),
      isFalse,
      reason: '原始照片读出来就删掉，不留在缓存目录里',
    );

    final prepared = h.container.read(captureFlowProvider).prepared!;
    // 从拍题讲题页退回来，纸还在原处：不会又拍一次
    h.container.read(appRouterProvider).pop();
    await run(tester, 80, until: onCamera);
    expect(onCamera(), isTrue);
    await run(tester, 80);
    expect(camera.previewPaused, isFalse);
    expect(camera.resumes, 1);
    expect(camera.pictures, 1);
    expect(h.container.read(captureFlowProvider).prepared, isNull);
    await tester.runAsync(() async {
      await expectLater(
        const ImagePipeline().process(prepared, Quad.inset()),
        throwsA(isA<CancelledException>()),
      );
    });

    // 纸拿走再放回来：重新准备好，又拍一次。框要先消失（QuadTracker 还留 0.5 秒），
    // 再缺席 0.6 秒才算拿走，所以要移开 1.1 秒以上
    detector.quad = null;
    await run(tester, 30);
    detector.quad = paper;
    await run(tester, 80, until: () => camera.pictures > 1);
    expect(camera.pictures, 2);
    await run(tester, 200, until: () => !onCamera(), real: slow);
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('照片还在准备时返回：迟到的源图被释放，不在后台留下原始像素', (tester) async {
    final pipeline = _HeldPreparePipeline();
    await open(tester, autoScan: false, pipeline: pipeline);
    await tester.tap(shutter);
    await run(tester, 80, until: () => pipeline.prepared != null, real: slow);
    final prepared = pipeline.prepared;
    expect(prepared, isNotNull);
    addTearDown(prepared!.source.dispose);
    h.go(AppRoutes.home);
    await h.settle(8);
    expect(h.container.read(captureFlowProvider).stage, CaptureStage.idle);
    pipeline.release.complete();
    await run(tester, 4);
    await tester.runAsync(() async {
      await expectLater(
        const ImagePipeline().process(prepared, Quad.inset()),
        throwsA(isA<CancelledException>()),
      );
    });
    await run(tester, 4);
    expect(h.location, AppRoutes.home);
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('纸晃动：计时重来，不拍', (tester) async {
    await open(tester);
    // 每 0.3 秒挪一下，每次挪动都超过 2.5%
    for (var i = 0; i < 12; i++) {
      detector.quad = i.isEven ? paper : _shifted(paper, 0.04);
      await run(tester, 6);
    }
    expect(camera.pictures, 0);
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('动画素材超过原来的 1.5 秒门槛：自动拍后仍先播扫描，再进入识别', (tester) async {
    final pipeline = _HeldScanPipeline();
    await open(tester, pipeline: pipeline);
    await run(tester, 60, until: () => camera.pictures > 0);
    await run(tester, 36);
    expect(onCamera(), isTrue, reason: '素材晚一点准备好，不应直接跳到识别');
    expect(animating(), isFalse);
    expect(find.byType(BusyOverlay), findsNothing);
    expect(find.text('正在处理'), findsNothing);
    expect(camera.previewPaused, isTrue);
    await tester.tap(shutter, warnIfMissed: false);
    await run(tester, 2);
    expect(camera.pictures, 1, reason: '准备期间仍阻止重复拍照');
    pipeline.release.complete();
    await run(tester, 80, until: animating, real: slow);
    expect(animating(), isTrue);
    expect(onCamera(), isTrue);
    await run(tester, 120, until: () => !onCamera(), real: slow);
    final result = events.named('scan_result').single;
    expect(result['played'], isTrue);
    expect(result['skip_reason'], isNull);
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('平台不能暂停预览：没有前置 loading，仍正常播放扫描过渡', (tester) async {
    final pipeline = _HeldScanPipeline();
    camera.pauseUnsupported = true;
    await open(tester, pipeline: pipeline);
    await run(tester, 60, until: () => camera.pictures > 0);
    await run(tester, 10);
    expect(find.byType(BusyOverlay), findsNothing);
    expect(camera.previewPaused, isFalse);
    pipeline.release.complete();
    await run(tester, 80, until: animating, real: slow);
    expect(animating(), isTrue);
    await run(tester, 120, until: () => !onCamera(), real: slow);
    expect(h.location, AppRoutes.solve);
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('实际图片处理失败：恢复预览，留在相机，不留下 loading 或定格状态', (tester) async {
    final pipeline = _HeldScanPipeline()..prepareFails = true;
    await open(tester, pipeline: pipeline);
    await run(tester, 60, until: () => camera.pictures > 0);
    await run(tester, 10);
    expect(camera.previewPaused, isTrue);
    pipeline.release.complete();
    await run(tester, 80, until: animating, real: slow);
    await run(tester, 120, until: () => !camera.previewPaused, real: slow);
    expect(onCamera(), isTrue);
    expect(camera.previewPaused, isFalse);
    expect(camera.resumes, 1);
    expect(find.byType(BusyOverlay), findsNothing);
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('动画素材一直没好：4 秒后安全进入识别，并记录 timeout', (tester) async {
    final pipeline = _HeldScanPipeline();
    await open(tester, pipeline: pipeline);
    await run(tester, 60, until: () => camera.pictures > 0);
    await run(tester, 120, until: () => !onCamera());
    expect(h.location, AppRoutes.solve);
    expect(animating(), isFalse);
    final result = events.named('scan_result').single;
    expect(result['played'], isFalse);
    expect(result['skip_reason'], 'timeout');
    pipeline.release.complete();
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('纸角落在满屏裁切区域：不自动拍；手动拍后从取景帧播扫描动画', (tester) async {
    detector.quad = cutOff;
    await open(tester);
    await run(tester, 40);
    expect(find.text(searching), findsOneWidget);
    expect(camera.pictures, 0);

    await tester.tap(shutter);
    await run(tester, 80, until: animating, real: slow);
    expect(find.byType(ScanResultAnimation), findsOneWidget);
    await run(tester, 120, until: () => !onCamera(), real: slow);
    expect(camera.pictures, 1);
    expect(find.byType(ScanResultAnimation), findsNothing);
    expect(h.location, AppRoutes.solve);
    final result = events.named('scan_result').single;
    expect(result['trigger'], 'manual');
    expect(result['played'], isTrue);
    expect(result['path'], 'frame', reason: '纸角只是在屏幕上看不见，取景帧里有整张纸：不等照片');
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('预览里只标出半张纸（下边在画面外）：按快门后动画从取景帧矫正这半张纸，不是整张照片', (tester) async {
    const half = Quad(
      Offset(0.30, 0.35),
      Offset(0.70, 0.37),
      Offset(0.74, 1),
      Offset(0.26, 1),
    );
    camera = _FakeCamera(directory, _photograph(half), _frameOf(half));
    detector.quad = half;
    await open(tester, autoScan: false);
    expect(find.text(searching), findsOneWidget, reason: '纸没拍全：提示把整页拍进来');

    await tester.tap(shutter);
    await run(tester, 80, until: animating, real: slow);
    final scan = tester.widget<ScanResultAnimation>(
      find.byType(ScanResultAnimation),
    );
    // 以前预览里的纸不完整就等照片，照片上又只找四个角都拍到的纸，找不到就矫正整张照片
    expect(scan.quad.farthestFrom(half), lessThan(0.01));
    await run(tester, 120, until: () => !onCamera(), real: slow);
    expect(h.location, AppRoutes.solve);
    final result = events.named('scan_result').single;
    expect(result['path'], 'frame');
    expect(result['played'], isTrue);
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('拍过照片、记下了这台设备的焦距：从取景帧算动画时用它（取景帧没有 EXIF）', (tester) async {
    final pipeline = _HeldScanPipeline()..release.complete();
    await open(tester, autoScan: false, pipeline: pipeline);
    h.container.read(cameraFocalProvider.notifier).remember(0.7);

    await tester.tap(shutter);
    await run(tester, 80, until: animating, real: slow);
    expect(pipeline.focalRatios, [0.7]);
    await run(tester, 120, until: () => !onCamera(), real: slow);
    expect(h.location, AppRoutes.solve);
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('预览没有纸角：手动拍后从实际照片找边，仍播放扫描过渡', (tester) async {
    detector.quad = null;
    await open(tester, autoScan: false);
    await tester.tap(shutter);
    await run(tester, 80, until: animating, real: slow);
    expect(find.byType(ScanResultAnimation), findsOneWidget);
    final scan = tester.widget<ScanResultAnimation>(
      find.byType(ScanResultAnimation),
    );
    expect(scan.quad.farthestFrom(paper), lessThan(0.04));
    expect(scan.frameAspectRatio, closeTo(4 / 3, 0.01));
    await run(tester, 120, until: () => !onCamera(), real: slow);
    expect(h.location, AppRoutes.solve);
    expect(events.named('scan_result').single['played'], isTrue);
    expect(events.named('scan_result').single['path'], 'photo');
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('关掉自动扫描：整张纸对准了提示"可以拍了"，怎么等都不自动拍；按快门拍照照样播动画', (tester) async {
    await open(tester, autoScan: false);
    await run(tester, 60);
    expect(find.text(aimed), findsOneWidget);
    expect(camera.pictures, 0);

    await tester.tap(shutter);
    await run(tester, 80, until: animating, real: slow);
    expect(find.byType(ScanResultAnimation), findsOneWidget);
    await run(tester, 120, until: () => !onCamera(), real: slow);
    expect(h.location, AppRoutes.solve);
    final result = events.named('scan_result').single;
    expect(result['trigger'], 'manual');
    expect(result['played'], isTrue);
    expect(result['path'], 'frame');
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('按下快门的一瞬间矫正动画就开始：照片还没拍下来，没有 loading、没有停顿', (tester) async {
    final gate = Completer<void>();
    camera.pictureGate = gate;
    await open(tester, autoScan: false);
    await run(tester, 10);
    expect(find.text(aimed), findsOneWidget);

    await tester.tap(shutter);
    // 拍照被拦着，动画的素材直接从取景帧算：很快就开始播
    await run(tester, 60, until: animating, real: slow);
    expect(camera.pictures, 1);
    expect(gate.isCompleted, isFalse, reason: '照片还没拍下来');
    expect(animating(), isTrue, reason: '动画不等照片');
    expect(find.byType(BusyOverlay), findsNothing);
    expect(find.text('正在处理'), findsNothing);
    expect(onCamera(), isTrue);

    gate.complete();
    await run(tester, 160, until: () => !onCamera(), real: slow);
    expect(h.location, AppRoutes.solve);
    final result = events.named('scan_result').single;
    expect(result['path'], 'frame');
    expect(result['played'], isTrue);
    expect(result['skip_reason'], isNull);
    expect(result['turns'], isA<int>(), reason: '记下设备端从字判断出的转几个 90°');
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('动画已经开始、拍照失败：撤掉动画，回到相机，预览恢复，提示出错', (tester) async {
    final gate = Completer<void>();
    camera
      ..pictureGate = gate
      ..pictureFails = true;
    await open(tester, autoScan: false);
    await run(tester, 10);

    await tester.tap(shutter);
    await run(tester, 60, until: animating, real: slow);
    expect(animating(), isTrue);

    gate.complete();
    await run(tester, 60, until: () => !animating(), real: slow);
    await run(tester, 20, real: slow);
    expect(animating(), isFalse, reason: '没有照片：动画不能一路播完');
    expect(onCamera(), isTrue);
    expect(camera.previewPaused, isFalse);
    expect(find.byType(BusyOverlay), findsNothing);
    expect(events.named('scan_result'), isEmpty, reason: '没拍成，不记结果');
    expect(find.text('出了点问题，再试一次吧'), findsOneWidget);

    // 提示条走了以后能再拍一次
    await run(
      tester,
      100,
      until: () => find.text('出了点问题，再试一次吧').evaluate().isEmpty,
    );
    camera
      ..pictureGate = null
      ..pictureFails = false;
    await tester.tap(shutter);
    await run(tester, 200, until: () => !onCamera(), real: slow);
    expect(h.location, AppRoutes.solve);
    expect(events.named('scan_result').single['played'], isTrue);
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('顶部的开关：点一下关掉（记在偏好里，提示条说明），再点一下打开', (tester) async {
    await open(tester);
    expect(h.container.read(preferencesProvider).autoScan, isTrue);

    await tester.tap(autoScanButton);
    await run(tester, 2);
    expect(h.container.read(preferencesProvider).autoScan, isFalse);
    expect(find.text('自动扫描已关：对准以后按快门拍照'), findsOneWidget);
    // 过一会儿提示条换回原来的话
    await run(tester, 60);
    expect(find.text('自动扫描已关：对准以后按快门拍照'), findsNothing);
    expect(find.text(aimed), findsOneWidget);

    await tester.tap(autoScanButton);
    await run(tester, 2);
    expect(h.container.read(preferencesProvider).autoScan, isTrue);
    expect(find.text('自动扫描已开：对准整页、拿稳就会自动拍'), findsOneWidget);
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('开着"减少动态效果"：自动拍以后不播动画，也不闪，直接进拍题讲题页', (tester) async {
    disableAnimationsFor(tester);
    await open(tester);
    await run(tester, 120, until: () => !onCamera(), real: slow);
    expect(camera.pictures, 1);
    expect(find.byType(ScanResultAnimation), findsNothing);
    expect(h.location, AppRoutes.solve);
    expect(events.named('scan_result').single['played'], isFalse);
    expect(events.named('scan_result').single['skip_reason'], 'reduced_motion');
    await h.finish();
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}

/// 把纸挪一点。
Quad _shifted(Quad q, double dx) => Quad(
  q.topLeft + Offset(dx, 0),
  q.topRight + Offset(dx, 0),
  q.bottomRight + Offset(dx, 0),
  q.bottomLeft + Offset(dx, 0),
);

/// 一张 4:3 的照片：深色桌面上斜放着一张纸，纸上有几行字。
Uint8List _photograph(Quad paper) => img.encodeJpg(_scene(paper));

/// 预览帧（iOS 的 32BGRA）：和拍下来的照片是同一个画面。
CameraImageData _frameOf(Quad paper) {
  final scene = _scene(paper);
  final bytes = Uint8List(scene.width * scene.height * 4);
  for (final p in scene) {
    final o = (p.y * scene.width + p.x) * 4;
    bytes[o] = p.b.toInt();
    bytes[o + 1] = p.g.toInt();
    bytes[o + 2] = p.r.toInt();
    bytes[o + 3] = 255;
  }
  return CameraImageData(
    format: const CameraImageFormat(ImageFormatGroup.bgra8888, raw: 1111970369),
    width: scene.width,
    height: scene.height,
    planes: [
      CameraImagePlane(
        bytes: bytes,
        bytesPerRow: scene.width * 4,
        bytesPerPixel: 4,
        width: scene.width,
        height: scene.height,
      ),
    ],
  );
}

img.Image _scene(Quad paper) {
  const width = 640, height = 480;
  final photo = img.Image(width: width, height: height)
    ..clear(img.ColorRgb8(50, 55, 60));
  final c = [
    for (final p in paper.corners) Offset(p.dx * width, p.dy * height),
  ];
  img.fillPolygon(
    photo,
    vertices: [for (final p in c) img.Point(p.dx, p.dy)],
    color: img.ColorRgb8(215, 212, 205),
  );
  Offset lerp(Offset a, Offset b, double t) => a + (b - a) * t;
  for (var row = 1; row <= 8; row++) {
    final v = 0.1 + 0.1 * row;
    final left = lerp(c[0], c[3], v);
    final right = lerp(c[1], c[2], v);
    final from = lerp(left, right, 0.15);
    final to = lerp(left, right, 0.85);
    img.drawLine(
      photo,
      x1: from.dx.round(),
      y1: from.dy.round(),
      x2: to.dx.round(),
      y2: to.dy.round(),
      color: img.ColorRgb8(35, 35, 40),
      thickness: 2,
    );
  }
  return photo;
}

class _TestClock extends Clock {
  DateTime time = DateTime(2026, 10, 11, 10);

  @override
  DateTime now() => time;
}

class _Events implements Analytics {
  final all = <(String, Map<String, Object?>)>[];

  @override
  void track(String event, [Map<String, Object?> properties = const {}]) =>
      all.add((event, properties));

  List<Map<String, Object?>> named(String event) => [
    for (final (name, properties) in all)
      if (name == event) properties,
  ];
}

class _FakeInterface implements InterfaceOrientationSource {
  DeviceOrientation? current;

  @override
  Future<DeviceOrientation?> read() async => current;
}

/// 不去找边，直接说纸在哪（[quad] 为 null 表示这一帧没有纸）。
class _FakeDetector extends LiveDocumentDetector {
  Quad? quad;

  @override
  Future<LiveDetection?> detect(
    CameraFrame frame, {
    required int quarterTurns,
  }) async => LiveDetection(quad, aspectRatio: 4 / 3);
}

/// 假相机：不碰硬件，记下页面对它做了什么。预览 4032×3024，预览帧是一小块 BGRA，
/// 拍照给出一张 4:3 的照片（写在临时目录里，和真的相机插件一样）。
class _FakeCamera extends CameraPlatform {
  _FakeCamera(this.directory, this.photo, this.frame);

  final Directory directory;
  final Uint8List photo;

  /// 实时找边取到的预览帧。
  final CameraImageData frame;

  /// 不为 null 时，拍照要等它：测试"按下的一瞬间动画就开始，照片还没拍下来"。
  Completer<void>? pictureGate;

  /// 拍照失败。
  bool pictureFails = false;

  /// 页面让相机锁定过的方向，按先后。
  final locked = <DeviceOrientation>[];
  var pictures = 0;
  bool previewPaused = false;
  bool pauseUnsupported = false;
  var resumes = 0;
  ResolutionPreset? resolution;
  final zoomLevels = <double>[];

  /// 最近一张照片写在哪。
  String? lastPath;
  final _initialized = StreamController<CameraInitializedEvent>.broadcast();
  final _errors = StreamController<CameraErrorEvent>.broadcast();

  @override
  Future<List<CameraDescription>> availableCameras() async => const [
    CameraDescription(
      name: 'back',
      lensDirection: CameraLensDirection.back,
      sensorOrientation: 90,
    ),
  ];

  @override
  Future<int> createCameraWithSettings(
    CameraDescription camera,
    MediaSettings mediaSettings,
  ) async {
    resolution = mediaSettings.resolutionPreset;
    return 1;
  }

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) async {
    _initialized.add(
      CameraInitializedEvent(
        cameraId,
        4032,
        3024,
        ExposureMode.auto,
        false,
        FocusMode.auto,
        false,
      ),
    );
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      _initialized.stream;

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) => _errors.stream;

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream.empty();

  @override
  Widget buildPreview(int cameraId) =>
      const ColoredBox(color: Color(0xFF202830), child: SizedBox.expand());

  @override
  Future<void> lockCaptureOrientation(
    int cameraId,
    DeviceOrientation orientation,
  ) async => locked.add(orientation);

  @override
  Future<void> pausePreview(int cameraId) async {
    if (pauseUnsupported) throw UnimplementedError('pausePreview');
    previewPaused = true;
  }

  @override
  Future<void> resumePreview(int cameraId) async {
    previewPaused = false;
    resumes++;
  }

  @override
  Future<XFile> takePicture(int cameraId) async {
    pictures++;
    await pictureGate?.future;
    if (pictureFails) {
      // 和真的相机平台一样抛 PlatformException，由 CameraController 转成 CameraException
      throw PlatformException(
        code: 'captureFailed',
        message: 'test: takePicture failed',
      );
    }
    final file = File('${directory.path}/shot_$pictures.jpg');
    await file.writeAsBytes(photo);
    lastPath = file.path;
    return XFile(file.path);
  }

  @override
  bool supportsImageStreaming() => true;

  /// 一订阅就来一帧（页面一次只取一帧，取到就停）。
  @override
  Stream<CameraImageData> onStreamedFrameAvailable(
    int cameraId, {
    CameraImageStreamOptions? options,
  }) {
    late StreamController<CameraImageData> controller;
    controller = StreamController<CameraImageData>(
      onListen: () => scheduleMicrotask(() {
        if (controller.isClosed) return;
        controller.add(frame);
      }),
    );
    return controller.stream;
  }

  @override
  Future<void> setZoomLevel(int cameraId, double zoom) async =>
      zoomLevels.add(zoom);

  @override
  Future<void> setFlashMode(int cameraId, FlashMode mode) async {}

  @override
  Future<void> dispose(int cameraId) async {}
}

class _HeldPreparePipeline extends ImagePipeline {
  final release = Completer<void>();
  PreparedImage? prepared;

  @override
  Future<PreparedImage> prepare(
    Uint8List raw, {
    bool detectDocument = false,
  }) async {
    final result = await super.prepare(raw, detectDocument: detectDocument);
    prepared = result;
    await release.future;
    return result;
  }
}

/// 控制动画素材的到达时间，实际识别处理仍使用真实图片管线。
class _HeldScanPipeline extends ImagePipeline {
  final release = Completer<void>();
  bool prepareFails = false;

  @override
  Future<PreparedImage> prepare(Uint8List raw, {bool detectDocument = false}) {
    if (prepareFails) throw const UnknownException('test prepare failure');
    return super.prepare(raw, detectDocument: detectDocument);
  }

  @override
  Future<ScanPreview?> scanPreview(
    Uint8List raw,
    LiveDocument? document, {
    bool detectFallback = false,
  }) async {
    final preview = await super.scanPreview(
      raw,
      document,
      detectFallback: detectFallback,
    );
    await release.future;
    return preview;
  }

  /// 从取景帧算动画时传进来的焦距（焦距 ÷ 画面长边），按先后。
  final focalRatios = <double?>[];

  @override
  Future<ScanPreview?> scanPreviewFromFrame(
    CameraFrame frame,
    Quad quad, {
    required int quarterTurns,
    double? focalRatio,
  }) async {
    focalRatios.add(focalRatio);
    final preview = await super.scanPreviewFromFrame(
      frame,
      quad,
      quarterTurns: quarterTurns,
      focalRatio: focalRatio,
    );
    await release.future;
    return preview;
  }
}
