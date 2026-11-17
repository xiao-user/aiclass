import '../../../../shared/domain/enums.dart';

/// 模拟练习题库里的一道题。题目是原创的小题，只用于没有网关时演示和测试，
/// 不是正式题库（正式题库在网关里，见 docs/tech/question-bank.md）。
class MockEntry {
  const MockEntry({
    required this.id,
    required this.kp,
    required this.difficulty,
    required this.type,
    required this.stem,
    required this.answer,
    required this.solution,
    this.options = const [],
    this.skill,
    this.uses = const [],
    this.origin = ProblemOrigin.bank,
    this.subject = Subject.math,
    this.grade,
    this.targets = const [],
  });

  final String id;
  final String kp;
  final int difficulty;
  final ProblemType type;
  final String stem;

  /// 选择题是选项的 key（`a`～`d`），填空题是数。
  final String answer;
  final String solution;

  /// 选项文字，按 a、b、c、d 的顺序。
  final List<String> options;

  /// 主要考的细分知识点（技能表里的 id，必须在 [kp] 这一章下面）。
  final String? skill;

  /// 解答里用到的细分知识点。
  final List<String> uses;

  /// 题池里 AI 出的题（[mockGeneratedItems]）是 ai。
  final ProblemOrigin origin;

  /// 数学之外的科目是模拟服务按需出的题（`MockPracticeRepository.generate`）。
  final Subject subject;

  /// 按需出的题所属的年级（数学的题查 [mockBankGrades]）。
  final Grade? grade;

  /// 照着哪些错题出的（别的科目，和网关题池记录的 `targets` 一样）：跟着错题推时排在前面。
  final List<String> targets;
}

/// 模拟题库覆盖的知识点和所属年级（只列出有题的）。
const mockBankGrades = <String, Grade>{
  'm7a-rational': Grade.grade7,
  'm7a-rational-ops': Grade.grade7,
  'm7a-algebraic-expr': Grade.grade7,
  'm7a-linear-eq': Grade.grade7,
  'm7a-linear-eq-app': Grade.grade7,
  'm8a-triangle': Grade.grade8,
  'm8b-pythagorean': Grade.grade8,
  'm9a-quadratic-eq': Grade.grade9,
  'm9a-circle': Grade.grade9,
  'm9a-probability': Grade.grade9,
};

const mockBank = <MockEntry>[
  MockEntry(
    id: 'mock-rat-1',
    kp: 'm7a-rational',
    skill: 'm7a-rational.compare-rational',
    difficulty: 1,
    type: ProblemType.choice,
    stem: r'下列各数中，最小的数是（　）',
    options: [r'$-3$', r'$0$', r'$2$', r'$-\frac{1}{2}$'],
    answer: 'a',
    solution: r'负数比 0 和正数都小；两个负数，绝对值大的反而小。$|-3|>|-\frac{1}{2}|$，所以 $-3$ 最小。',
  ),
  MockEntry(
    id: 'mock-rat-2',
    kp: 'm7a-rational',
    skill: 'm7a-rational.opposite-number',
    uses: ['m7a-rational.absolute-value'],
    difficulty: 2,
    type: ProblemType.choice,
    stem: r'$|-5|$ 的相反数是（　）',
    options: [r'$5$', r'$-5$', r'$\frac{1}{5}$', r'$-\frac{1}{5}$'],
    answer: 'b',
    solution: r'$|-5|=5$，$5$ 的相反数是 $-5$。',
  ),
  MockEntry(
    id: 'mock-rat-3',
    kp: 'm7a-rational',
    skill: 'm7a-rational.absolute-value',
    difficulty: 1,
    type: ProblemType.fill,
    stem: r'计算 $|-8|+|3|$ 的结果是 ____。',
    answer: '11',
    solution: r'$|-8|=8$，$|3|=3$，$8+3=11$。',
  ),
  MockEntry(
    id: 'mock-ops-1',
    kp: 'm7a-rational-ops',
    skill: 'm7a-rational-ops.power',
    difficulty: 1,
    type: ProblemType.choice,
    stem: r'计算 $(-2)^3$ 的结果是（　）',
    options: [r'$-6$', r'$6$', r'$-8$', r'$8$'],
    answer: 'c',
    solution: r'$(-2)^3=(-2)\times(-2)\times(-2)=-8$。',
  ),
  MockEntry(
    id: 'mock-ops-2',
    kp: 'm7a-rational-ops',
    skill: 'm7a-rational-ops.mixed-ops',
    uses: [
      'm7a-rational-ops.multiply-rational',
      'm7a-rational-ops.add-rational',
    ],
    difficulty: 2,
    type: ProblemType.fill,
    stem: r'计算 $-3+5\times(-2)$ 的结果是 ____。',
    answer: '-13',
    solution: r'先算乘法：$5\times(-2)=-10$，再算加法：$-3+(-10)=-13$。',
  ),
  MockEntry(
    id: 'mock-ops-3',
    kp: 'm7a-rational-ops',
    skill: 'm7a-rational-ops.mixed-ops',
    uses: ['m7a-rational-ops.power', 'm7a-rational-ops.multiply-rational'],
    difficulty: 3,
    type: ProblemType.choice,
    stem: r'已知 $a=-2$，$b=3$，则 $a^2-ab$ 的值是（　）',
    options: [r'$-2$', r'$10$', r'$2$', r'$-10$'],
    answer: 'b',
    solution: r'$a^2=4$，$ab=-6$，所以 $a^2-ab=4-(-6)=10$。',
  ),
  MockEntry(
    id: 'mock-alg-1',
    kp: 'm7a-algebraic-expr',
    skill: 'm7a-algebraic-expr.combine-like-terms',
    difficulty: 1,
    type: ProblemType.choice,
    stem: r'化简 $3a+2a$ 的结果是（　）',
    options: [r'$5a$', r'$5a^2$', r'$6a$', r'$a$'],
    answer: 'a',
    solution: r'同类项合并，系数相加：$3+2=5$，字母部分不变，得 $5a$。',
  ),
  MockEntry(
    id: 'mock-alg-2',
    kp: 'm7a-algebraic-expr',
    skill: 'm7a-algebraic-expr.evaluate-expression',
    difficulty: 2,
    type: ProblemType.fill,
    stem: r'当 $x=2$ 时，代数式 $3x^2-x+1$ 的值是 ____。',
    answer: '11',
    solution: r'$3\times2^2-2+1=12-2+1=11$。',
  ),
  MockEntry(
    id: 'mock-eq-1',
    kp: 'm7a-linear-eq',
    skill: 'm7a-linear-eq.solve-basic',
    difficulty: 1,
    type: ProblemType.choice,
    stem: r'方程 $2x+3=11$ 的解是（　）',
    options: [r'$x=3$', r'$x=4$', r'$x=7$', r'$x=14$'],
    answer: 'b',
    solution: r'移项：$2x=11-3=8$，两边除以 2，得 $x=4$。',
  ),
  // 「解一元一次方程」多几道，模拟服务的逐题推题（AI 精准学第一版）演示时能走通
  MockEntry(
    id: 'mock-eq-4',
    kp: 'm7a-linear-eq',
    skill: 'm7a-linear-eq.solve-basic',
    difficulty: 1,
    type: ProblemType.fill,
    stem: r'解方程 $x-5=7$，得 $x=$ ____。',
    answer: '12',
    solution: r'移项：$x=7+5=12$。',
  ),
  MockEntry(
    id: 'mock-eq-5',
    kp: 'm7a-linear-eq',
    skill: 'm7a-linear-eq.solve-basic',
    difficulty: 2,
    type: ProblemType.fill,
    stem: r'解方程 $4x+1=2x+9$，得 $x=$ ____。',
    answer: '4',
    solution: r'移项：$4x-2x=9-1$，即 $2x=8$，得 $x=4$。',
  ),
  MockEntry(
    id: 'mock-eq-6',
    kp: 'm7a-linear-eq',
    skill: 'm7a-linear-eq.solve-basic',
    difficulty: 2,
    type: ProblemType.choice,
    stem: r'方程 $\dfrac{x}{3}=2$ 的解是（　）',
    options: [r'$x=6$', r'$x=\dfrac{2}{3}$', r'$x=5$', r'$x=1$'],
    answer: 'a',
    solution: r'两边都乘 3，得 $x=6$。',
  ),
  MockEntry(
    id: 'mock-eq-7',
    kp: 'm7a-linear-eq',
    skill: 'm7a-linear-eq.solve-basic',
    difficulty: 3,
    type: ProblemType.fill,
    stem: r'解方程 $7-2x=3x-8$，得 $x=$ ____。',
    answer: '3',
    solution: r'移项：$-2x-3x=-8-7$，即 $-5x=-15$，得 $x=3$。',
  ),
  MockEntry(
    id: 'mock-eq-2',
    kp: 'm7a-linear-eq',
    skill: 'm7a-linear-eq.solve-brackets',
    uses: ['m7a-linear-eq.transpose'],
    difficulty: 2,
    type: ProblemType.fill,
    stem: r'解方程 $3(x-1)=2x+5$，得 $x=$ ____。',
    answer: '8',
    solution: r'去括号：$3x-3=2x+5$；移项：$3x-2x=5+3$，得 $x=8$。',
  ),
  MockEntry(
    id: 'mock-eq-3',
    kp: 'm7a-linear-eq',
    skill: 'm7a-linear-eq.find-parameter',
    difficulty: 3,
    type: ProblemType.choice,
    stem: r'已知关于 $x$ 的方程 $2x+a=5$ 的解是 $x=1$，则 $a$ 的值是（　）',
    options: [r'$1$', r'$2$', r'$3$', r'$7$'],
    answer: 'c',
    solution: r'把 $x=1$ 代入：$2\times1+a=5$，所以 $a=3$。',
  ),
  MockEntry(
    id: 'mock-app-1',
    kp: 'm7a-linear-eq-app',
    skill: 'm7a-linear-eq-app.sales-profit',
    difficulty: 1,
    type: ProblemType.fill,
    stem: r'某商品原价 80 元，打八折后的售价是 ____ 元。',
    answer: '64',
    solution: r'八折就是原价的 $0.8$：$80\times0.8=64$。',
  ),
  MockEntry(
    id: 'mock-app-2',
    kp: 'm7a-linear-eq-app',
    skill: 'm7a-linear-eq-app.set-up-equation',
    difficulty: 2,
    type: ProblemType.fill,
    stem: r'小明买 3 支笔和 2 本本子共花 22 元，每支笔 2 元，则每本本子 ____ 元。',
    answer: '8',
    solution: r'设每本本子 $x$ 元：$3\times2+2x=22$，$2x=16$，得 $x=8$。',
  ),
  MockEntry(
    id: 'mock-tri-1',
    kp: 'm8a-triangle',
    skill: 'm8a-triangle.triangle-inequality',
    difficulty: 2,
    type: ProblemType.choice,
    stem: r'三角形的两边长分别为 3 和 7，则第三边的长可能是（　）',
    options: [r'$3$', r'$4$', r'$5$', r'$11$'],
    answer: 'c',
    solution: r'第三边要大于两边之差 $7-3=4$，小于两边之和 $7+3=10$，只有 $5$ 满足。',
  ),
  MockEntry(
    id: 'mock-tri-2',
    kp: 'm8a-triangle',
    skill: 'm8a-triangle.angle-sum',
    difficulty: 2,
    type: ProblemType.choice,
    stem: r'三角形三个内角的度数之比为 $1:2:3$，则最大的内角是（　）',
    options: [r'$60^\circ$', r'$90^\circ$', r'$120^\circ$', r'$30^\circ$'],
    answer: 'b',
    solution: r'内角和 $180^\circ$ 分成 $1+2+3=6$ 份，每份 $30^\circ$，最大的角是 $3\times30^\circ=90^\circ$。',
  ),
  MockEntry(
    id: 'mock-tri-3',
    kp: 'm8a-triangle',
    skill: 'm8a-triangle.polygon-interior',
    difficulty: 2,
    type: ProblemType.fill,
    stem: r'一个多边形的内角和是 $720^\circ$，它是 ____ 边形。',
    answer: '6',
    solution:
        r'$n$ 边形内角和为 $(n-2)\times180^\circ$，$(n-2)\times180=720$，得 $n=6$。',
  ),
  MockEntry(
    id: 'mock-pyt-1',
    kp: 'm8b-pythagorean',
    skill: 'm8b-pythagorean.pythagorean-theorem',
    difficulty: 1,
    type: ProblemType.fill,
    stem: r'直角三角形的两条直角边长分别为 3 和 4，则斜边长为 ____。',
    answer: '5',
    solution: r'$\sqrt{3^2+4^2}=\sqrt{25}=5$。',
  ),
  MockEntry(
    id: 'mock-pyt-2',
    kp: 'm8b-pythagorean',
    skill: 'm8b-pythagorean.converse',
    uses: ['m8b-pythagorean.pythagorean-triples'],
    difficulty: 1,
    type: ProblemType.choice,
    stem: r'下列各组数中，能作为直角三角形三边长的是（　）',
    options: [r'$2,3,4$', r'$5,12,13$', r'$4,5,6$', r'$1,1,2$'],
    answer: 'b',
    solution: r'$5^2+12^2=25+144=169=13^2$，满足勾股定理。',
  ),
  MockEntry(
    id: 'mock-pyt-3',
    kp: 'm8b-pythagorean',
    skill: 'm8b-pythagorean.pythagorean-theorem',
    difficulty: 2,
    type: ProblemType.fill,
    stem: r'直角三角形的斜边长为 13，一条直角边长为 5，则另一条直角边长为 ____。',
    answer: '12',
    solution: r'$\sqrt{13^2-5^2}=\sqrt{144}=12$。',
  ),
  MockEntry(
    id: 'mock-quad-1',
    kp: 'm9a-quadratic-eq',
    skill: 'm9a-quadratic-eq.direct-sqrt',
    difficulty: 1,
    type: ProblemType.choice,
    stem: r'方程 $x^2=9$ 的解是（　）',
    options: [r'$x=3$', r'$x=-3$', r'$x=\pm3$', r'$x=9$'],
    answer: 'c',
    solution: r'$x^2=9$，开平方得 $x=\pm3$（两个解）。',
  ),
  MockEntry(
    id: 'mock-quad-2',
    kp: 'm9a-quadratic-eq',
    skill: 'm9a-quadratic-eq.vieta',
    difficulty: 2,
    type: ProblemType.fill,
    stem: r'方程 $x^2-5x+6=0$ 的两根之和是 ____。',
    answer: '5',
    solution: r'因式分解：$(x-2)(x-3)=0$，两根是 $2$ 和 $3$，和为 $5$。',
  ),
  MockEntry(
    id: 'mock-quad-3',
    kp: 'm9a-quadratic-eq',
    skill: 'm9a-quadratic-eq.discriminant',
    difficulty: 3,
    type: ProblemType.choice,
    stem: r'已知方程 $x^2-4x+m=0$ 有两个相等的实数根，则 $m$ 的值是（　）',
    options: [r'$2$', r'$4$', r'$-4$', r'$16$'],
    answer: 'b',
    solution: r'两个相等的实数根，判别式 $\Delta=16-4m=0$，得 $m=4$。',
  ),
  MockEntry(
    id: 'mock-circle-1',
    kp: 'm9a-circle',
    skill: 'm9a-circle.point-circle',
    difficulty: 1,
    type: ProblemType.choice,
    stem: r'$\odot O$ 的半径为 5，点 $P$ 到圆心的距离为 4，则点 $P$ 在（　）',
    options: [r'圆外', r'圆上', r'圆内', r'不能确定'],
    answer: 'c',
    solution: r'点到圆心的距离 $4<$ 半径 $5$，点在圆内。',
  ),
  MockEntry(
    id: 'mock-circle-2',
    kp: 'm9a-circle',
    skill: 'm9a-circle.circle-concept',
    difficulty: 1,
    type: ProblemType.fill,
    stem: r'圆的半径为 3，则它的直径是 ____。',
    answer: '6',
    solution: r'直径是半径的 2 倍：$3\times2=6$。',
  ),
  MockEntry(
    id: 'mock-prob-1',
    kp: 'm9a-probability',
    skill: 'm9a-probability.classical-probability',
    difficulty: 1,
    type: ProblemType.choice,
    stem: r'袋子里有 3 个红球、2 个白球，随机摸出一个球，摸到红球的概率是（　）',
    options: [
      r'$\frac{1}{5}$',
      r'$\frac{2}{5}$',
      r'$\frac{3}{5}$',
      r'$\frac{3}{2}$',
    ],
    answer: 'c',
    solution: r'一共 $5$ 个球，红球 $3$ 个，概率是 $\frac{3}{5}$。',
  ),
];

/// 模拟的提示（没有网关时演示、测试用）：按知识点给，每个知识点两级——方向、关键一步。
/// 都不含答案（测试检查）；真正的提示由网关根据每道题生成。
/// 模拟题池：网关题池里 AI 出的、核验过的题的样子（ai-protocol.md 4.11「AI 补的题」）。手写的，答案逐题手算核对过；
/// 都是模拟题库里一道题也没有的细则，所以只在题库这一格不够时出现（和网关一样题库题优先）。
const mockGeneratedItems = <MockEntry>[
  MockEntry(
    id: 'ai-mock00000001',
    kp: 'm8a-triangle',
    skill: 'm8a-triangle.polygon-concept',
    difficulty: 1,
    type: ProblemType.fill,
    stem: r'一个 $8$ 边形共有 ____ 条对角线',
    answer: '20',
    solution: r'从一个顶点出发可以引 $(8-3)$ 条对角线，$8$ 个顶点共引 $8\times5$ 条；每条对角线都被算了两次，所以共有 $\frac{8\times5}{2}=20$ 条。',
    origin: ProblemOrigin.ai,
  ),
  MockEntry(
    id: 'ai-mock00000002',
    kp: 'm8a-triangle',
    skill: 'm8a-triangle.polygon-concept',
    difficulty: 1,
    type: ProblemType.choice,
    stem: r'从 $7$ 边形的一个顶点出发画出所有的对角线，可以把这个多边形分成（　　）个三角形',
    options: [r'$4$', r'$5$', r'$6$', r'$7$'],
    answer: 'b',
    solution: r'从一个顶点出发可以画 $(7-3)$ 条对角线；这些对角线把多边形分成 $7-2=5$ 个三角形。',
    origin: ProblemOrigin.ai,
  ),
  MockEntry(
    id: 'ai-mock00000003',
    kp: 'm8b-pythagorean',
    skill: 'm8b-pythagorean.right-angle-from-sides',
    difficulty: 1,
    type: ProblemType.choice,
    stem: r'在 $\triangle ABC$ 中，$AB=6$，$BC=8$，$AC=10$，则下列结论正确的是（　　）',
    options: [
      r'$\angle A=90^\circ$',
      r'$\angle B=90^\circ$',
      r'$\angle C=90^\circ$',
    ],
    answer: 'b',
    solution: r'$AB^2+BC^2=36+64=100=AC^2$，由勾股定理的逆定理，这个三角形是直角三角形；直角是最长边 $AC$ 所对的角，即 $\angle B=90^\circ$。',
    origin: ProblemOrigin.ai,
  ),
];

const mockHints = <String, List<String>>{
  'm7a-rational': [
    r'想想有理数怎么比大小：负数、零、正数之间谁最小？两个负数又该怎么比？',
    r'先分出负数和非负数，再在负数里比较绝对值：绝对值大的反而小。',
  ],
  'm7a-rational-ops': [
    r'先想想有理数运算的顺序和符号规则：先算乘方，再算乘除，最后算加减。',
    r'先确定每一步结果的符号，再算绝对值；有括号的先算括号里面的。',
  ],
  'm7a-algebraic-expr': [
    r'整式的加减，核心是找同类项：字母和字母的指数都相同的项才能合并。',
    r'先去括号（括号前是负号时，括号里每一项都要变号），再把同类项的系数相加。',
  ],
  'm7a-linear-eq': [
    r'解一元一次方程，目标是把未知数单独留在一边：想想先去分母、去括号，还是先移项？',
    r'移项要变号；合并同类项之后，两边同时除以未知数的系数。',
  ],
  'm7a-linear-eq-app': [
    r'应用题先找题目里的等量关系：哪两个量是相等的？',
    r'设一个未知数，把相等的两个量分别用含这个未知数的式子表示出来，再列方程。',
  ],
  'm8a-triangle': [
    r'想想三角形的基本性质：内角和、三边关系、外角与不相邻内角的关系。',
    r'把已知的角或边标在图上，看看哪个性质能把它们联系起来。',
  ],
  'm8b-pythagorean': [
    r'看到直角三角形，想想勾股定理：两条直角边的平方和等于斜边的平方。',
    r'先确定哪条是斜边（直角对着的那条边），再把已知的边代进去。',
  ],
  'm9a-quadratic-eq': [
    r'一元二次方程有几种解法：直接开平方、配方、公式法、因式分解，先看这个方程适合哪一种。',
    r'先把方程化成一边为零的一般形式，看能不能因式分解；不行就用求根公式。',
  ],
  'm9a-circle': [
    r'圆里的问题，先想圆的基本概念：半径、直径，以及点和圆的位置关系。',
    r'把题目里的数量和半径联系起来：比较距离和半径的大小，就能判断位置关系。',
  ],
  'm9a-probability': [
    r'概率就是符合要求的情况个数，除以所有等可能情况的总个数。',
    r'先数出一共有多少种等可能的结果，再数出符合要求的有几种，最后写成分数。',
  ],
};
