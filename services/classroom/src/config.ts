export interface CosConfig {
  readonly bucket: string;
  readonly region: string;
  readonly secretId: string;
  readonly secretKey: string;
  readonly cdnBase?: string;
}

export interface TrtcConfig {
  readonly sdkAppId: number;
  readonly secretKey: string;
  readonly expireSeconds: number;
}

export interface ServiceConfig {
  readonly host: string;
  readonly port: number;
  readonly publicOrigin: string;
  readonly jwtSecret: string;
  readonly accessTokenTtlSeconds: number;
  readonly refreshTokenTtlSeconds: number;
  readonly databaseUrl?: string;
  readonly dataDir: string;
  readonly cos?: CosConfig;
  readonly trtc?: TrtcConfig;
  readonly bootstrapTeacherUsername?: string;
  readonly bootstrapTeacherPassword?: string;
  readonly bootstrapTeacherName?: string;
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): ServiceConfig {
  const jwtSecret = env['AICLASS_JWT_SECRET']?.trim() ?? '';
  if (jwtSecret.length < 32) {
    throw new Error('AICLASS_JWT_SECRET must be at least 32 characters');
  }
  const port = Number(env['AICLASS_CLASSROOM_PORT'] ?? '8789');
  if (!Number.isInteger(port) || port < 0 || port > 65535) {
    throw new Error('AICLASS_CLASSROOM_PORT must be a valid TCP port');
  }
  const publicOrigin = (env['AICLASS_CLASSROOM_ORIGIN'] ?? `http://127.0.0.1:${port}`).replace(/\/+$/, '');
  const cosBucket = env['COS_BUCKET']?.trim();
  const cosRegion = env['COS_REGION']?.trim();
  const cosSecretId = env['COS_SECRET_ID']?.trim();
  const cosSecretKey = env['COS_SECRET_KEY']?.trim();
  const cosCdnBase = env['COS_CDN_BASE']?.trim();
  const cos: CosConfig | undefined =
    cosBucket && cosRegion && cosSecretId && cosSecretKey
      ? {
          bucket: cosBucket,
          region: cosRegion,
          secretId: cosSecretId,
          secretKey: cosSecretKey,
          ...(cosCdnBase ? { cdnBase: cosCdnBase.replace(/\/+$/, '') } : {}),
        }
      : undefined;

  const trtcAppRaw = env['TRTC_SDK_APP_ID']?.trim();
  const trtcKey = env['TRTC_SDK_SECRET_KEY']?.trim();
  const trtc: TrtcConfig | undefined =
    trtcAppRaw && trtcKey && /^\d+$/.test(trtcAppRaw)
      ? {
          sdkAppId: Number(trtcAppRaw),
          secretKey: trtcKey,
          expireSeconds: Number(env['TRTC_EXPIRE_SECONDS'] ?? '7200'),
        }
      : undefined;

  const databaseUrl = env['DATABASE_URL']?.trim();
  const bootstrapTeacherUsername = env['BOOTSTRAP_TEACHER_USERNAME']?.trim();
  const bootstrapTeacherPassword = env['BOOTSTRAP_TEACHER_PASSWORD']?.trim();
  const bootstrapTeacherName = env['BOOTSTRAP_TEACHER_NAME']?.trim();

  return {
    host: env['AICLASS_CLASSROOM_HOST']?.trim() || '0.0.0.0',
    port,
    publicOrigin,
    jwtSecret,
    accessTokenTtlSeconds: Number(env['AICLASS_JWT_TTL_SECONDS'] ?? '900'),
    refreshTokenTtlSeconds: Number(env['AICLASS_REFRESH_TTL_SECONDS'] ?? String(30 * 24 * 3600)),
    ...(databaseUrl ? { databaseUrl } : {}),
    dataDir: env['AICLASS_CLASSROOM_DATA_DIR']?.trim() || '/tmp/aiclass-classroom-v2',
    ...(cos ? { cos } : {}),
    ...(trtc ? { trtc } : {}),
    ...(bootstrapTeacherUsername ? { bootstrapTeacherUsername } : {}),
    ...(bootstrapTeacherPassword ? { bootstrapTeacherPassword } : {}),
    ...(bootstrapTeacherName ? { bootstrapTeacherName } : {}),
  };
}
