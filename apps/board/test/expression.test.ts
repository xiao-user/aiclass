// 共用的算式求值：中枢判数值答案和画布画函数图都靠它。
import { describe, expect, it } from 'vitest';
import { compileExpression } from '../src/shared/expression';
import { evaluateNumber } from '../src/main/hub/core/math';

describe('compileExpression', () => {
  it('隐式乘法、乘方、函数、π 都认', () => {
    const f = compileExpression('2x^2 - 3x + 1', ['x'])!;
    expect(f({ x: 2 })).toBe(3);
    expect(compileExpression('sin(pi x)', ['x'])!({ x: 0.5 })).toBeCloseTo(1);
    expect(compileExpression('\\frac{1}{x}', ['x'])!({ x: 4 })).toBe(0.25);
    expect(compileExpression('√x', ['x'])!({ x: 9 })).toBe(3);
  });

  it('定义域外给 NaN 或无穷，不抛错', () => {
    expect(compileExpression('sqrt(x)', ['x'])!({ x: -1 })).toBeNaN();
    expect(compileExpression('1/x', ['x'])!({ x: 0 })).toBe(Infinity);
  });

  it('写法不对、出现别的字母：编译不出来', () => {
    expect(compileExpression('2x +', ['x'])).toBeUndefined();
    expect(compileExpression('a x + b', ['x'])).toBeUndefined();
    expect(compileExpression('alert(1)', ['x'])).toBeUndefined();
    expect(compileExpression('', ['x'])).toBeUndefined();
  });

  it('原型上的名字不能当变量或函数', () => {
    expect(compileExpression('constructor(1)', ['x'])).toBeUndefined();
    expect(compileExpression('x + toString', ['x'])).toBeUndefined();
    expect(evaluateNumber('constructor(2)')).toBeUndefined();
  });

  it('不含变量的数值照旧（判分用）', () => {
    expect(evaluateNumber('4√6')).toBeCloseTo(4 * Math.sqrt(6));
    expect(evaluateNumber('2x')).toBeUndefined();
  });
});
