/// Núcleo de Cobro. Los módulos solo importan este paquete; nunca a otro módulo.
library;

export 'src/auditoria/api_auditoria.dart';
export 'src/auth/auth_provider.dart';
export 'src/auth/cliente_api.dart';
export 'src/auth/servicio_auth.dart';
export 'src/auth/sesion.dart';
export 'src/config/build_config.dart';
export 'src/contracts/clientes_contract.dart';
export 'src/contracts/revision_contract.dart';
export 'src/modules/app_module.dart';
export 'src/modules/registro_modulos.dart';
export 'src/providers.dart';
export 'src/storage/base_local.dart' show BaseLocal, OutboxData;
export 'src/storage/boveda_local.dart';
export 'src/storage/secret_store.dart';
export 'src/sync/motor_sync.dart';
export 'src/textos/textos_core.dart';
export 'src/theme/analisis.dart';
export 'src/theme/barra_sistema.dart';
export 'src/theme/cobro_theme.dart';
export 'src/theme/componentes.dart';
export 'src/theme/componentes_datos.dart';
export 'src/theme/contactos.dart';
export 'src/theme/flujo.dart';
export 'src/theme/hojas.dart';
export 'src/theme/lista.dart';
export 'src/theme/tokens.dart';
