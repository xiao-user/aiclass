import { startCloudClassroom } from '../src/main/hub/cloud';

const archiveUrl = process.env['AICLASS_CLASSROOM_ARCHIVE_URL'];
const archiveToken = process.env['AICLASS_CLASSROOM_ARCHIVE_TOKEN'];
if (Boolean(archiveUrl) !== Boolean(archiveToken)) throw new Error('课堂归档需要网关地址及独立服务端凭据');

const hub = await startCloudClassroom({
  root: process.env['AICLASS_CLASSROOM_DATA_DIR'] ?? './classroom-data',
  origin: process.env['AICLASS_CLASSROOM_ORIGIN'] ?? '',
  teacherToken: process.env['AICLASS_CLASSROOM_TEACHER_TOKEN'] ?? '',
  storageKey: Buffer.from(process.env['AICLASS_CLASSROOM_STORAGE_KEY'] ?? '', 'hex'),
  port: Number(process.env['AICLASS_CLASSROOM_PORT'] ?? 8789),
  ...(process.env['AICLASS_CLASSROOM_HOST'] === undefined ? {} : { host: process.env['AICLASS_CLASSROOM_HOST'] }),
  ...(archiveUrl && archiveToken ? { archiveGateway: { url: archiveUrl, token: archiveToken } } : {}),
});

console.log(`Classroom service listening on port ${hub.port}`);
const close = () => void hub.close();
process.once('SIGINT', close);
process.once('SIGTERM', close);
