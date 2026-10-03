import 'package:aiclass_pad/shared/domain/problem_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// 题干里的表格：真题（CMM-Math 导入的）里的写法。
void main() {
  test('没有表格：只有一段，原样', () {
    final blocks = splitProblemText('计算 \$1+1\$ 的结果是 ____');
    expect(blocks, hasLength(1));
    expect(
      (blocks.single as ProblemParagraphBlock).text,
      '计算 \$1+1\$ 的结果是 ____',
    );
  });

  test('文字、表格、文字：拆成三块，表头和数据行补齐', () {
    const stem = '''
二次函数 \$y=x^{2}+p x+q\$ 中 \$y\$ 与 \$x\$ 的部分对应值如下表:

| \$x\$ | -2 | -1 | 0 | 1 |
| :--- | :--- | :---: | ---: | :--- |
| \$y\$ | 7 | 2 | -1 | \$m\$ |

则 \$m\$ 的值是 ____ .''';
    final blocks = splitProblemText(stem);
    expect(blocks, hasLength(3));
    expect((blocks[0] as ProblemParagraphBlock).text, startsWith('二次函数'));
    final table = blocks[1] as ProblemTableBlock;
    expect(table.rows, [
      [r'$x$', '-2', '-1', '0', '1'],
      [r'$y$', '7', '2', '-1', r'$m$'],
    ]);
    expect(table.columns, 5);
    expect(table.aligns, [
      ProblemColumnAlign.left,
      ProblemColumnAlign.left,
      ProblemColumnAlign.center,
      ProblemColumnAlign.right,
      ProblemColumnAlign.left,
    ]);
    expect((blocks[2] as ProblemParagraphBlock).text, '则 \$m\$ 的值是 ____ .');
  });

  test('公式里的竖线（绝对值）不是列分隔符；单元格里的 <br> 变成换行', () {
    final table =
        splitProblemText(
              '| 马匹 <br> 姓名 | \$|x|\$ | 上等马 |\n'
              '| :--- | :---: | :---: |\n'
              '| 齐王 | \$|a-3|\$ | 10 |',
            ).single
            as ProblemTableBlock;
    expect(table.rows[0], ['马匹 \n 姓名', r'$|x|$', '上等马']);
    expect(table.rows[1], ['齐王', r'$|a-3|$', '10']);
  });

  test(r'表格里转义的竖线 \| 还原成 |（绝对值，不是双竖线）', () {
    final table =
        splitProblemText(
              '| \$\\|-5\\|\$ | \$\\left|x\\right|\$ |\n'
              '| --- | --- |\n'
              '| 1 | 2 |',
            ).single
            as ProblemTableBlock;
    expect(table.rows[0], [r'$|-5|$', r'$\left|x\right|$']);
  });

  test('表头和分隔行的列数对不上：补齐到最多的那一行', () {
    final table =
        splitProblemText(
              '| 步数 | 1.1 | 1.2 |\n'
              '| :--- | :--- | :--- | :--- | :--- |\n'
              '| 天数 | 3 | 7 |',
            ).single
            as ProblemTableBlock;
    expect(table.columns, 3);
    expect(table.rows.every((r) => r.length == 3), isTrue);
  });

  test('只有表头行后面紧跟分隔行才算表格：正文里以竖线开头的一行不会被认错', () {
    final blocks = splitProblemText('已知\n|a-3|<|b-3|\n则下列正确的是 ( )');
    expect(blocks, hasLength(1));
    expect(blocks.single, isA<ProblemParagraphBlock>());
  });

  test('表头行紧接在上一句话后面（真题 cmm-23808）：前面的字留在文字段里', () {
    final blocks = splitProblemText(
      '计算平均每人读课外书的本数是 \$(\\quad)\$| 图书种类 | 频数 | 频率 |\n'
      '| :--- | :---: | :---: |\n'
      '| 科普知识 | 840 | \$b\$ |',
    );
    expect(blocks, hasLength(2));
    expect(
      (blocks[0] as ProblemParagraphBlock).text,
      '计算平均每人读课外书的本数是 \$(\\quad)\$',
    );
    final table = blocks[1] as ProblemTableBlock;
    expect(table.rows[0], ['图书种类', '频数', '频率']);
    expect(table.rows[1], ['科普知识', '840', r'$b$']);
    // 前面的文字里有公式竖线（绝对值）：第一个公式外的竖线才是表格的开头
    final abs = splitProblemText(
      '已知 \$|a-3|<|b-3|\$，求值| x | y |\n| --- | --- |\n| 1 | 2 |',
    );
    expect((abs[0] as ProblemParagraphBlock).text, '已知 \$|a-3|<|b-3|\$，求值');
    expect((abs[1] as ProblemTableBlock).rows[0], ['x', 'y']);
  });

  test('列表预览：表格换成占位文字，没有表格时原样', () {
    const stem = '如下表:\n\n| a | b |\n| --- | --- |\n| 1 | 2 |\n\n求 \$m\$';
    expect(
      problemPreviewText(stem, tablePlaceholder: '（表格）'),
      '如下表:\n（表格）\n求 \$m\$',
    );
    expect(problemPreviewText('没有表格', tablePlaceholder: '（表格）'), '没有表格');
  });
}
