// 课堂协议代码生成器：spec/classroom-v1.asyncapi.yaml → TypeScript 类型、JSON Schema、Dart 模型。
//
// 用法（在 packages/classroom-protocol/ts 下）：
//   node scripts/generate.ts           重新生成并写文件
//   node scripts/generate.ts --check   只比较；生成结果和仓库里的文件不同就失败（CI 用）
//
// 只认 schema 的一个子集（见 README 的"生成器认什么"）。遇到不认识的写法直接报错，
// 免得两种语言各自猜出不一样的模型。
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parse } from 'yaml';

type Json = null | boolean | number | string | Json[] | { [key: string]: Json };
type JsonObject = { [key: string]: Json };

type TypeRef =
  | { readonly kind: 'string' }
  | { readonly kind: 'int' }
  | { readonly kind: 'double' }
  | { readonly kind: 'bool' }
  | { readonly kind: 'named'; readonly name: string }
  | { readonly kind: 'list'; readonly item: TypeRef };

interface Field {
  readonly name: string;
  readonly type: TypeRef;
  readonly required: boolean;
  readonly nullable: boolean;
  readonly doc: string | undefined;
}

interface AliasDef {
  readonly kind: 'alias';
  readonly name: string;
  readonly doc: string | undefined;
}

interface EnumDef {
  readonly kind: 'enum';
  readonly name: string;
  readonly doc: string | undefined;
  readonly values: readonly string[];
}

interface ObjectDef {
  readonly kind: 'object';
  readonly name: string;
  readonly doc: string | undefined;
  readonly fields: readonly Field[];
  readonly consts: ReadonlyMap<string, string>;
  readonly exactlyOneOf: readonly string[] | undefined;
  union: { readonly name: string; readonly field: string; readonly value: string } | undefined;
}

interface UnionDef {
  readonly kind: 'union';
  readonly name: string;
  readonly doc: string | undefined;
  readonly variants: readonly string[];
  discriminator: string;
  common: readonly Field[];
}

type Role = 'client' | 'hubEvent' | 'hubReply';

interface FrameDef {
  readonly kind: 'frame';
  readonly name: string;
  readonly wireType: string;
  readonly role: Role;
  readonly body: string | 'empty';
  readonly ackRequired: boolean;
  title: string | undefined;
}

type Def = AliasDef | EnumDef | ObjectDef | UnionDef | FrameDef;

interface EnvelopeField {
  readonly name: string;
  readonly doc: string | undefined;
}

interface Model {
  readonly specVersion: string;
  readonly defs: ReadonlyMap<string, Def>;
  readonly order: readonly string[];
  readonly envelope: readonly EnvelopeField[];
  readonly schemas: JsonObject;
}

const SPEC_FILE = 'spec/classroom-v1.asyncapi.yaml';
const OUT_TS_TYPES = 'ts/src/generated/types.ts';
const OUT_TS_SCHEMA = 'ts/src/generated/schema.ts';
const OUT_DART = 'dart/lib/src/generated/classroom_v1.dart';
const SCHEMA_ID = 'https://schemas.aiclass.invalid/classroom/v1.json';

const REF_PREFIX = '#/components/schemas/';
const ENVELOPE_FIELDS = ['v', 'type', 'id', 'lessonId', 'rev', 'seq', 'ack', 'sentAt', 'body'];
const ENVELOPE_REQUIRED = ['v', 'type', 'id', 'lessonId', 'sentAt', 'body'];
const DERIVED_ENVELOPES: Readonly<Record<string, { role: Role; extra: Json }>> = {
  ClientEnvelope: { role: 'client', extra: { required: ['seq'] } },
  HubEventEnvelope: { role: 'hubEvent', extra: { required: ['rev'] } },
  HubReplyEnvelope: { role: 'hubReply', extra: { not: { required: ['rev'] } } },
};

// Dart 不能当名字用的词，以及枚举 / 类自带的成员名。
const DART_RESERVED = new Set([
  'assert', 'break', 'case', 'catch', 'class', 'const', 'continue', 'default', 'do', 'else',
  'enum', 'extends', 'false', 'final', 'finally', 'for', 'if', 'in', 'is', 'new', 'null',
  'rethrow', 'return', 'super', 'switch', 'this', 'throw', 'true', 'try', 'var', 'void',
  'while', 'with', 'values', 'index', 'name', 'hashCode', 'runtimeType', 'toString',
  'noSuchMethod', 'toJson', 'fromJson', 'tag', 'wire', 'wireType', 'fromWire',
]);

function fail(path: string, message: string): never {
  throw new Error(`${path}: ${message}`);
}

function isObject(value: Json | undefined): value is JsonObject {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function asObject(value: Json | undefined, path: string): JsonObject {
  if (!isObject(value)) fail(path, 'expected an object');
  return value;
}

function asStringArray(value: Json | undefined, path: string): string[] {
  if (!Array.isArray(value) || value.some((item) => typeof item !== 'string')) {
    fail(path, 'expected an array of strings');
  }
  return value as string[];
}

function onlyKeys(schema: JsonObject, allowed: readonly string[], path: string): void {
  for (const key of Object.keys(schema)) {
    if (!allowed.includes(key)) fail(path, `unsupported keyword "${key}"`);
  }
}

function refName(schema: JsonObject, path: string): string {
  const ref = schema['$ref'];
  if (typeof ref !== 'string' || !ref.startsWith(REF_PREFIX)) fail(path, 'expected a $ref into components.schemas');
  return ref.slice(REF_PREFIX.length);
}

function docOf(schema: JsonObject): string | undefined {
  const doc = schema['description'];
  return typeof doc === 'string' && doc.trim() !== '' ? doc.trim() : undefined;
}

function sameJson(a: Json | undefined, b: Json | undefined): boolean {
  return JSON.stringify(a) === JSON.stringify(b);
}

function resolvePointer(root: JsonObject, ref: string, path: string): JsonObject {
  if (!ref.startsWith('#/')) fail(path, `unsupported $ref ${ref}`);
  let node: Json = root;
  for (const part of ref.slice(2).split('/')) {
    if (!isObject(node) || !(part in node)) fail(path, `dangling $ref ${ref}`);
    node = node[part] as Json;
  }
  return asObject(node, path);
}

// ---------------------------------------------------------------------------
// 读 schema → 模型
// ---------------------------------------------------------------------------

function propertyType(schema: JsonObject, path: string): { type: TypeRef; nullable: boolean } {
  if ('$ref' in schema) {
    onlyKeys(schema, ['$ref', 'description'], path);
    return { type: { kind: 'named', name: refName(schema, path) }, nullable: false };
  }
  let type = schema['type'];
  let nullable = false;
  if (Array.isArray(type)) {
    const nonNull = type.filter((item) => item !== 'null');
    if (type.length !== 2 || nonNull.length !== 1) fail(path, 'only [T, "null"] unions are supported');
    type = nonNull[0] as Json;
    nullable = true;
  }
  switch (type) {
    case 'string':
      onlyKeys(schema, ['type', 'pattern', 'maxLength', 'minLength', 'format', 'description'], path);
      return { type: { kind: 'string' }, nullable };
    case 'integer':
      onlyKeys(schema, ['type', 'minimum', 'maximum', 'exclusiveMinimum', 'exclusiveMaximum', 'description'], path);
      return { type: { kind: 'int' }, nullable };
    case 'number':
      onlyKeys(schema, ['type', 'minimum', 'maximum', 'exclusiveMinimum', 'exclusiveMaximum', 'description'], path);
      return { type: { kind: 'double' }, nullable };
    case 'boolean':
      onlyKeys(schema, ['type', 'description'], path);
      return { type: { kind: 'bool' }, nullable };
    case 'array': {
      if (nullable) fail(path, 'nullable arrays are not supported');
      onlyKeys(schema, ['type', 'items', 'minItems', 'maxItems', 'uniqueItems', 'description'], path);
      const item = propertyType(asObject(schema['items'], `${path}.items`), `${path}.items`);
      if (item.nullable) fail(path, 'nullable array items are not supported');
      if (item.type.kind === 'list') fail(path, 'nested arrays are not supported');
      return { type: { kind: 'list', item: item.type }, nullable: false };
    }
    default:
      return fail(path, 'unsupported property schema (name objects and enums in components.schemas)');
  }
}

function checkEnvelope(schema: JsonObject, path: string): EnvelopeField[] {
  onlyKeys(schema, ['type', 'required', 'properties', 'description'], path);
  if (schema['type'] !== 'object') fail(path, 'Envelope must be an object');
  const properties = asObject(schema['properties'], `${path}.properties`);
  if (!sameJson(Object.keys(properties).sort(), [...ENVELOPE_FIELDS].sort())) {
    fail(path, `Envelope properties must be exactly ${ENVELOPE_FIELDS.join(', ')} (update the generator first)`);
  }
  if (!sameJson(asStringArray(schema['required'], `${path}.required`).sort(), [...ENVELOPE_REQUIRED].sort())) {
    fail(path, `Envelope must require exactly ${ENVELOPE_REQUIRED.join(', ')}`);
  }
  if (!sameJson(asObject(properties['v'], `${path}.v`)['const'], 1)) fail(path, 'Envelope.v must be const 1');
  return ENVELOPE_FIELDS.map((name) => ({ name, doc: docOf(asObject(properties[name], `${path}.${name}`)) }));
}

function checkDerivedEnvelope(name: string, schema: JsonObject, path: string): void {
  const expected = { allOf: [{ $ref: `${REF_PREFIX}Envelope` }, DERIVED_ENVELOPES[name]!.extra] };
  if (!sameJson(schema, expected)) fail(path, `must be exactly ${JSON.stringify(expected)} (update the generator first)`);
}

function frameDef(name: string, schema: JsonObject, path: string): FrameDef {
  onlyKeys(schema, ['allOf'], path);
  const parts = schema['allOf'];
  if (!Array.isArray(parts) || parts.length !== 2) fail(path, 'a frame is allOf [envelope $ref, {type, body}]');
  if (!name.endsWith('Frame')) fail(path, 'frame schema names end with "Frame"');
  const base = refName(asObject(parts[0], `${path}.allOf[0]`), `${path}.allOf[0]`);
  const derived = DERIVED_ENVELOPES[base];
  if (derived === undefined) fail(path, `allOf[0] must reference ${Object.keys(DERIVED_ENVELOPES).join(' / ')}`);
  const own = asObject(parts[1], `${path}.allOf[1]`);
  onlyKeys(own, ['properties', 'required'], `${path}.allOf[1]`);
  const properties = asObject(own['properties'], `${path}.allOf[1].properties`);
  if (!sameJson(Object.keys(properties).sort(), ['body', 'type'])) fail(path, 'a frame declares exactly "type" and "body"');
  const typeSchema = asObject(properties['type'], `${path}.type`);
  onlyKeys(typeSchema, ['const'], `${path}.type`);
  const wireType = typeSchema['const'];
  if (typeof wireType !== 'string') fail(path, 'type must be a string const');
  const bodySchema = asObject(properties['body'], `${path}.body`);
  let body: string | 'empty';
  if ('$ref' in bodySchema) {
    body = propertyType(bodySchema, `${path}.body`).type.kind === 'named' ? refName(bodySchema, `${path}.body`) : fail(path, 'bad body');
  } else if (sameJson(bodySchema, { type: 'object', maxProperties: 0 })) {
    body = 'empty';
  } else {
    fail(`${path}.body`, 'body is a $ref or {type: object, maxProperties: 0}');
  }
  const required = own['required'] === undefined ? [] : asStringArray(own['required'], `${path}.required`);
  if (required.some((key) => key !== 'ack')) fail(path, 'a frame may only additionally require "ack"');
  return { kind: 'frame', name, wireType, role: derived.role, body, ackRequired: required.includes('ack'), title: undefined };
}

function enumDef(name: string, schema: JsonObject, path: string): EnumDef {
  onlyKeys(schema, ['type', 'enum', 'description'], path);
  if (schema['type'] !== undefined && schema['type'] !== 'string') fail(path, 'enums are string enums');
  const values = asStringArray(schema['enum'], `${path}.enum`);
  if (values.length === 0 || new Set(values).size !== values.length) fail(path, 'enum values must be unique and non-empty');
  for (const value of values) {
    if (!/^[a-z][a-z0-9_]*$/.test(value)) fail(path, `enum value "${value}" is not snake_case`);
    if (DART_RESERVED.has(camel(value))) fail(path, `enum value "${value}" is a Dart reserved word; pick another`);
  }
  return { kind: 'enum', name, doc: docOf(schema), values };
}

function objectDef(name: string, schema: JsonObject, path: string): ObjectDef {
  onlyKeys(schema, ['type', 'properties', 'required', 'additionalProperties', 'description', 'oneOf'], path);
  if (schema['additionalProperties'] !== false) fail(path, 'objects must set additionalProperties: false');
  const properties = asObject(schema['properties'], `${path}.properties`);
  const required = schema['required'] === undefined ? [] : asStringArray(schema['required'], `${path}.required`);
  for (const key of required) if (!(key in properties)) fail(path, `required "${key}" is not a property`);
  const fields: Field[] = [];
  const consts = new Map<string, string>();
  for (const [key, value] of Object.entries(properties)) {
    const propPath = `${path}.${key}`;
    if (!/^[a-z][A-Za-z0-9]*$/.test(key)) fail(propPath, 'property names are lowerCamelCase');
    if (DART_RESERVED.has(key)) fail(propPath, 'property name is a Dart reserved word');
    const propSchema = asObject(value, propPath);
    if ('const' in propSchema) {
      onlyKeys(propSchema, ['const', 'description'], propPath);
      const constValue = propSchema['const'];
      if (typeof constValue !== 'string') fail(propPath, 'only string consts are supported');
      if (!required.includes(key)) fail(propPath, 'a const property must be required');
      consts.set(key, constValue);
      continue;
    }
    const { type, nullable } = propertyType(propSchema, propPath);
    const isRequired = required.includes(key);
    if (nullable && !isRequired) fail(propPath, 'optional properties cannot also be nullable');
    fields.push({ name: key, type, required: isRequired, nullable, doc: docOf(propSchema) });
  }
  let exactlyOneOf: string[] | undefined;
  if (schema['oneOf'] !== undefined) {
    const options = schema['oneOf'];
    if (!Array.isArray(options) || options.length < 2) fail(path, 'object-level oneOf needs at least two options');
    exactlyOneOf = options.map((option, index) => {
      const optionPath = `${path}.oneOf[${index}]`;
      const optionSchema = asObject(option, optionPath);
      onlyKeys(optionSchema, ['required'], optionPath);
      const keys = asStringArray(optionSchema['required'], `${optionPath}.required`);
      if (keys.length !== 1) fail(optionPath, 'object-level oneOf options are {required: [one property]}');
      const field = fields.find((candidate) => candidate.name === keys[0]);
      if (field === undefined || field.required) fail(optionPath, `"${keys[0]}" must be an optional property`);
      return field.name;
    });
  }
  return { kind: 'object', name, doc: docOf(schema), fields, consts, exactlyOneOf, union: undefined };
}

function unionDef(name: string, schema: JsonObject, path: string): UnionDef {
  onlyKeys(schema, ['oneOf', 'description'], path);
  const options = schema['oneOf'];
  if (!Array.isArray(options) || options.length < 2) fail(path, 'a union needs at least two variants');
  const variants = options.map((option, index) => {
    const optionSchema = asObject(option, `${path}.oneOf[${index}]`);
    onlyKeys(optionSchema, ['$ref'], `${path}.oneOf[${index}]`);
    return refName(optionSchema, `${path}.oneOf[${index}]`);
  });
  return { kind: 'union', name, doc: docOf(schema), variants, discriminator: '', common: [] };
}

function buildModel(spec: JsonObject): Model {
  const info = asObject(spec['info'], 'info');
  const specVersion = info['version'];
  if (typeof specVersion !== 'string') fail('info.version', 'expected a string');
  const components = asObject(spec['components'], 'components');
  const schemas = asObject(components['schemas'], 'components.schemas');

  const defs = new Map<string, Def>();
  const order: string[] = [];
  let envelope: EnvelopeField[] | undefined;
  for (const [name, value] of Object.entries(schemas)) {
    const path = `components.schemas.${name}`;
    if (!/^[A-Z][A-Za-z0-9]*$/.test(name)) fail(path, 'schema names are UpperCamelCase');
    const schema = asObject(value, path);
    if (name === 'Envelope') {
      envelope = checkEnvelope(schema, path);
      continue;
    }
    if (name in DERIVED_ENVELOPES) {
      checkDerivedEnvelope(name, schema, path);
      continue;
    }
    let def: Def;
    if ('allOf' in schema) def = frameDef(name, schema, path);
    else if ('oneOf' in schema && !('type' in schema)) def = unionDef(name, schema, path);
    else if ('enum' in schema) def = enumDef(name, schema, path);
    else if (schema['type'] === 'string') {
      onlyKeys(schema, ['type', 'pattern', 'maxLength', 'minLength', 'format', 'description'], path);
      def = { kind: 'alias', name, doc: docOf(schema) };
    } else if (schema['type'] === 'object') def = objectDef(name, schema, path);
    else fail(path, 'unsupported schema');
    defs.set(name, def);
    order.push(name);
  }
  if (envelope === undefined) fail('components.schemas', 'missing Envelope');
  for (const name of Object.keys(DERIVED_ENVELOPES)) {
    if (!(name in schemas)) fail('components.schemas', `missing ${name}`);
  }

  // 引用都要指向能生成代码的定义。
  const checkRef = (type: TypeRef, path: string): void => {
    if (type.kind === 'list') return checkRef(type.item, path);
    if (type.kind !== 'named') return;
    const target = defs.get(type.name);
    if (target === undefined) fail(path, `unknown schema ${type.name}`);
    if (target.kind === 'frame') fail(path, `${type.name} is a frame and cannot be used as a field`);
  };
  for (const def of defs.values()) {
    if (def.kind === 'object') for (const field of def.fields) checkRef(field.type, `${def.name}.${field.name}`);
    if (def.kind === 'frame' && def.body !== 'empty') {
      const body = defs.get(def.body);
      if (body?.kind !== 'object') fail(def.name, `body ${def.body} must be an object schema`);
    }
  }

  // 联合：找出区分字段（每个变体都有、值是常量），公共字段给 Dart 的基类用。
  for (const def of defs.values()) {
    if (def.kind !== 'union') continue;
    const variants = def.variants.map((variantName) => {
      const variant = defs.get(variantName);
      if (variant?.kind !== 'object') fail(def.name, `variant ${variantName} must be an object schema`);
      if (variant.union !== undefined) fail(def.name, `${variantName} already belongs to ${variant.union.name}`);
      return variant;
    });
    const candidates = [...variants[0]!.consts.keys()].filter((key) => variants.every((variant) => variant.consts.has(key)));
    if (candidates.length !== 1) fail(def.name, 'variants must share exactly one const property (the discriminator)');
    const field = candidates[0]!;
    const values = variants.map((variant) => variant.consts.get(field)!);
    if (new Set(values).size !== values.length) fail(def.name, 'discriminator values must be unique');
    variants.forEach((variant, index) => {
      if (variant.consts.size !== 1) fail(variant.name, 'a variant has exactly one const property');
      variant.union = { name: def.name, field, value: values[index]! };
    });
    def.discriminator = field;
    def.common = variants[0]!.fields.filter((candidate) =>
      variants.every((variant) =>
        variant.fields.some((other) => other.name === candidate.name && sameJson(other as unknown as Json, candidate as unknown as Json)),
      ),
    );
  }
  for (const def of defs.values()) {
    if (def.kind === 'object' && def.consts.size > 0 && def.union === undefined) {
      fail(def.name, 'const properties are only allowed as union discriminators');
    }
  }

  // AsyncAPI 的 messages / operations 要和帧一一对上。
  const messages = asObject(components['messages'], 'components.messages');
  for (const [key, value] of Object.entries(messages)) {
    const message = asObject(value, `components.messages.${key}`);
    const payload = refName(asObject(message['payload'], `components.messages.${key}.payload`), `components.messages.${key}.payload`);
    const frame = defs.get(payload);
    if (frame?.kind !== 'frame') fail(`components.messages.${key}`, 'payload must be a frame schema');
    if (message['name'] !== frame.wireType) fail(`components.messages.${key}`, `name must equal the frame type "${frame.wireType}"`);
    if (frame.title !== undefined) fail(`components.messages.${key}`, `${payload} has two messages`);
    frame.title = typeof message['title'] === 'string' ? message['title'] : undefined;
  }
  const frames = [...defs.values()].filter((def): def is FrameDef => def.kind === 'frame');
  for (const frame of frames) if (frame.title === undefined) fail(frame.name, 'has no message in components.messages');
  if (new Set(frames.map((frame) => frame.wireType)).size !== frames.length) fail('frames', 'frame types must be unique');
  const operations = asObject(spec['operations'], 'operations');
  const operationFrames = (operation: string): string[] => {
    const refs = asObject(operations[operation], `operations.${operation}`)['messages'];
    if (!Array.isArray(refs)) fail(`operations.${operation}`, 'expected messages');
    return refs.map((ref, index) => {
      const path = `operations.${operation}.messages[${index}]`;
      const channelMessage = resolvePointer(spec, asObject(ref, path)['$ref'] as string, path);
      const message = resolvePointer(spec, channelMessage['$ref'] as string, path);
      return refName(asObject(message['payload'], path), path);
    });
  };
  const expect = (operation: string, roles: Role[]): void => {
    const actual = operationFrames(operation).sort();
    const wanted = frames.filter((frame) => roles.includes(frame.role)).map((frame) => frame.name).sort();
    if (!sameJson(actual, wanted)) fail(`operations.${operation}`, `must list exactly the ${roles.join('/')} frames`);
  };
  expect('receiveFromStudent', ['client']);
  expect('sendToStudent', ['hubEvent', 'hubReply']);

  return { specVersion, defs, order, envelope, schemas };
}

// ---------------------------------------------------------------------------
// 公共小工具
// ---------------------------------------------------------------------------

function camel(snake: string): string {
  return snake.replace(/_([a-z0-9])/g, (_, char: string) => char.toUpperCase());
}

function docLines(doc: string | undefined): string[] {
  return doc === undefined ? [] : doc.split('\n').map((line) => line.trimEnd());
}

const HEADER_NOTE = [
  `GENERATED by packages/classroom-protocol/ts/scripts/generate.ts — do not edit.`,
  `Source: packages/classroom-protocol/${SPEC_FILE}`,
];

function framesOf(model: Model, roles: readonly Role[]): FrameDef[] {
  return model.order
    .map((name) => model.defs.get(name)!)
    .filter((def): def is FrameDef => def.kind === 'frame' && roles.includes(def.role));
}

function envelopeDoc(model: Model, name: string): string | undefined {
  return model.envelope.find((field) => field.name === name)?.doc;
}

// ---------------------------------------------------------------------------
// TypeScript
// ---------------------------------------------------------------------------

function tsDoc(doc: string | undefined, indent: string): string[] {
  const lines = docLines(doc).map((line) => line.replaceAll('*/', '*\\/'));
  if (lines.length === 0) return [];
  if (lines.length === 1) return [`${indent}/** ${lines[0]} */`];
  return [`${indent}/**`, ...lines.map((line) => `${indent} * ${line}`.trimEnd()), `${indent} */`];
}

function tsType(type: TypeRef): string {
  switch (type.kind) {
    case 'string':
      return 'string';
    case 'int':
    case 'double':
      return 'number';
    case 'bool':
      return 'boolean';
    case 'named':
      return type.name;
    case 'list':
      return `readonly ${tsType(type.item)}[]`;
  }
}

function tsField(field: Field): string[] {
  const optional = field.required ? '' : '?';
  const nullable = field.nullable ? ' | null' : '';
  return [...tsDoc(field.doc, '  '), `  readonly ${field.name}${optional}: ${tsType(field.type)}${nullable};`];
}

function emitTs(model: Model): string {
  const out: string[] = [
    '/* eslint-disable */',
    ...HEADER_NOTE.map((line) => `// ${line}`),
    '',
    '/** 帧里的协议大版本 `v`。 */',
    'export const PROTOCOL_VERSION = 1;',
    '/** 生成时 AsyncAPI 文件的 info.version。 */',
    `export const SPEC_VERSION = '${model.specVersion}';`,
  ];
  for (const name of model.order) {
    const def = model.defs.get(name)!;
    switch (def.kind) {
      case 'alias':
        out.push('', ...tsDoc(def.doc, ''), `export type ${def.name} = string;`);
        break;
      case 'enum':
        out.push('', ...tsDoc(def.doc, ''), `export const ${def.name} = {`);
        for (const value of def.values) out.push(`  ${camel(value)}: '${value}',`);
        out.push('} as const;', `export type ${def.name} = (typeof ${def.name})[keyof typeof ${def.name}];`);
        break;
      case 'object': {
        out.push('', ...tsDoc(def.doc, ''), `export interface ${def.name} {`);
        if (def.union !== undefined) out.push(`  readonly ${def.union.field}: '${def.union.value}';`);
        for (const field of def.fields) out.push(...tsField(field));
        out.push('}');
        break;
      }
      case 'union':
        out.push('', ...tsDoc(def.doc, ''), `export type ${def.name} =`);
        def.variants.forEach((variant, index) => {
          out.push(`  | ${variant}${index === def.variants.length - 1 ? ';' : ''}`);
        });
        break;
      case 'frame':
        break;
    }
  }

  out.push(
    '',
    '// ---------- 帧 ----------',
    '',
    '/** 所有帧共有的信封字段（F 第 3 节）。 */',
    'export interface FrameEnvelope {',
    ...tsDoc(envelopeDoc(model, 'v'), '  '),
    '  readonly v: 1;',
    ...tsDoc(envelopeDoc(model, 'id'), '  '),
    '  readonly id: string;',
    ...tsDoc(envelopeDoc(model, 'lessonId'), '  '),
    '  readonly lessonId: LessonId;',
    ...tsDoc(envelopeDoc(model, 'ack'), '  '),
    '  readonly ack?: number;',
    ...tsDoc(envelopeDoc(model, 'sentAt'), '  '),
    '  readonly sentAt: string;',
    '}',
    '',
    '/** 学生端发出的帧都带 seq。 */',
    'export interface ClientFrameEnvelope extends FrameEnvelope {',
    ...tsDoc(envelopeDoc(model, 'seq'), '  '),
    '  readonly seq: number;',
    '}',
    '',
    '/** 中枢的状态事件都带 rev；直接回复（HubReplyFrame）不带。 */',
    'export interface HubEventFrameEnvelope extends FrameEnvelope {',
    ...tsDoc(envelopeDoc(model, 'rev'), '  '),
    '  readonly rev: number;',
    '}',
    '',
    '/** 没有内容的 body：`{}`。 */',
    'export type EmptyBody = Readonly<Record<string, never>>;',
  );
  const base: Record<Role, string> = {
    client: 'ClientFrameEnvelope',
    hubEvent: 'HubEventFrameEnvelope',
    hubReply: 'FrameEnvelope',
  };
  for (const frame of framesOf(model, ['client', 'hubEvent', 'hubReply'])) {
    out.push('', ...tsDoc(frame.title, ''), `export interface ${frame.name} extends ${base[frame.role]} {`);
    out.push(`  readonly type: '${frame.wireType}';`);
    if (frame.ackRequired) out.push('  readonly ack: number;');
    out.push(`  readonly body: ${frame.body === 'empty' ? 'EmptyBody' : frame.body};`, '}');
  }

  const union = (name: string, doc: string, frames: FrameDef[]): void => {
    out.push('', `/** ${doc} */`, `export type ${name} =`);
    frames.forEach((frame, index) => out.push(`  | ${frame.name}${index === frames.length - 1 ? ';' : ''}`));
  };
  const clientFrames = framesOf(model, ['client']);
  const eventFrames = framesOf(model, ['hubEvent']);
  const replyFrames = framesOf(model, ['hubReply']);
  union('ClientFrame', '学生端 → 中枢的帧。', clientFrames);
  union('HubEventFrame', '中枢 → 学生端的状态事件（带 rev，按 rev 连续接收）。', eventFrames);
  union('HubReplyFrame', '中枢 → 学生端的直接回复（不带 rev）。', replyFrames);
  out.push(
    '',
    '/** 中枢 → 学生端的帧。 */',
    'export type HubFrame = HubEventFrame | HubReplyFrame;',
    'export type ClientFrameType = ClientFrame[\'type\'];',
    'export type HubFrameType = HubFrame[\'type\'];',
    'export type FrameType = ClientFrameType | HubFrameType;',
  );
  const list = (name: string, type: string, frames: FrameDef[]): void => {
    out.push('', `export const ${name}: readonly ${type}[] = [`);
    for (const frame of frames) out.push(`  '${frame.wireType}',`);
    out.push('];');
  };
  list('CLIENT_FRAME_TYPES', 'ClientFrameType', clientFrames);
  list('HUB_EVENT_FRAME_TYPES', "HubEventFrame['type']", eventFrames);
  list('HUB_REPLY_FRAME_TYPES', "HubReplyFrame['type']", replyFrames);
  out.push('', '/** 每种帧在 classroomSchema.definitions 里的名字。 */', 'export const FRAME_SCHEMA_NAMES: Readonly<Record<FrameType, string>> = {');
  for (const frame of framesOf(model, ['client', 'hubEvent', 'hubReply'])) out.push(`  '${frame.wireType}': '${frame.name}',`);
  out.push('};', '');
  return out.join('\n');
}

function rewriteRefs(value: Json): Json {
  if (Array.isArray(value)) return value.map(rewriteRefs);
  if (!isObject(value)) return value;
  const result: JsonObject = {};
  for (const [key, child] of Object.entries(value)) {
    result[key] =
      key === '$ref' && typeof child === 'string' && child.startsWith(REF_PREFIX)
        ? `#/definitions/${child.slice(REF_PREFIX.length)}`
        : rewriteRefs(child);
  }
  return result;
}

function emitSchema(model: Model): string {
  const definitions = rewriteRefs(model.schemas) as JsonObject;
  // 联合加上 Ajv 的 discriminator：只校验 kind 对得上的那一支。
  // 不加的话，Ajv 剥多余字段（removeAdditional）时会在试错的分支里误删字段。
  for (const def of model.defs.values()) {
    if (def.kind === 'union') definitions[def.name] = { ...(definitions[def.name] as JsonObject), discriminator: { propertyName: def.discriminator } };
  }
  const document = {
    $schema: 'http://json-schema.org/draft-07/schema#',
    $id: SCHEMA_ID,
    definitions,
  };
  return [
    '/* eslint-disable */',
    ...HEADER_NOTE.map((line) => `// ${line}`),
    '',
    '/** components.schemas 转成的 JSON Schema（draft-07），$ref 改指 #/definitions/…。 */',
    'export interface ClassroomSchemaDocument {',
    '  readonly $schema: string;',
    '  readonly $id: string;',
    '  readonly definitions: Readonly<Record<string, unknown>>;',
    '}',
    '',
    `export const CLASSROOM_SCHEMA_ID = '${SCHEMA_ID}';`,
    '',
    '/** 用法：new Ajv({ discriminator: true })，ajv.addSchema(classroomSchema)，再按 `${CLASSROOM_SCHEMA_ID}#/definitions/<名字>` 取校验函数。 */',
    `export const classroomSchema: ClassroomSchemaDocument = ${JSON.stringify(document, null, 2)};`,
    '',
  ].join('\n');
}

// ---------------------------------------------------------------------------
// Dart
// ---------------------------------------------------------------------------

function dartDoc(doc: string | undefined, indent: string): string[] {
  return docLines(doc).map((line) => `${indent}/// ${line}`.trimEnd());
}

function dartType(type: TypeRef): string {
  switch (type.kind) {
    case 'string':
      return 'String';
    case 'int':
      return 'int';
    case 'double':
      return 'double';
    case 'bool':
      return 'bool';
    case 'named':
      return type.name;
    case 'list':
      return `List<${dartType(type.item)}>`;
  }
}

/** 把 JSON 值解析成 [type] 的函数（tear-off），签名都是 `T Function(Object?, String)`。 */
function dartDecoder(model: Model, type: TypeRef): string {
  switch (type.kind) {
    case 'string':
      return '_asString';
    case 'int':
      return '_asInt';
    case 'double':
      return '_asDouble';
    case 'bool':
      return '_asBool';
    case 'list':
      return `_listOf(${dartDecoder(model, type.item)})`;
    case 'named': {
      const def = model.defs.get(type.name)!;
      if (def.kind === 'alias') return '_asString';
      if (def.kind === 'enum') return `${def.name}.fromWire`;
      return `${def.name}.fromJson`;
    }
  }
}

function isPrimitive(model: Model, type: TypeRef): boolean {
  if (type.kind === 'named') return model.defs.get(type.name)!.kind === 'alias';
  return type.kind !== 'list';
}

/** 把值编码成 JSON 的表达式。 */
function dartEncode(model: Model, type: TypeRef, value: string): string {
  if (isPrimitive(model, type)) return value;
  if (type.kind === 'list') {
    if (isPrimitive(model, type.item)) return value;
    return `[for (final e in ${value}) ${dartEncode(model, type.item, 'e')}]`;
  }
  const def = model.defs.get((type as { name: string }).name)!;
  return def.kind === 'enum' ? `${value}.wire` : `${value}.toJson()`;
}

function dartFieldDecl(field: Field, override: boolean): string[] {
  const optional = !field.required || field.nullable ? '?' : '';
  return [
    ...dartDoc(field.doc, '  '),
    ...(override ? ['  @override'] : []),
    `  final ${dartType(field.type)}${optional} ${field.name};`,
  ];
}

function dartFieldRead(model: Model, field: Field): string {
  const decoder = dartDecoder(model, field.type);
  if (!field.required) return `_opt(m, '${field.name}', where, ${decoder})`;
  if (field.nullable) return `_nullable(m, '${field.name}', where, ${decoder})`;
  return `_field(m, '${field.name}', where, ${decoder})`;
}

function dartFieldWrite(model: Model, field: Field): string {
  if (!field.required) {
    // Dart 3.8 的空感知元素：值为 null 时整项不写。
    const encoded = dartEncode(model, field.type, 'v');
    if (encoded === 'v') return `'${field.name}': ?${field.name},`;
    if (encoded === 'v.wire' || encoded === 'v.toJson()') return `'${field.name}': ?${field.name}?${encoded.slice(1)},`;
    return `if (${field.name} case final v?) '${field.name}': ${encoded},`;
  }
  if (field.nullable && !isPrimitive(model, field.type)) {
    return `'${field.name}': ${field.name} == null ? null : ${dartEncode(model, field.type, `${field.name}!`)},`;
  }
  return `'${field.name}': ${dartEncode(model, field.type, field.name)},`;
}

function dartEquality(className: string, fields: readonly { name: string; type: TypeRef }[]): string[] {
  const comparisons = fields.map((field) =>
    field.type.kind === 'list' ? `_listEquals(${field.name}, other.${field.name})` : `${field.name} == other.${field.name}`,
  );
  const hashes = fields.map((field) => (field.type.kind === 'list' ? `_listHash(${field.name})` : field.name));
  return [
    '',
    '  @override',
    '  bool operator ==(Object other) =>',
    `      identical(this, other) ||`,
    `      other is ${className}${comparisons.map((comparison) => ` &&\n          ${comparison}`).join('')};`,
    '',
    '  @override',
    `  int get hashCode => Object.hashAll(<Object?>[${[`'${className}'`, ...hashes].join(', ')}]);`,
    '',
    '  @override',
    `  String toString() => '${className}(${fields.map((field) => `${field.name}: $${field.name}`).join(', ')})';`,
  ];
}

function dartConstructor(className: string, params: string[], asserts: string[]): string[] {
  if (params.length === 0) return [`  const ${className}();`];
  const lines = [`  const ${className}({`, ...params.map((param) => `    ${param},`), asserts.length === 0 ? '  });' : '  })'];
  asserts.forEach((assertion, index) => {
    lines.push(`      ${index === 0 ? ':' : ' '} ${assertion}${index === asserts.length - 1 ? ';' : ','}`);
  });
  return lines;
}

function exactlyOneCount(names: readonly string[]): string {
  return names.map((name) => `(${name} != null ? 1 : 0)`).join(' + ');
}

function emitDartObject(model: Model, def: ObjectDef): string[] {
  const union = def.union === undefined ? undefined : (model.defs.get(def.union.name) as UnionDef);
  const common = new Set((union?.common ?? []).map((field) => field.name));
  const out: string[] = ['', ...dartDoc(def.doc, '')];
  out.push(union === undefined ? `final class ${def.name} {` : `final class ${def.name} extends ${union.name} {`);
  const params = def.fields.map((field) => `${field.required ? 'required ' : ''}this.${field.name}`);
  const asserts =
    def.exactlyOneOf === undefined
      ? []
      : [`assert(${exactlyOneCount(def.exactlyOneOf)} == 1, 'exactly one of ${def.exactlyOneOf.join(', ')}')`];
  out.push(...dartConstructor(def.name, params, asserts));

  out.push('', `  factory ${def.name}.fromJson(Object? json, [String where = '${def.name}']) {`, '    final m = _object(json, where);');
  if (def.union !== undefined) out.push(`    _expectConst(m, '${def.union.field}', tag, where);`);
  if (def.exactlyOneOf !== undefined) {
    for (const name of def.exactlyOneOf) {
      out.push(`    final ${name} = ${dartFieldRead(model, def.fields.find((field) => field.name === name)!)};`);
    }
    out.push(
      `    if (${exactlyOneCount(def.exactlyOneOf)} != 1) {`,
      `      _fail(where, 'exactly one of ${def.exactlyOneOf.join(', ')}');`,
      '    }',
    );
  }
  if (def.fields.length === 0) {
    out.push(`    return const ${def.name}();`, '  }');
  } else {
    out.push(`    return ${def.name}(`);
    for (const field of def.fields) {
      const value = def.exactlyOneOf?.includes(field.name) ? field.name : dartFieldRead(model, field);
      out.push(`      ${field.name}: ${value},`);
    }
    out.push('    );', '  }');
  }

  if (def.union !== undefined) {
    out.push('', `  /// ${def.union.field} 的值。`, `  static const String tag = '${def.union.value}';`, '', '  @override', `  String get ${def.union.field} => tag;`);
  }
  for (const field of def.fields) out.push('', ...dartFieldDecl(field, common.has(field.name)));

  out.push('', ...(def.union !== undefined ? ['  @override'] : []), '  Map<String, Object?> toJson() => <String, Object?>{');
  if (def.union !== undefined) out.push(`        '${def.union.field}': tag,`);
  for (const field of def.fields) out.push(`        ${dartFieldWrite(model, field)}`);
  out.push('      };');
  out.push(...dartEquality(def.name, def.fields), '}');
  return out;
}

function emitDartUnion(def: UnionDef): string[] {
  const out: string[] = ['', ...dartDoc(def.doc, ''), `sealed class ${def.name} {`, `  const ${def.name}();`, ''];
  out.push(
    `  factory ${def.name}.fromJson(Object? json, [String where = '${def.name}']) {`,
    '    final m = _object(json, where);',
    `    final ${def.discriminator} = _field(m, '${def.discriminator}', where, _asString);`,
    `    return switch (${def.discriminator}) {`,
  );
  for (const variant of def.variants) out.push(`      ${variant}.tag => ${variant}.fromJson(m, where),`);
  out.push(`      _ => _fail('$where.${def.discriminator}', 'unknown value "$${def.discriminator}"'),`, '    };', '  }');
  out.push('', `  /// 区分变体的字段。`, `  String get ${def.discriminator};`);
  for (const field of def.common) {
    const optional = !field.required || field.nullable ? '?' : '';
    out.push('', ...dartDoc(field.doc, '  '), `  ${dartType(field.type)}${optional} get ${field.name};`);
  }
  out.push('', '  Map<String, Object?> toJson();', '}');
  return out;
}

function emitDartEnum(def: EnumDef): string[] {
  const out: string[] = ['', ...dartDoc(def.doc, ''), `enum ${def.name} {`];
  def.values.forEach((value, index) => {
    out.push(`  ${camel(value)}('${value}')${index === def.values.length - 1 ? ';' : ','}`);
  });
  out.push(
    '',
    `  const ${def.name}(this.wire);`,
    '',
    '  /// 线上的值。',
    '  final String wire;',
    '',
    `  static ${def.name} fromWire(Object? value, [String where = '${def.name}']) => switch (value) {`,
  );
  for (const value of def.values) out.push(`        '${value}' => ${def.name}.${camel(value)},`);
  out.push(`        _ => _fail(where, 'unknown value "$value"'),`, '      };', '}');
  return out;
}

const DART_ROLE_BASE: Record<Role, string> = { client: 'ClientFrame', hubEvent: 'HubEventFrame', hubReply: 'HubReplyFrame' };

function emitDartFrame(model: Model, frame: FrameDef): string[] {
  const envelope: { name: string; type: TypeRef; required: boolean }[] = [
    { name: 'id', type: { kind: 'string' }, required: true },
    { name: 'lessonId', type: { kind: 'named', name: 'LessonId' }, required: true },
  ];
  if (frame.role === 'client') envelope.push({ name: 'seq', type: { kind: 'int' }, required: true });
  if (frame.role === 'hubEvent') envelope.push({ name: 'rev', type: { kind: 'int' }, required: true });
  envelope.push({ name: 'ack', type: { kind: 'int' }, required: frame.ackRequired });
  envelope.push({ name: 'sentAt', type: { kind: 'string' }, required: true });
  const hasBody = frame.body !== 'empty';
  const fields = [...envelope, ...(hasBody ? [{ name: 'body', type: { kind: 'named', name: frame.body } as TypeRef, required: true }] : [])];

  const out: string[] = ['', ...dartDoc(frame.title, ''), `final class ${frame.name} extends ${DART_ROLE_BASE[frame.role]} {`];
  out.push(...dartConstructor(frame.name, fields.map((field) => `${field.required ? 'required ' : ''}this.${field.name}`), []));
  out.push(
    '',
    `  factory ${frame.name}.fromJson(Object? json, [String where = '${frame.name}']) {`,
    '    final m = _object(json, where);',
    '    _expectVersion(m, where);',
    `    _expectConst(m, 'type', wireType, where);`,
  );
  if (!hasBody) out.push(`    _field(m, 'body', where, _object);`);
  out.push(`    return ${frame.name}(`);
  for (const field of fields) {
    const decoder = dartDecoder(model, field.type);
    out.push(`      ${field.name}: ${field.required ? '_field' : '_opt'}(m, '${field.name}', where, ${decoder}),`);
  }
  out.push('    );', '  }');
  out.push('', `  static const String wireType = '${frame.wireType}';`, '', '  @override', '  String get type => wireType;');
  for (const field of fields) {
    const optional = field.required ? '' : '?';
    const isOverride = field.name !== 'body';
    out.push('', ...dartDoc(envelopeDoc(model, field.name), '  '), ...(isOverride ? ['  @override'] : []), `  final ${dartType(field.type)}${optional} ${field.name};`);
  }
  out.push(
    '',
    '  @override',
    '  Map<String, Object?> toJson() => <String, Object?>{',
    `        'v': protocolVersion,`,
    `        'type': wireType,`,
  );
  for (const field of envelope) {
    out.push(field.required ? `        '${field.name}': ${field.name},` : `        '${field.name}': ?${field.name},`);
  }
  out.push(hasBody ? `        'body': body.toJson(),` : `        'body': <String, Object?>{},`, '      };');
  out.push(...dartEquality(frame.name, fields), '}');
  return out;
}

function emitDartFrameBases(model: Model): string[] {
  const dispatch = (roles: Role[]): string[] =>
    framesOf(model, roles).map((frame) => `      ${frame.name}.wireType => ${frame.name}.fromJson(m),`);
  const envelopeGetters = (extra: string[]): string[] => [
    '',
    '  /// 帧类型，如 `item.opened`。',
    '  String get type;',
    '',
    ...dartDoc(envelopeDoc(model, 'id'), '  '),
    '  String get id;',
    '',
    '  LessonId get lessonId;',
    ...extra,
    '',
    ...dartDoc(envelopeDoc(model, 'ack'), '  '),
    '  int? get ack;',
    '',
    ...dartDoc(envelopeDoc(model, 'sentAt'), '  '),
    '  String get sentAt;',
    '',
    '  Map<String, Object?> toJson();',
  ];
  return [
    '',
    '/// 学生端 → 中枢的帧。',
    'sealed class ClientFrame {',
    '  const ClientFrame();',
    '',
    '  /// 按 `type` 解析一帧；不认识的 `type` 返回 null（F 第 5 节：不认识的忽略）。',
    '  /// 协议大版本不对、缺字段、类型或枚举值不对时抛 [FormatException]。',
    '  static ClientFrame? fromJson(Object? json) {',
    `    final m = _object(json, 'ClientFrame');`,
    `    _expectVersion(m, 'ClientFrame');`,
    `    return switch (_field(m, 'type', 'ClientFrame', _asString)) {`,
    ...dispatch(['client']),
    '      _ => null,',
    '    };',
    '  }',
    ...envelopeGetters(['', ...dartDoc(envelopeDoc(model, 'seq'), '  '), '  int get seq;']),
    '}',
    '',
    '/// 中枢 → 学生端的帧：状态事件 [HubEventFrame] 或直接回复 [HubReplyFrame]。',
    'sealed class HubFrame {',
    '  const HubFrame();',
    '',
    '  /// 按 `type` 解析一帧；不认识的 `type` 返回 null（F 第 5 节：不认识的忽略）。',
    '  /// 协议大版本不对、缺字段、类型或枚举值不对时抛 [FormatException]。',
    '  static HubFrame? fromJson(Object? json) {',
    `    final m = _object(json, 'HubFrame');`,
    `    _expectVersion(m, 'HubFrame');`,
    `    return switch (_field(m, 'type', 'HubFrame', _asString)) {`,
    ...dispatch(['hubEvent', 'hubReply']),
    '      _ => null,',
    '    };',
    '  }',
    ...envelopeGetters([]),
    '}',
    '',
    '/// 中枢的状态事件：带 [rev]，学生端只接受 `rev = 上一个 + 1`。',
    'sealed class HubEventFrame extends HubFrame {',
    '  const HubEventFrame();',
    '',
    ...dartDoc(envelopeDoc(model, 'rev'), '  '),
    '  int get rev;',
    '}',
    '',
    '/// 中枢的直接回复（`join.*`、`answer.ack`、`snapshot`、`error`），不带 rev。',
    'sealed class HubReplyFrame extends HubFrame {',
    '  const HubReplyFrame();',
    '}',
    ...typeSet('学生端发出的帧类型。', 'clientFrameTypes', ['client']),
    ...typeSet('中枢的状态事件类型（带 rev）。', 'hubEventFrameTypes', ['hubEvent']),
    ...typeSet('中枢的直接回复类型（不带 rev）。', 'hubReplyFrameTypes', ['hubReply']),
  ];

  function typeSet(doc: string, name: string, roles: Role[]): string[] {
    return [
      '',
      `/// ${doc}`,
      `const Set<String> ${name} = {`,
      ...framesOf(model, roles).map((frame) => `  ${frame.name}.wireType,`),
      '};',
    ];
  }
}

const DART_HELPERS: Readonly<Record<string, string[]>> = {
  _fail: ['Never _fail(String where, String message) => throw FormatException(\'$where: $message\');'],
  _object: [
    'Map<String, Object?> _object(Object? json, String where) {',
    '  if (json is Map<String, Object?>) return json;',
    '  if (json is Map && json.keys.every((key) => key is String)) return json.cast<String, Object?>();',
    "  _fail(where, 'expected an object');",
    '}',
  ],
  _field: [
    'T _field<T>(Map<String, Object?> m, String key, String where, T Function(Object?, String) decode) {',
    "  if (!m.containsKey(key)) _fail(where, 'missing \"$key\"');",
    "  return decode(m[key], '$where.$key');",
    '}',
  ],
  _nullable: [
    'T? _nullable<T>(Map<String, Object?> m, String key, String where, T Function(Object?, String) decode) {',
    "  if (!m.containsKey(key)) _fail(where, 'missing \"$key\"');",
    '  final value = m[key];',
    "  return value == null ? null : decode(value, '$where.$key');",
    '}',
  ],
  _opt: [
    'T? _opt<T>(Map<String, Object?> m, String key, String where, T Function(Object?, String) decode) {',
    '  final value = m[key];',
    "  return value == null ? null : decode(value, '$where.$key');",
    '}',
  ],
  _asString: ["String _asString(Object? value, String where) => value is String ? value : _fail(where, 'expected a string');"],
  _asInt: [
    'int _asInt(Object? value, String where) {',
    '  if (value is int) return value;',
    '  if (value is double && value.isFinite && value == value.truncateToDouble()) return value.toInt();',
    "  _fail(where, 'expected an integer');",
    '}',
  ],
  _asDouble: ["double _asDouble(Object? value, String where) => value is num ? value.toDouble() : _fail(where, 'expected a number');"],
  _asBool: ["bool _asBool(Object? value, String where) => value is bool ? value : _fail(where, 'expected a boolean');"],
  _listOf: [
    'List<T> Function(Object?, String) _listOf<T>(T Function(Object?, String) decode) => (value, where) {',
    "      if (value is! List) _fail(where, 'expected an array');",
    "      return List<T>.unmodifiable(<T>[for (var i = 0; i < value.length; i++) decode(value[i], '$where[$i]')]);",
    '    };',
  ],
  _expectConst: [
    'void _expectConst(Map<String, Object?> m, String key, String expected, String where) {',
    '  final actual = _field(m, key, where, _asString);',
    "  if (actual != expected) _fail('$where.$key', 'expected \"$expected\", got \"$actual\"');",
    '}',
  ],
  _expectVersion: [
    'void _expectVersion(Map<String, Object?> m, String where) {',
    "  if (m['v'] != protocolVersion) _fail('$where.v', 'unsupported protocol version ${m['v']}');",
    '}',
  ],
  _listEquals: [
    'bool _listEquals<T>(List<T>? a, List<T>? b) {',
    '  if (identical(a, b)) return true;',
    '  if (a == null || b == null || a.length != b.length) return false;',
    '  for (var i = 0; i < a.length; i++) {',
    '    if (a[i] != b[i]) return false;',
    '  }',
    '  return true;',
    '}',
  ],
  _listHash: ['int _listHash(List<Object?>? list) => list == null ? 0 : Object.hashAll(list);'],
};

function emitDart(model: Model): string {
  const body: string[] = [];
  for (const name of model.order) {
    const def = model.defs.get(name)!;
    if (def.kind === 'alias') body.push('', ...dartDoc(def.doc, ''), `typedef ${def.name} = String;`);
    if (def.kind === 'enum') body.push(...emitDartEnum(def));
    if (def.kind === 'union') body.push(...emitDartUnion(def));
    if (def.kind === 'object') body.push(...emitDartObject(model, def));
  }
  body.push('', '// ---------- 帧 ----------', ...emitDartFrameBases(model));
  for (const frame of framesOf(model, ['client', 'hubEvent', 'hubReply'])) body.push(...emitDartFrame(model, frame));

  // 只带用到的辅助函数，免得分析器报"没用到"。
  const text = body.join('\n');
  const used = new Set<string>();
  const visit = (name: string): void => {
    if (used.has(name)) return;
    used.add(name);
    const helperText = DART_HELPERS[name]!.join('\n');
    for (const other of Object.keys(DART_HELPERS)) if (other !== name && new RegExp(`\\b${other}\\b`).test(helperText)) visit(other);
  };
  for (const name of Object.keys(DART_HELPERS)) if (new RegExp(`\\b${name}\\b`).test(text)) visit(name);
  const helpers = Object.keys(DART_HELPERS)
    .filter((name) => used.has(name))
    .flatMap((name) => ['', ...DART_HELPERS[name]!]);

  return [
    ...HEADER_NOTE.map((line) => `// ${line}`),
    '// dart format off',
    '',
    '/// 帧里的协议大版本 `v`。',
    'const int protocolVersion = 1;',
    '',
    '/// 生成时 AsyncAPI 文件的 info.version。',
    `const String specVersion = '${model.specVersion}';`,
    text,
    '',
    '// ---------- 解析用的小工具 ----------',
    ...helpers,
    '',
  ].join('\n');
}

// ---------------------------------------------------------------------------
// 入口
// ---------------------------------------------------------------------------

export const PACKAGE_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..');

/** 生成全部文件：键是相对 packages/classroom-protocol 的路径。 */
export function generateAll(root: string = PACKAGE_ROOT): Map<string, string> {
  const spec = parse(readFileSync(resolve(root, SPEC_FILE), 'utf8')) as Json;
  const model = buildModel(asObject(spec, SPEC_FILE));
  return new Map([
    [OUT_TS_TYPES, emitTs(model)],
    [OUT_TS_SCHEMA, emitSchema(model)],
    [OUT_DART, emitDart(model)],
  ]);
}

/** 和仓库里的文件比，返回不一样的文件。 */
export function staleFiles(root: string = PACKAGE_ROOT): string[] {
  const stale: string[] = [];
  for (const [file, content] of generateAll(root)) {
    const path = resolve(root, file);
    if (!existsSync(path) || readFileSync(path, 'utf8') !== content) stale.push(file);
  }
  return stale;
}

function main(argv: readonly string[]): number {
  if (argv.includes('--check')) {
    const stale = staleFiles();
    if (stale.length > 0) {
      console.error(`生成的文件过期了，在 packages/classroom-protocol/ts 下运行 npm run gen：\n  ${stale.join('\n  ')}`);
      return 1;
    }
    console.log('生成的文件是最新的');
    return 0;
  }
  for (const [file, content] of generateAll()) {
    const path = resolve(PACKAGE_ROOT, file);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, content);
    console.log(`wrote ${file}`);
  }
  return 0;
}

if (process.argv[1] !== undefined && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main(process.argv.slice(2));
}
