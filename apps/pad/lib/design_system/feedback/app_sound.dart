enum AppSound {
  tap('tap', priority: 1),

  select('select', priority: 2),

  wrong('wrong', priority: 3),

  correct('correct', priority: 4),

  hint('hint', priority: 3),

  whoosh('whoosh', priority: 1),

  complete('complete', priority: 5),

  mastery('mastery', priority: 6);

  const AppSound(this.file, {required this.priority});

  final String file;

  final int priority;

  String get asset => 'sounds/$file.wav';
}
