import {
  CLASSROOM_SCHEMA_ID,
  CLIENT_FRAME_TYPES,
  FRAME_SCHEMA_NAMES,
  HUB_EVENT_FRAME_TYPES,
  HUB_REPLY_FRAME_TYPES,
  classroomSchema,
  type ClientFrame,
  type FrameType,
  type HubFrame,
} from '@aiclass/classroom-protocol';
import { Ajv, type ErrorObject, type ValidateFunction } from 'ajv';
import addFormats from 'ajv-formats';

const CLIENT_TYPES = new Set<string>(CLIENT_FRAME_TYPES);
const HUB_TYPES = new Set<string>([...HUB_EVENT_FRAME_TYPES, ...HUB_REPLY_FRAME_TYPES]);

export type ParseResult =
  | { readonly ok: true; readonly frame: ClientFrame }
  | {
      readonly ok: false;
      readonly reason: 'bad_json' | 'unknown_type' | 'unsupported_version' | 'bad_frame';
      readonly detail?: string;
    };

function createAjv(removeAdditional: boolean): Ajv {
  const ajv = new Ajv({ allErrors: !removeAdditional, removeAdditional, discriminator: true, strictTypes: false });
  addFormats(ajv);
  ajv.addSchema(classroomSchema);
  return ajv;
}

function errorsText(errors: readonly ErrorObject[] | null | undefined): string {
  return (errors ?? []).map((error) => `${error.instancePath || '/'} ${error.message ?? ''}`).join('; ');
}

export class ProtocolValidator {
  private readonly lenient = createAjv(true);
  private readonly strict = createAjv(false);
  private readonly cache = new Map<string, ValidateFunction>();

  private validator(ajv: Ajv, mode: string, type: FrameType): ValidateFunction {
    const cacheKey = `${mode}:${type}`;
    let validate = this.cache.get(cacheKey);
    if (validate === undefined) {
      validate = ajv.getSchema(`${CLASSROOM_SCHEMA_ID}#/definitions/${FRAME_SCHEMA_NAMES[type]}`);
      if (validate === undefined) throw new Error(`no schema for ${type}`);
      this.cache.set(cacheKey, validate);
    }
    return validate;
  }

  parseClientFrame(text: string): ParseResult {
    let value: unknown;
    try {
      value = JSON.parse(text);
    } catch {
      return { ok: false, reason: 'bad_json' };
    }
    if (typeof value !== 'object' || value === null) return { ok: false, reason: 'bad_frame' };
    const record = value as Record<string, unknown>;
    if (record['v'] !== 1) return { ok: false, reason: 'unsupported_version' };
    const type = record['type'];
    if (typeof type !== 'string' || !CLIENT_TYPES.has(type)) return { ok: false, reason: 'unknown_type' };
    const validate = this.validator(this.lenient, 'lenient', type as FrameType);
    if (!validate(record)) return { ok: false, reason: 'bad_frame', detail: errorsText(validate.errors) };
    return { ok: true, frame: record as unknown as ClientFrame };
  }

  checkHubFrame(frame: HubFrame): string | undefined {
    if (!HUB_TYPES.has(frame.type)) return `unknown hub frame type ${frame.type}`;
    const validate = this.validator(this.strict, 'strict', frame.type);
    return validate(frame) ? undefined : errorsText(validate.errors);
  }

  checkDefinition(name: 'ItemPublic' | 'AnswerKey', value: unknown): string | undefined {
    const cacheKey = `definition:${name}`;
    let validate = this.cache.get(cacheKey);
    if (validate === undefined) {
      validate = this.strict.getSchema(`${CLASSROOM_SCHEMA_ID}#/definitions/${name}`);
      if (validate === undefined) throw new Error(`no schema for ${name}`);
      this.cache.set(cacheKey, validate);
    }
    return validate(value) ? undefined : errorsText(validate.errors);
  }

  checkClientFrame(frame: ClientFrame): string | undefined {
    const validate = this.validator(this.strict, 'strict', frame.type);
    return validate(frame) ? undefined : errorsText(validate.errors);
  }
}
