// 课堂协议 classroom/1。类型和 schema 都由 spec/classroom-v1.asyncapi.yaml 生成（npm run gen），不要手改 generated/。
export * from './generated/types.ts';
export { CLASSROOM_SCHEMA_ID, classroomSchema } from './generated/schema.ts';
export type { ClassroomSchemaDocument } from './generated/schema.ts';
