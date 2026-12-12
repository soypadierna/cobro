/** Lista (sin borrar) los registros con más de RETENCION_ANIOS años sin interacción. */
import { cargarConfig } from '../config.js';
import { listarVencidos } from '../retencion/listar.js';

const cfg = cargarConfig();
const r = await listarVencidos(cfg);
if (r.length === 0) console.log(`Sin registros con más de ${cfg.RETENCION_ANIOS} años sin interacción.`);
for (const c of r) console.log(`${c.tenant}\t${c.tabla}\t${c.registros}`);
