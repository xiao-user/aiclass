// 算式：把学生、LaTeX 的写法统一成算式，再求值。只认数字、四则、乘方、括号、根号、π、几个函数和给定的变量。
// 中枢判数值答案（hub/core/math.ts）和画布画函数图（renderer 的 canvas/teaching）共用这一份，不各写一个解析器。
// 规则照网关 harness/tools/mathtools.py 的 normalize_math，由契约样例里的判分用例约束。

const REPLACEMENTS: readonly (readonly [string, string])[] = [
  ['×', '*'],
  ['·', '*'],
  ['÷', '/'],
  ['−', '-'],
  ['—', '-'],
  ['π', 'pi'],
  ['√', 'sqrt'],
  ['²', '^2'],
  ['³', '^3'],
  ['\\times', '*'],
  ['\\cdot', '*'],
  ['\\div', '/'],
  ['\\pi', 'pi'],
  ['\\left', ''],
  ['\\right', ''],
  ['\\%', '%'],
];

/** 把学生、LaTeX 的写法统一成算式（同网关 normalize_math）。 */
export function normalizeMath(text: string): string {
  let s = text.trim().replace(/^\$+|\$+$/g, '');
  for (const [full, half] of [
    ['（', '('],
    ['）', ')'],
    ['，', ','],
    ['＝', '='],
  ] as const) {
    s = s.replaceAll(full, half);
  }
  s = [...s]
    .map((char) => {
      const code = char.codePointAt(0)!;
      return code >= 0xff01 && code <= 0xff5e ? String.fromCodePoint(code - 0xfee0) : char;
    })
    .join('');
  // √6、4√6、√x（根号后面不带括号）：补上括号
  s = s.replace(/√\s*(\d+(?:\.\d+)?|[A-Za-z])/g, 'sqrt($1)');
  for (const [from, to] of REPLACEMENTS) s = s.replaceAll(from, to);
  const frac = /\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}/;
  while (frac.test(s)) s = s.replace(frac, '(($1)/($2))');
  s = s.replace(/\\sqrt\{([^{}]*)\}/g, 'sqrt($1)');
  s = s.replaceAll('{', '(').replaceAll('}', ')');
  s = s.replace(/(\d+(?:\.\d+)?)%/g, '($1/100)');
  return s;
}

export type Token =
  | { readonly kind: 'number'; readonly value: number }
  | { readonly kind: 'name'; readonly value: string }
  | { readonly kind: 'op'; readonly value: string };

const FUNCTIONS: Readonly<Record<string, (x: number) => number>> = {
  sqrt: Math.sqrt,
  sin: Math.sin,
  cos: Math.cos,
  tan: Math.tan,
  log: Math.log,
  ln: Math.log,
  abs: Math.abs,
};

export const MAX_LENGTH = 200;

export function tokenize(text: string): Token[] | undefined {
  const tokens: Token[] = [];
  let i = 0;
  while (i < text.length) {
    const char = text[i]!;
    if (/\s/.test(char)) {
      i += 1;
    } else if (/[0-9.]/.test(char)) {
      const match = /^\d*\.?\d+|^\d+\.?/.exec(text.slice(i));
      if (match === null) return undefined;
      tokens.push({ kind: 'number', value: Number(match[0]) });
      i += match[0].length;
    } else if (/[a-z]/i.test(char)) {
      const match = /^[a-z]+/i.exec(text.slice(i))!;
      tokens.push({ kind: 'name', value: match[0].toLowerCase() });
      i += match[0].length;
    } else if ('+-*/^()'.includes(char)) {
      tokens.push({ kind: 'op', value: char });
      i += 1;
    } else {
      return undefined;
    }
  }
  return tokens;
}

/** 递归下降：sum := product (('+'|'-') product)*；product := unary (('*'|'/'|隐式乘) unary)*；unary := ('-'|'+') unary | power；power := atom ('^' unary)? */
class Parser {
  private index = 0;
  private readonly tokens: readonly Token[];
  private readonly variables: Readonly<Record<string, number>>;

  constructor(tokens: readonly Token[], variables: Readonly<Record<string, number>>) {
    this.tokens = tokens;
    this.variables = variables;
  }

  parse(): number | undefined {
    const value = this.sum();
    return this.index === this.tokens.length ? value : undefined;
  }

  private peek(): Token | undefined {
    return this.tokens[this.index];
  }

  private isOp(value: string): boolean {
    const token = this.peek();
    return token?.kind === 'op' && token.value === value;
  }

  private sum(): number | undefined {
    let left = this.product();
    while (left !== undefined && (this.isOp('+') || this.isOp('-'))) {
      const op = (this.tokens[this.index++] as { value: string }).value;
      const right = this.product();
      if (right === undefined) return undefined;
      left = op === '+' ? left + right : left - right;
    }
    return left;
  }

  private startsAtom(): boolean {
    const token = this.peek();
    return token !== undefined && (token.kind !== 'op' || token.value === '(');
  }

  private product(): number | undefined {
    let left = this.unary();
    while (left !== undefined) {
      if (this.isOp('*') || this.isOp('/')) {
        const op = (this.tokens[this.index++] as { value: string }).value;
        const right = this.unary();
        if (right === undefined) return undefined;
        left = op === '*' ? left * right : left / right;
      } else if (this.startsAtom()) {
        // 隐式乘法：4sqrt(6)、2pi、2(3+1)
        const right = this.unary();
        if (right === undefined) return undefined;
        left *= right;
      } else {
        break;
      }
    }
    return left;
  }

  private unary(): number | undefined {
    if (this.isOp('-') || this.isOp('+')) {
      const op = (this.tokens[this.index++] as { value: string }).value;
      const value = this.unary();
      return value === undefined ? undefined : op === '-' ? -value : value;
    }
    return this.power();
  }

  private power(): number | undefined {
    const base = this.atom();
    if (base === undefined) return undefined;
    if (!this.isOp('^')) return base;
    this.index += 1;
    const exponent = this.unary();
    return exponent === undefined ? undefined : base ** exponent;
  }

  private atom(): number | undefined {
    const token = this.peek();
    if (token === undefined) return undefined;
    this.index += 1;
    if (token.kind === 'number') return token.value;
    if (token.kind === 'op') {
      if (token.value !== '(') return undefined;
      const value = this.sum();
      if (!this.isOp(')')) return undefined;
      this.index += 1;
      return value;
    }
    if (token.value === 'pi') return Math.PI;
    // 只认自己的键：'constructor'、'toString' 这类原型上的名字不能当变量或函数
    if (Object.hasOwn(this.variables, token.value)) return this.variables[token.value];
    const fn = Object.hasOwn(FUNCTIONS, token.value) ? FUNCTIONS[token.value] : undefined;
    if (fn === undefined || !this.isOp('(')) return undefined;
    const argument = this.atom();
    return argument === undefined ? undefined : fn(argument);
  }
}

/** 按给定的变量值算一串记号；写法不对返回 undefined（结果可能是 NaN、无穷，由调用方判断）。 */
export function evaluateTokens(
  tokens: readonly Token[],
  variables: Readonly<Record<string, number>> = {},
): number | undefined {
  return new Parser(tokens, variables).parse();
}

/**
 * 把含变量的算式编译成函数（画函数图用）：写法不对、出现给定变量以外的字母时返回 undefined。
 * 返回的函数在定义域外给 NaN（比如 sqrt(-1)、1/0 给无穷），由调用方断开曲线。
 */
export function compileExpression(
  text: string,
  variables: readonly string[],
): ((values: Readonly<Record<string, number>>) => number) | undefined {
  const s = normalizeMath(text);
  if (s === '' || s.length > MAX_LENGTH || !/^[0-9a-zA-Z+\-*/^().\s]*$/.test(s)) return undefined;
  const tokens = tokenize(s);
  if (tokens === undefined) return undefined;
  const probe = Object.fromEntries(variables.map((name) => [name, 1]));
  if (evaluateTokens(tokens, probe) === undefined) return undefined;
  return (values) => evaluateTokens(tokens, values) ?? Number.NaN;
}
