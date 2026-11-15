import '../../../../shared/domain/enums.dart';

/// 模拟服务"按需出题"用的示例题：数学之外每科三道原创的通用选择题，只用于没有网关时演示和测试。
///
/// 它们不对应具体的课：模拟服务给哪一章、哪个细则出题，都是把这三道题换上那一章 / 细则的编号
/// （见 `MockPracticeRepository.generate`）。真正的题由网关按课出（docs/tech/multi-subject.md 第 6.3 节）。
class MockSubjectItem {
  const MockSubjectItem({
    required this.stem,
    required this.options,
    required this.answer,
    required this.solution,
  });

  final String stem;

  /// 选项文字，按 a、b、c、d 的顺序。
  final List<String> options;

  /// 正确选项的 key（`a`～`d`）。
  final String answer;
  final String solution;
}

const mockSubjectItems = <Subject, List<MockSubjectItem>>{
  Subject.chinese: [
    MockSubjectItem(
      stem: '“春眠不觉晓”的下一句是（　）',
      options: ['夜来风雨声', '处处闻啼鸟', '花落知多少', '举头望明月'],
      answer: 'b',
      solution: '孟浩然《春晓》：“春眠不觉晓，处处闻啼鸟。夜来风雨声，花落知多少。”',
    ),
    MockSubjectItem(
      stem: '下列句子中，运用了比喻修辞的一项是（　）',
      options: ['花儿在风中点头微笑', '难道你不知道吗？', '弯弯的月亮像一只小船', '他跑得很快'],
      answer: 'c',
      solution: '把月亮比作小船，有本体、喻体和喻词“像”，是比喻；A 是拟人，B 是反问。',
    ),
    MockSubjectItem(
      stem: '“三人行，必有我师焉”出自（　）',
      options: ['《论语》', '《孟子》', '《庄子》', '《史记》'],
      answer: 'a',
      solution: '这句话出自《论语·述而》，是孔子的话。',
    ),
  ],
  Subject.english: [
    MockSubjectItem(
      stem: '— How are you?\n— ________',
      options: [
        "I'm twelve.",
        "I'm fine, thank you.",
        "It's a pen.",
        'Yes, I am.',
      ],
      answer: 'b',
      solution: '问候“How are you?”，常用“I’m fine, thank you.”回答。',
    ),
    MockSubjectItem(
      stem: 'There ____ two books on the desk.',
      options: ['is', 'am', 'are', 'be'],
      answer: 'c',
      solution: '主语 two books 是复数，there be 句型用 are。',
    ),
    MockSubjectItem(
      stem: 'She ____ to school every day.',
      options: ['goes', 'go', 'going', 'gone'],
      answer: 'a',
      solution: '主语 she 是第三人称单数，一般现在时的动词加 -es：goes。',
    ),
  ],
  Subject.physics: [
    MockSubjectItem(
      stem: '光在真空中的传播速度约为（　）',
      options: [
        r'$340$ m/s',
        r'$3\times10^{8}$ m/s',
        r'$1500$ m/s',
        r'$3\times10^{5}$ m/s',
      ],
      answer: 'b',
      solution: r'光在真空中的传播速度约为 $3\times10^{8}$ m/s。',
    ),
    MockSubjectItem(
      stem: '下列单位中，属于长度单位的是（　）',
      options: ['千克', '秒', '牛顿', '米'],
      answer: 'd',
      solution: '米是长度的单位；千克是质量单位，秒是时间单位，牛顿是力的单位。',
    ),
    MockSubjectItem(
      stem: '声音在 15 ℃ 的空气中传播的速度约为（　）',
      options: [
        r'$340$ m/s',
        r'$3\times10^{8}$ m/s',
        r'$34$ m/s',
        r'$1500$ m/s',
      ],
      answer: 'a',
      solution: '15 ℃ 时声音在空气中的传播速度约为 340 m/s。',
    ),
  ],
  Subject.chemistry: [
    MockSubjectItem(
      stem: '下列变化中，属于化学变化的是（　）',
      options: ['冰雪融化', '铁钉生锈', '酒精挥发', '玻璃破碎'],
      answer: 'b',
      solution: '铁生锈生成了新物质（铁锈），是化学变化；其余只是状态或形状改变。',
    ),
    MockSubjectItem(
      stem: '空气中体积分数约为 21% 的气体是（　）',
      options: ['氮气', '二氧化碳', '氧气', '稀有气体'],
      answer: 'c',
      solution: '按体积计算，氧气约占空气的 21%，氮气约占 78%。',
    ),
    MockSubjectItem(
      stem: '水的化学式是（　）',
      options: ['H₂O', 'H₂O₂', 'CO₂', 'O₂'],
      answer: 'a',
      solution: '一个水分子由两个氢原子和一个氧原子构成，化学式是 H₂O。',
    ),
  ],
  Subject.biology: [
    MockSubjectItem(
      stem: '细胞中的遗传信息主要储存在（　）',
      options: ['细胞膜', '细胞核', '细胞壁', '液泡'],
      answer: 'b',
      solution: '细胞核里有遗传物质，是细胞的控制中心。',
    ),
    MockSubjectItem(
      stem: '绿色植物进行光合作用的主要器官是（　）',
      options: ['根', '茎', '花', '叶'],
      answer: 'd',
      solution: '叶片里有大量叶绿体，是进行光合作用的主要器官。',
    ),
    MockSubjectItem(
      stem: '推动人体血液循环的器官是（　）',
      options: ['心脏', '肺', '肝脏', '胃'],
      answer: 'a',
      solution: '心脏有节律地收缩和舒张，推动血液在血管里循环流动。',
    ),
  ],
  Subject.history: [
    MockSubjectItem(
      stem: '中国历史上第一个统一的中央集权封建国家是（　）',
      options: ['夏朝', '商朝', '秦朝', '汉朝'],
      answer: 'c',
      solution: '公元前 221 年，秦统一六国，建立了统一的中央集权封建国家。',
    ),
    MockSubjectItem(
      stem: '提出“民族、民权、民生”三民主义的是（　）',
      options: ['孙中山', '康有为', '梁启超', '李大钊'],
      answer: 'a',
      solution: '孙中山提出了以民族、民权、民生为内容的三民主义。',
    ),
    MockSubjectItem(
      stem: '中华人民共和国成立于（　）',
      options: ['1911 年', '1921 年', '1945 年', '1949 年'],
      answer: 'd',
      solution: '1949 年 10 月 1 日，中华人民共和国成立。',
    ),
  ],
  Subject.geography: [
    MockSubjectItem(
      stem: '地球自转的方向是（　）',
      options: ['自东向西', '自西向东', '自南向北', '自北向南'],
      answer: 'b',
      solution: '地球绕地轴自西向东自转。',
    ),
    MockSubjectItem(
      stem: '世界上面积最大的大洋是（　）',
      options: ['大西洋', '印度洋', '太平洋', '北冰洋'],
      answer: 'c',
      solution: '太平洋是世界上面积最大的大洋。',
    ),
    MockSubjectItem(
      stem: '在地图上，通常用来表示方向的是（　）',
      options: ['上北下南，左西右东', '上南下北，左东右西', '上东下西，左北右南', '上西下东，左南右北'],
      answer: 'a',
      solution: '一般地图按“上北下南，左西右东”确定方向（有指向标、经纬网时以它们为准）。',
    ),
  ],
  Subject.morality: [
    MockSubjectItem(
      stem: '我国的根本大法是（　）',
      options: ['民法典', '宪法', '刑法', '教育法'],
      answer: 'b',
      solution: '宪法是国家的根本大法，具有最高的法律效力。',
    ),
    MockSubjectItem(
      stem: '我国法律规定，未成年人是指未满多少周岁的公民（　）',
      options: ['14 周岁', '16 周岁', '18 周岁', '20 周岁'],
      answer: 'c',
      solution: '《未成年人保护法》规定，未成年人是指未满十八周岁的公民。',
    ),
    MockSubjectItem(
      stem: '我国的最高国家权力机关是（　）',
      options: ['全国人民代表大会', '国务院', '最高人民法院', '中国人民政治协商会议'],
      answer: 'a',
      solution: '全国人民代表大会是最高国家权力机关。',
    ),
  ],
};
