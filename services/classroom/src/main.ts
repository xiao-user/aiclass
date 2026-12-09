import { loadConfig } from './config.js';
import { PostgresRepository } from './db/postgres.js';
import { MemoryRepository } from './db/repository.js';
import { startClassroomServer } from './http/server.js';

async function main(): Promise<void> {
  const config = loadConfig();
  const repo = config.databaseUrl ? new PostgresRepository(config.databaseUrl) : new MemoryRepository();
  const handle = await startClassroomServer(config, repo);

  const shutdown = () => {
    void handle.close().finally(() => process.exit(0));
  };
  process.on('SIGINT', shutdown);
  process.on('SIGTERM', shutdown);
}

main().catch((error: unknown) => {
  console.error(error);
  process.exit(1);
});
