/// 音效清单（docs/product/05-experience-design.md 第 7 节）。文件在 `assets/sounds/`，
/// 全部是原创合成的，配方在 `tools/sounds/generate.py`。
enum AppSound {
  /// 实心主按钮、页签：50 ms 的轻响。
  tap('tap', priority: 1),

  /// 选中选项、点图谱节点：像木块轻磕。
  select('select', priority: 2),

  /// 答错：圆而低，比 [correct] 轻，不责备。
  wrong('wrong', priority: 3),

  /// 答对：木琴两个音，尾音一粒高音。
  correct('correct', priority: 4),

  /// 提示出现：铃铛。
  hint('hint', priority: 3),

  /// 翻页、一组开始。
  whoosh('whoosh', priority: 1),

  /// 一组做完：上行琶音。
  complete('complete', priority: 5),

  /// 知识点真正掌握：五声音阶闪烁上行。
  mastery('mastery', priority: 6);

  const AppSound(this.file, {required this.priority});

  /// `assets/sounds/<file>.wav`。
  final String file;

  /// 同一时刻只播一个：优先级高的盖过低的（mastery > complete > correct > wrong > select > tap）。
  final int priority;

  String get asset => 'sounds/$file.wav';
}
