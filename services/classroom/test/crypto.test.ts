import { inflateSync } from 'node:zlib';
import { describe, expect, it } from 'vitest';
import { MediaStorage, signCosUrl } from '../src/crypto/cos.js';
import { hashPassword, signJwt, verifyJwt, verifyPassword } from '../src/crypto/jwt.js';
import { generateTrtcUserSig, issueTrtcCredentials } from '../src/crypto/trtc.js';

describe('crypto & Tencent Cloud adapters', () => {
  const secret = 'test-jwt-secret-must-be-at-least-32-chars-long';

  it('signs and verifies unified HS256 JWTs and rejects tampering or expiry', () => {
    const token = signJwt(
      {
        sub: 'usr_1',
        username: 'teacher1',
        name: '张老师',
        role: 'teacher',
        schoolId: 'sch_1',
        classIds: ['cls_1'],
      },
      secret,
      900,
      1_700_000_000,
    );
    const claims = verifyJwt(token, secret, 1_700_000_100);
    expect(claims?.sub).toBe('usr_1');
    expect(claims?.role).toBe('teacher');
    expect(verifyJwt(token, secret, 1_700_000_901)).toBeUndefined();
    expect(verifyJwt(`${token}x`, secret, 1_700_000_100)).toBeUndefined();
    expect(verifyJwt(token, 'other-secret-at-least-32-characters-long', 1_700_000_100)).toBeUndefined();
  });

  it('hashes and verifies scrypt passwords', () => {
    const hash = hashPassword('classroom-pass-123');
    expect(verifyPassword('classroom-pass-123', hash)).toBe(true);
    expect(verifyPassword('wrong-pass', hash)).toBe(false);
  });

  it('generates valid Tencent Cloud COS V5 presigned URLs and respects CDN base', () => {
    const cos = {
      bucket: 'aiclass-1250000000',
      region: 'ap-guangzhou',
      secretId: 'AKIDtest123456',
      secretKey: 'SecretKeyTest123456',
      cdnBase: 'https://cdn.aiclass.test',
    };
    const putUrl = new URL(
      signCosUrl(cos, 'PUT', 'figures/usr_1/a.png', {
        expireSeconds: 300,
        contentType: 'image/png',
        nowSeconds: 1_700_000_000,
      }),
    );
    expect(putUrl.hostname).toBe('aiclass-1250000000.cos.ap-guangzhou.myqcloud.com');
    expect(putUrl.searchParams.get('q-sign-algorithm')).toBe('sha1');
    expect(putUrl.searchParams.get('q-ak')).toBe('AKIDtest123456');
    expect(putUrl.searchParams.get('q-key-time')).toBe('1700000000;1700000300');
    expect(putUrl.searchParams.get('q-header-list')).toBe('content-type;host');
    expect(putUrl.searchParams.get('q-signature')).toMatch(/^[0-9a-f]{40}$/);

    const storage = new MediaStorage({ cos, publicOrigin: 'https://api.aiclass.test', localDir: '/tmp/unused' });
    const presigned = storage.presignUpload('figures', 'image/png', 'usr_1', 1_700_000_000);
    expect(presigned?.mode).toBe('cos');
    expect(presigned?.readUrl.startsWith('https://cdn.aiclass.test/figures/usr_1/')).toBe(true);
  });

  it('generates valid Tencent Cloud TRTC TLSSigAPIv2 userSig', () => {
    const cfg = { sdkAppId: 1400000001, secretKey: 'trtc-secret-key-for-testing', expireSeconds: 7200 };
    const sig = generateTrtcUserSig(cfg, 'usr_teacher_1', 1_700_000_000);
    const stdB64 = sig.replace(/\*/g, '+').replace(/-/g, '/').replace(/_/g, '=');
    const inflated = JSON.parse(inflateSync(Buffer.from(stdB64, 'base64')).toString('utf8')) as Record<
      string,
      unknown
    >;
    expect(inflated['TLS.ver']).toBe('2.0');
    expect(inflated['TLS.identifier']).toBe('usr_teacher_1');
    expect(inflated['TLS.sdkappid']).toBe(1400000001);
    expect(inflated['TLS.expire']).toBe(7200);
    expect(typeof inflated['TLS.sig']).toBe('string');

    const creds = issueTrtcCredentials(cfg, 'rm_abc', 'usr_teacher_1', 'anchor', 1_700_000_000);
    expect(creds.enabled).toBe(true);
    expect(creds.role).toBe('anchor');
    expect(creds.strRoomId).toBe('rm_abc');
  });
});
