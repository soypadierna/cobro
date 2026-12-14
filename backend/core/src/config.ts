import { z } from 'zod';

const secreto = z.string().min(32, 'debe tener al menos 32 caracteres');

/** Variables comunes a la API y al migrador. */
const base = {
  NODE_ENV: z.enum(['development', 'production', 'test']).default('development'),
  COBRO_PAIS: z.string().min(2),
  PG_HOST: z.string().default('127.0.0.1'),
  PG_PORT: z.coerce.number().int().positive().default(5432),
  CONTROL_DB: z.string().default('cobro_control'),
  TENANT_DB_PASSWORD_SECRET: secreto,
};

/**
 * Configuración de la API en runtime. NO incluye credenciales de superusuario ni del
 * migrador (ADR-014): la API solo usa el rol de control (lectura) y el rol de cada cliente.
 */
const esquemaApi = z.object({
  ...base,
  /** desarrollo | produccion. En produccion se apagan las rutas de simulación de los mocks. */
  COBRO_ENTORNO: z.enum(['desarrollo', 'produccion']).default('produccion'),
  PORT: z.coerce.number().int().positive().default(3000),
  JWT_SECRET: secreto,
  JWT_ISSUER: z.string().default('cobro'),
  ACCESS_TOKEN_TTL_SECONDS: z.coerce.number().int().positive().default(900),
  REFRESH_TOKEN_TTL_DAYS: z.coerce.number().int().positive().default(30),
  LOGIN_RATE_MAX: z.coerce.number().int().positive().default(5),
  LOGIN_RATE_WINDOW: z.string().default('1 minute'),
  DATA_DIR: z.string().default('/data'),
  MAX_UPLOAD_BYTES: z.coerce.number().int().positive().default(15 * 1024 * 1024),
  RETENCION_ANIOS: z.coerce.number().int().positive().default(5),
  /** Secreto del que se derivan (HKDF) las llaves de cifrado de campos de cada cliente (ADR-016). */
  CAMPOS_SECRET: secreto,
  /** Servicio OCR interno (red docker "interna"); nunca expuesto. */
  OCR_URL: z.url().default('http://ocr:8080'),
});

/** Configuración del migrador (comando aparte: migrar, crear-cliente, actualizar-cliente). */
const esquemaMigrador = z.object({
  ...base,
  MIGRADOR_USER: z.string().min(1),
  MIGRADOR_PASSWORD: z.string().min(16, 'debe tener al menos 16 caracteres'),
  /** Carpeta con clients/<slug>.yaml. */
  CLIENTES_DIR: z.string().default('/clients'),
});

export type Config = z.infer<typeof esquemaApi>;
export type ConfigMigrador = z.infer<typeof esquemaMigrador>;
/** Lo mínimo para conectarse a PostgreSQL con los roles derivados. */
export type ConfigBase = Pick<Config, 'NODE_ENV' | 'COBRO_PAIS' | 'PG_HOST' | 'PG_PORT' | 'CONTROL_DB' | 'TENANT_DB_PASSWORD_SECRET'>;

function cargar<T extends z.ZodType>(esquema: T, env: NodeJS.ProcessEnv): z.infer<T> {
  const r = esquema.safeParse(env);
  if (!r.success) {
    const campos = r.error.issues.map((i) => `${i.path.join('.')}: ${i.message}`).join('; ');
    throw new Error(`Configuración inválida: ${campos}`);
  }
  return r.data;
}

/** Lee y valida la configuración de la API. Nunca imprime los valores (pueden ser secretos). */
export function cargarConfig(env: NodeJS.ProcessEnv = process.env): Config {
  return cargar(esquemaApi, env);
}

/** Lee y valida la configuración del migrador. */
export function cargarConfigMigrador(env: NodeJS.ProcessEnv = process.env): ConfigMigrador {
  return cargar(esquemaMigrador, env);
}
