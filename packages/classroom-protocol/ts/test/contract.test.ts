// 契约测试：契约样例里的每一帧都要通过 schema，反例都要被拒；生成的文件要和 AsyncAPI 定义一致。
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { Ajv, type ValidateFunction } from 'ajv';
import addFormats from 'ajv-formats';
import { describe, expect, it } from 'vitest';
import { staleFiles } from '../scripts/generate.ts';
import {
  CLASSROOM_SCHEMA_ID,
  CLIENT_FRAME_TYPES,
  FRAME_SCHEMA_NAMES,
  HUB_EVENT_FRAME_TYPES,
  HUB_REPLY_FRAME_TYPES,
  PROTOCOL_VERSION,
  SPEC_VERSION,
  classroomSchema,
  type FrameType,
} from '../src/index.ts';

type Direction = 'student_to_hub' | 'hub_to_student';

interface SampleFrame {
  readonly dir: Direction;
  readonly frame: { readonly type: string } & Record<string, unknown>;
}

interface Samples {
  readonly protocol: number;
  readonly specVersion: string;
  readonly scenarios: readonly { readonly name: string; readonly frames: readonly SampleFrame[] }[];
  readonly negativeFrames: readonly (SampleFrame & { readonly name: string; readonly violates: string })[];
  readonly judgeCases: readonly Record<string, unknown>[];
}

const samplesPath = fileURLToPath(new URL('../../contract/contract-samples.json', import.meta.url));
const samples = JSON.parse(readFileSync(samplesPath, 'utf8')) as Samples;

// 中枢以后用同样的设置：allErrors 方便定位，格式（date-time）也校验。
const ajv = new Ajv({ allErrors: true, discriminator: true });
addFormats(ajv);
ajv.addSchema(classroomSchema);

function validatorFor(type: string, dir: Direction): ValidateFunction {
  const allowed: readonly string[] =
    dir === 'student_to_hub' ? CLIENT_FRAME_TYPES : [...HUB_EVENT_FRAME_TYPES, ...HUB_REPLY_FRAME_TYPES];
  expect(allowed, `${type} 不是 ${dir} 方向的帧`).toContain(type);
  const validate = ajv.getSchema(`${CLASSROOM_SCHEMA_ID}#/definitions/${FRAME_SCHEMA_NAMES[type as FrameType]}`);
  if (validate === undefined) throw new Error(`no schema for ${type}`);
  return validate;
}

describe('契约样例', () => {
  it('和生成的代码是同一个协议版本', () => {
    expect(samples.protocol).toBe(PROTOCOL_VERSION);
    expect(samples.specVersion).toBe(SPEC_VERSION);
  });

  for (const scenario of samples.scenarios) {
    describe(scenario.name, () => {
      scenario.frames.forEach((item, index) => {
        it(`#${index} ${item.frame.type} 通过 schema`, () => {
          const validate = validatorFor(item.frame.type, item.dir);
          expect(validate(item.frame), ajv.errorsText(validate.errors)).toBe(true);
        });
      });
    });
  }
});

describe('反例都被 schema 拒绝', () => {
  for (const negative of samples.negativeFrames) {
    it(`${negative.name}（${negative.violates}）`, () => {
      const validate = validatorFor(negative.frame.type, negative.dir);
      expect(validate(negative.frame)).toBe(false);
    });
  }
});

describe('判分对齐用例', () => {
  it('字段齐全', () => {
    expect(samples.judgeCases.length).toBeGreaterThan(0);
    for (const judgeCase of samples.judgeCases) {
      expect(Object.keys(judgeCase).sort()).toEqual(['answer', 'correct', 'key', 'kind', 'localJudge', 'padMockAgrees']);
      expect(['required', 'online_only']).toContain(judgeCase['localJudge']);
    }
  });
});

describe('生成的代码', () => {
  it('和 AsyncAPI 定义一致（不一致就运行 npm run gen）', () => {
    expect(staleFiles()).toEqual([]);
  });

  it('每种帧都有 schema', () => {
    for (const type of [...CLIENT_FRAME_TYPES, ...HUB_EVENT_FRAME_TYPES, ...HUB_REPLY_FRAME_TYPES]) {
      expect(classroomSchema.definitions[FRAME_SCHEMA_NAMES[type]], type).toBeDefined();
    }
  });
});
