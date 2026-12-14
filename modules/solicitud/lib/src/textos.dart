/// Textos del módulo solicitud (es-CO).
abstract final class TextosSolicitud {
  static const menu = 'Solicitudes';
  static const misSolicitudes = 'Solicitudes';
  static const misSolicitudesDetalle = 'Las que creaste y su estado';
  static const nueva = 'Nueva solicitud';
  static const corregir = 'Corregir solicitud';
  static const sinSolicitudes = 'Aún no has creado solicitudes';
  static const clienteNuevo = 'Cliente nuevo';
  static const clienteExistente = 'Cliente existente';
  static const cedulaCliente = 'Cédula del cliente';
  static const buscar = 'Buscar';
  static const clienteNoEncontrado = 'No hay un cliente con esa cédula';
  static String clienteEncontrado(String nombre) => 'Cliente: $nombre';
  static const agregarDocumentos = 'Agregar documentos';
  static const agregarDocumento = 'Agregar documento';
  static const documentosCompletos = 'Documentos requeridos completos';
  static String faltan(List<String> tipos) => 'Faltan: ${tipos.join(', ')}';
  static const tomarFoto = 'Tomar foto';
  static const tomarFotoDetalle = 'Escanea el documento con la cámara';
  static const elegirImagen = 'Elegir imagen';
  static const elegirImagenDetalle = 'Desde los archivos del equipo';
  static const tipoDocumento = 'Tipo de documento';
  static const quitar = 'Quitar';
  static const procesando = 'Procesando imagen…';
  static const leyendo = 'Leyendo el documento…';
  static const datosSolicitante = 'Datos del solicitante';
  static const datosAyuda = 'Se llenan con la lectura del documento. Revísalos.';
  static const cedula = 'Cédula';
  static const nombres = 'Nombres';
  static const apellidos = 'Apellidos';
  static const fechaNacimiento = 'Fecha de nacimiento (DD/MM/AAAA)';
  static const datoDudoso = 'Lectura dudosa: confirma este dato';
  static const nombreSeparado = 'Verifica cómo se separaron nombres y apellidos';
  static const confirmoDatos = 'Confirmo que los datos coinciden con el documento';
  static const credito = 'Crédito';
  static const monto = 'Monto solicitado';
  static String rangoMonto(String min, String max) => 'Entre $min y $max';
  static const metodo = 'Método de desembolso';
  static const fiador = 'Fiador';
  static const ninguno = 'Ninguno';
  static const buscarFiador = 'Buscar fiador';
  static const cedulaFiador = 'Cédula del fiador';
  static const usarFiador = 'Usar como fiador';
  static const quitarFiador = 'Sin fiador';
  static const fiadorApto = 'Apto para ser fiador';
  static const fiadorEnMora = 'El fiador está en mora';
  static String fiadorMaximo(int n) => 'El fiador ya tiene $n fiadurías activas (máximo alcanzado)';
  static const nota = 'Nota (opcional)';
  static const consentimiento =
      'El solicitante autoriza el tratamiento de sus datos personales y la consulta de su información '
      'para estudiar esta solicitud de crédito.';
  static const enviar = 'Enviar a revisión';
  static const reenviar = 'Reenviar a revisión';
  static const enviada = 'Solicitud enviada a revisión';
  static const pendienteEnvio = 'Sin conexión: se enviará al sincronizar';
  static const errorImagen = 'No se pudo procesar la imagen';
  static const errorLectura = 'No se pudo leer el documento; escribe los datos';
  static const montoSolicitado = 'Monto solicitado';
  static const montoAprobado = 'Monto aprobado';
  static const motivo = 'Motivo';
  static const documentos = 'Documentos';
  static const corregirYReenviar = 'Corregir y reenviar';
  static const historial = 'Historial';

  static const estados = {
    'borrador': 'Borrador',
    'pendiente_envio': 'Pendiente de envío',
    'error_envio': 'No se pudo enviar',
    'enviada': 'Enviada',
    'en_revision': 'En revisión',
    'aprobada': 'Aprobada',
    'rechazada': 'Rechazada',
    'devuelta': 'Devuelta',
  };

  static const tiposDocumento = {
    'cedula_frente': 'Cédula (frente)',
    'cedula_reverso': 'Cédula (reverso)',
    'comprobante_ingresos': 'Comprobante de ingresos',
    'recibo_servicio': 'Recibo de servicio',
    'foto_negocio': 'Foto del negocio',
    'otro': 'Otro',
  };
  static String tipo(String t) => tiposDocumento[t] ?? t;
  static String estado(String e) => estados[e] ?? e;

  /// Título de una solicitud creada en otro equipo: el pull no trae datos personales.
  static String solicitudDel(String fecha) => 'Solicitud del $fecha';
}

/// Versión del texto de consentimiento: se guarda con la fecha en cada solicitud.
const versionConsentimiento = 'co-2026-12';
