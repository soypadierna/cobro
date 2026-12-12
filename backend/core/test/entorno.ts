// Carga infra/.env y apunta al PostgreSQL de desarrollo (docker-compose.dev.yml).
import { existsSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

const envFile = resolve(import.meta.dirname, '../../../infra/.env');
if (!existsSync(envFile)) {
  throw new Error('Falta infra/.env (copia infra/.env.example) y levanta: docker compose -f docker-compose.yml -f docker-compose.dev.yml up -d');
}
process.loadEnvFile(envFile);
process.env.NODE_ENV = 'test';
process.env.PG_HOST = '127.0.0.1';
process.env.PG_PORT = process.env.PG_DEV_PORT ?? '55432';
process.env.DATA_DIR = mkdtempSync(join(tmpdir(), 'cobro-data-'));
