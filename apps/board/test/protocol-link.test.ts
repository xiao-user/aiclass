import { CLIENT_FRAME_TYPES, FRAME_SCHEMA_NAMES, PROTOCOL_VERSION, classroomSchema } from '@aiclass/classroom-protocol';
import { describe, expect, it } from 'vitest';

describe('协议包', () => {
  it('大屏端直接引用协议包的源码（不用先编译）', () => {
    expect(PROTOCOL_VERSION).toBe(1);
    expect(CLIENT_FRAME_TYPES).toContain('answer.submit');
    expect(classroomSchema.definitions[FRAME_SCHEMA_NAMES['item.opened']]).toBeDefined();
  });
});
