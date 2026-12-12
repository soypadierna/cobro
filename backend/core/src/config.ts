import { z } from 'zod';

const secreto = z.string().min(32, 'debe tener al menos 32 caracteres');

const esquema = z.object({
  NODE_ENV: z.enum(['development', 'production', 'test']).default('development'),
  PORT: z.coerce.number().int().positive().default(3000),
  COBRO_PAIS: z.string().min(2),
  PG_HOST: z.string().default('127.0.0.1'),
  PG_PORT: z.coerce.number().int().positive().default(5432),
  POSTGRES_USER: z.string().min(1),
  POSTGRES_PASSWORD: z.string().min(1),
  POSTGRES_DB: z.string().default('cobro_control'),
  TENANT_DB_PASSWORD_SECRET: secreto,
  JWT_SECRET: secreto,
  JWT_ISSUER: z.string().default('cobro'),
  ACCESS_TOKEN_TTL_SECONDS: z.coerce.number().int().positive().default(900),
  REFRESH_TOKEN_TTL_DAYS: z.coerce.number().int().positive().default(30),
  LOGIN_RATE_MAX: z.coerce.number().int().positive().default(5),
  LOGIN_RATE_WINDOW: z.string().default('1 minute'),
  DATA_DIR: z.string().default('/data'),
  MAX_UPLOAD_BYTES: z.coerce.number().int().positive().default(15 * 1024 * 1024),
  RETENCION_ANIOS: z.coerce.number().int().positive().default(5),
});

export type Config = z.infer<typeof esquema>;

/** Lee y valida la configuración. Nunca imprime los valores (pueden ser secretos). */
export function cargarConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const r = esquema.safeParse(env);
  if (!r.success) {
    const campos = r.error.issues.map((i) => `${i.path.join('.')}: ${i.message}`).join('; ');
    throw new Error(`Configuración inválida: ${campos}`);
  }
  return r.data;
}
