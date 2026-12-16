/// Textos de la UI del core y de la shell, en español y centralizados.
/// Cada módulo tiene su propio archivo de textos; ningún widget lleva strings sueltos.
abstract final class TextosCore {
  static const iniciarSesion = 'Iniciar sesión';
  static const usuario = 'Usuario';
  static const contrasena = 'Contraseña';
  static const entrar = 'Entrar';
  static const cerrarSesion = 'Cerrar sesión';
  static const campoObligatorio = 'Campo obligatorio';
  static const credencialesInvalidas = 'Usuario o contraseña incorrectos';
  static const demasiadosIntentos = 'Demasiados intentos. Espera un momento.';
  static const sinConexion = 'No se pudo conectar con el servidor';
  static const errorInesperado = 'Ocurrió un error inesperado';
  static const sesionExpirada = 'Tu sesión expiró. Inicia sesión de nuevo.';
  static const dispositivoRevocado =
      'Este dispositivo fue revocado. Los datos locales se borraron. Inicia sesión de nuevo.';
  static const inicio = 'Inicio';
  static const menu = 'Menú';
  static const sinModulos = 'No tienes módulos disponibles.';
  static const errorConfiguracion = 'Error de configuración de módulos';
  static const errorConfiguracionDetalle =
      'Este build tiene módulos incompatibles. Regenera el build con tools/build_client.';
  static const cargando = 'Cargando…';
  static const sincronizar = 'Sincronizar';
  static const paginaNoEncontrada = 'Página no encontrada';
  static const volverAlInicio = 'Volver al inicio';
  static const volver = 'Volver';
  static const cerrar = 'Cerrar';
  static const cancelar = 'Cancelar';
  static const arrastrarParaCerrar = 'Arrastra hacia abajo para cerrar';
  static String bienvenida(String nombre) => 'Hola, $nombre';
  static String rol(String rol) => 'Rol: $rol';
}
