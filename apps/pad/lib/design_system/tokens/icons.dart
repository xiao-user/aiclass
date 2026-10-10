import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

/// 图标目录：页面里的图标都从这里取，不直接写 `Icons.xxx` 或 `FLucideIcons.xxx`。
///
/// 图标来自 Lucide（统一的线性风格，没有实心版本）：选中和未选中靠颜色与底色区分，
/// 不再换图标。想换某个含义的图标，只改这里。规范见 docs/product/03-design-system.md 第 2.8 节。
abstract final class AppIcons {
  /// 学习（讲题、首页）。
  static const IconData learn = FLucideIcons.graduationCap;

  /// 错题本。
  static const IconData mistakes = FLucideIcons.bookOpen;

  /// 复习。
  static const IconData review = FLucideIcons.calendarSync;

  /// 我的。
  static const IconData me = FLucideIcons.userRound;

  /// 拍题。
  static const IconData camera = FLucideIcons.camera;

  /// 没有相机。
  static const IconData cameraOff = FLucideIcons.cameraOff;

  /// 从相册选。
  static const IconData gallery = FLucideIcons.images;

  /// 手写。
  static const IconData handwrite = FLucideIcons.penLine;

  /// 对勾。
  static const IconData check = FLucideIcons.check;

  /// 做对了、已完成。
  static const IconData success = FLucideIcons.circleCheck;

  /// 全部完成。
  static const IconData done = FLucideIcons.circleCheckBig;

  /// 全部标记。
  static const IconData doneAll = FLucideIcons.checkCheck;

  /// 提示。
  static const IconData hint = FLucideIcons.lightbulb;

  /// 需要注意。
  static const IconData alert = FLucideIcons.circleAlert;

  /// 说明。
  static const IconData info = FLucideIcons.info;

  /// 帮助。
  static const IconData help = FLucideIcons.circleHelp;

  /// 里程碑。
  static const IconData trophy = FLucideIcons.trophy;

  /// AI 生成。
  static const IconData ai = FLucideIcons.sparkles;

  /// 计时。
  static const IconData timer = FLucideIcons.timer;

  /// 编辑。
  static const IconData edit = FLucideIcons.pencil;

  /// 关闭。
  static const IconData close = FLucideIcons.x;

  /// 知识点。
  static const IconData knowledge = FLucideIcons.network;

  /// 教材目录。
  static const IconData textbook = FLucideIcons.bookText;

  /// 没有网络。
  static const IconData offline = FLucideIcons.wifiOff;

  /// 服务不可用。
  static const IconData cloudOff = FLucideIcons.cloudOff;

  /// 显示。
  static const IconData show = FLucideIcons.eye;

  /// 隐藏。
  static const IconData hide = FLucideIcons.eyeOff;

  /// 撤销。
  static const IconData undo = FLucideIcons.undo2;

  /// 重做。
  static const IconData redo = FLucideIcons.redo2;

  /// 星标。
  static const IconData star = FLucideIcons.star;

  /// 重试、重拍。
  static const IconData retry = FLucideIcons.rotateCcw;

  /// 还差一点。
  static const IconData corrective = FLucideIcons.refreshCcw;

  /// 重置。
  static const IconData reset = FLucideIcons.refreshCcw;

  /// 知识诊断。
  static const IconData diagnosis = FLucideIcons.radar;

  /// 开始。
  static const IconData play = FLucideIcons.play;

  /// 开始（带圈）。
  static const IconData playCircle = FLucideIcons.circlePlay;

  /// 识别失败。
  static const IconData recognizeFailed = FLucideIcons.scanSearch;

  /// 进入。
  static const IconData chevronRight = FLucideIcons.chevronRight;

  /// 展开。
  static const IconData expandMore = FLucideIcons.chevronDown;

  /// 收起。
  static const IconData expandLess = FLucideIcons.chevronUp;

  /// 打招呼。
  static const IconData wave = FLucideIcons.hand;

  /// 已确认。
  static const IconData verified = FLucideIcons.badgeCheck;

  /// 进步。
  static const IconData trendingUp = FLucideIcons.trendingUp;

  /// 点选。
  static const IconData tap = FLucideIcons.pointer;

  /// 停止。
  static const IconData stop = FLucideIcons.circleStop;

  /// 旋转。
  static const IconData rotate = FLucideIcons.rotateCw;

  /// 思考、错因。
  static const IconData thinking = FLucideIcons.brain;

  /// PIN。
  static const IconData pin = FLucideIcons.keyRound;

  /// 退出。
  static const IconData logout = FLucideIcons.logOut;

  /// 锁。
  static const IconData lock = FLucideIcons.lock;

  /// 收纳。
  static const IconData box = FLucideIcons.package;

  /// 补光开。
  static const IconData flashlightOn = FLucideIcons.flashlight;

  /// 补光关。
  static const IconData flashlightOff = FLucideIcons.flashlightOff;

  /// 练习。
  static const IconData practice = FLucideIcons.dumbbell;

  /// 挑战（在最稳的知识点上来一组更难的）。
  static const IconData challenge = FLucideIcons.mountain;

  /// 补前置、学习路径。
  static const IconData route = FLucideIcons.route;

  /// 巩固、正在长。
  static const IconData growth = FLucideIcons.sprout;

  /// 真正掌握（里程碑）。
  static const IconData award = FLucideIcons.award;

  /// 还没学（图谱节点的空心圈）。
  static const IconData notStarted = FLucideIcons.circleDashed;

  /// 清除筛选。
  static const IconData clearFilter = FLucideIcons.filterX;

  /// 家长。
  static const IconData family = FLucideIcons.users;

  /// 日期。
  static const IconData calendar = FLucideIcons.calendar;

  /// 扫描题目。
  static const IconData scanDocument = FLucideIcons.scanLine;

  /// 相机页的「自动扫描」开关：开着是扫描线，关着是空的取景框。
  static const IconData autoScan = FLucideIcons.scanLine;
  static const IconData autoScanOff = FLucideIcons.scan;

  /// 清空。
  static const IconData clear = FLucideIcons.trash2;

  /// 删除。
  static const IconData delete = FLucideIcons.trash2;

  /// 裁剪。
  static const IconData crop = FLucideIcons.crop;

  /// 要点。
  static const IconData bookmark = FLucideIcons.bookmark;

  /// 画面模糊。
  static const IconData blur = FLucideIcons.focus;

  /// 字号。
  static const IconData textSize = FLucideIcons.aLargeSmall;

  /// 音效。
  static const IconData sound = FLucideIcons.volume2;

  /// 触感（振动）。
  static const IconData haptics = FLucideIcons.vibrate;

  /// 休息。
  static const IconData rest = FLucideIcons.moon;

  /// 退格。
  static const IconData backspace = FLucideIcons.delete;

  /// 橡皮。
  static const IconData eraser = FLucideIcons.eraser;

  /// 日志。
  static const IconData log = FLucideIcons.fileText;

  /// 服务器 / 网关。
  static const IconData gateway = FLucideIcons.server;

  /// 题库。
  static const IconData questionBank = FLucideIcons.library;

  /// 搜索。
  static const IconData search = FLucideIcons.search;

  /// 随机挑一个。
  static const IconData shuffle = FLucideIcons.shuffle;

  /// 向上。
  static const IconData arrowUp = FLucideIcons.arrowUp;

  /// 向下。
  static const IconData arrowDown = FLucideIcons.arrowDown;

  /// 前进。
  static const IconData arrowForward = FLucideIcons.arrowRight;

  /// 返回。
  static const IconData arrowBack = FLucideIcons.arrowLeft;

  /// 设置。
  static const IconData settings = FLucideIcons.settings;

  /// 插图占位块里的小图标。
  static const IconData artPlaceholder = FLucideIcons.image;
}
