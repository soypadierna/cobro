/// Textos del módulo solicitud (es-CO).
abstract final class TextosSolicitud {
  static const menu = 'Solicitudes';
  static const misSolicitudes = 'Solicitudes';
  static const misSolicitudesDetalle = 'Las que creaste y su estado';
  static const nueva = 'Nueva solicitud';
  static const corregir = 'Corregir solicitud';
  static const sinSolicitudes = 'Aún no has creado solicitudes';
  static const buscar = 'Buscar';
  static const clienteNoEncontrado = 'No hay un cliente con esa cédula';
  static const yaEsCliente = 'Esta cédula ya está registrada como cliente';
  static const subirImagenes = 'Subir imágenes';
  static const cedulaAmbosLados = 'Cédula por ambos lados';
  static const dimexFrente = 'DIMEX: solo el frente';
  static const documento = 'Documento';
  static const identificaciones = {'cedula': 'Cédula', 'dimex': 'DIMEX'};
  static String identificacion(String t) => identificaciones[t] ?? t;
  static String numeroIdentificacion(String t) => t == 'dimex' ? 'Número de DIMEX' : cedula;
  static const numeroInvalido = 'Número inválido para este documento';
  static const agregarDocumento = 'Agregar imagen';
  static String faltan(List<String> tipos) => 'Falta: ${tipos.join(', ')}';
  static const tituloCedula = 'Cédula';
  static String quitarImagen(String etiqueta) => 'Quitar imagen $etiqueta';
  static const tomarFoto = 'Tomar foto';
  static const tomarFotoDetalle = 'Escanea el documento con la cámara';
  static const elegirImagen = 'Elegir imágenes';
  static const elegirImagenDetalle = 'Desde los archivos del equipo';
  static const tipoDocumento = 'Tipo de documento';
  static const revisaFoto = 'Revisa la foto';
  static const revisaFotoDetalle = 'El documento debe verse completo, derecho y nítido.';
  static const documentoNoDetectado = 'No encontramos el documento';
  static const documentoNoDetectadoDetalle =
      'Toma la foto de nuevo con el documento completo, sobre una superficie lisa y con buena luz.';
  static const fotoPreparada = 'Foto del documento recortada';
  static const usar = 'Usar';
  static const tomarDeNuevo = 'Tomar de nuevo';
  static const elegirOtra = 'Elegir otra';
  static const elegirOtras = 'Elegir otras';
  static const revisaFotos = 'Revisa las fotos';
  static const documentoNoDetectadoEn = 'En una de las fotos no encontramos el documento';
  static const sinDocumento = 'Sin documento';
  static String ladoRepetido(String lado) => 'Las dos imágenes son del $lado';
  static const reemplazaUna = 'Quita una y agrega la del otro lado';
  static const noReconocido = 'No reconocimos el documento, toma la foto de nuevo';
  static const noCoinciden = 'Las imágenes no son del mismo documento';
  static const quitaLaQueNo = 'Quita la que no corresponde y agrega la correcta';
  static const ladosNombre = {'frente': 'frente', 'reverso': 'reverso'};
  static const preparando = 'Preparando la foto…';
  static const errorPreparar = 'No se pudo preparar la foto. Revisa la conexión e intenta de nuevo.';
  static const quitar = 'Quitar';
  static const leyendo = 'Leyendo…';
  static String pasoDe(int paso, int total) => 'Paso $paso de $total';
  static const continuar = 'Continuar';
  static const solicitudActiva = 'Esta cédula ya tiene una solicitud en curso';
  // Pasos reales del análisis (P6): se muestran mientras ocurren, sin tiempos inventados.
  static const detectandoDocumento = 'Detectando documento…';
  static const leyendoCodigo = 'Leyendo código de barras…';
  static const leyendoTexto = 'Leyendo el texto…';
  static const leyendoCodigoYTexto = 'Leyendo código de barras y texto…';
  static const buscandoRostro = 'Buscando el rostro…';
  static const extrayendoDatos = 'Extrayendo datos…';
  static const verificandoCoincidencias = 'Verificando coincidencias…';
  static const lecturaCorrecta = 'Lectura correcta';
  static const datosRevisados = 'Datos revisados';
  static const lecturaFallida = 'No se pudo leer';
  static const confirmaDatos = 'Confirma que coinciden con la cédula';
  static String revisa(List<String> campos) => 'Revisa ${_lista(campos)}';
  static const camposRevisar = {
    'cedula': 'el número de cédula',
    'nombres': 'los nombres',
    'apellidos': 'los apellidos',
    'fechaNacimiento': 'la fecha de nacimiento',
  };
  static String _lista(List<String> x) =>
      x.length <= 1 ? x.join() : '${x.sublist(0, x.length - 1).join(', ')} y ${x.last}';
  static const completaDatos = 'Datos del cliente';
  static const desplegarDatos = 'Desplegar datos';
  static const plegarDatos = 'Plegar datos';
  static const cedula = 'Número de cédula';
  static const nombres = 'Nombres';
  static const apellidos = 'Apellidos';
  static const nacimiento = 'Nacimiento';
  static const listo = 'Listo';
  static const paisTelefono = 'País del teléfono';
  static const telefonoInvalido = 'Número inválido para este país';
  static const paises = {'CO': 'Colombia', 'CR': 'Costa Rica'};
  static const monto = 'Monto solicitado';
  static String rangoMonto(String min, String max) => 'Debe estar entre $min y $max';
  static const metodo = 'Método';
  static const fiador = 'Fiador';
  static const fiadores = 'Fiadores';
  static const ninguno = 'Ninguno';
  static const buscarFiador = 'Buscar fiador';
  static const cedulaFiador = 'Cédula del fiador';
  static const usarFiador = 'Usar como fiador';
  static const quitarFiador = 'Sin fiador';
  static const fiadorApto = 'Apto para ser fiador';
  static const fiadorEnMora = 'El fiador está en mora';
  static String fiadorMaximo(int n) => 'El fiador ya tiene $n fiadurías activas (máximo alcanzado)';
  static const consentimiento =
      'El solicitante autoriza el tratamiento de sus datos personales y la consulta de su información '
      'para estudiar esta solicitud de crédito.';
  static const enviar = 'Enviar a revisión';
  static const reenviar = 'Reenviar a revisión';
  static const enviada = 'Solicitud enviada a revisión';
  static const pendienteEnvio = 'Sin conexión: se enviará al sincronizar';
  static const errorImagen = 'No se pudo procesar la imagen';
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

  /// Etiqueta corta en la miniatura (debajo del título "Cédula").
  static String tipoCorto(String t) => switch (t) {
    'cedula_frente' => 'Frente',
    'cedula_reverso' => 'Reverso',
    _ => tipo(t),
  };
  static String estado(String e) => estados[e] ?? e;

  // ---------------------------------------------------------------- rediseño (modal de inicio, vista previa)
  static const inicioSubtitulo = 'Cédula por ambos lados';
  static const seleccionarFotos = 'Seleccionar fotos';
  static String hasta(int n) => 'Hasta $n';
  static const inicioLegal = 'Con la cámara, la foto se toma sola cuando la cédula se ve nítida.';
  static const fotoOriginal = 'Foto del documento tal como se tomó';
  static String tituloLado(String identificacion, String lado) =>
      '${lado == 'reverso' ? 'Reverso' : 'Frente'} de ${identificacion == 'dimex' ? 'DIMEX' : 'cédula'}';
  // Etapas reales de la preparación y la lectura.
  static const leyendoDatos = 'Leyendo datos…';
  static const verReverso = 'Ver reverso';
  static const verFrente = 'Ver frente';
  // TODO(diseño): sin diseño para repetir una foto ni para pedir el lado que falta.

  // ---------------------------------------------------------------- rediseño (pasos 1 y 2, fiador, nota)
  static const numero = 'Número';
  static const anadirFiador = 'Añadir fiador';
  static const anadirOtroFiador = 'Añadir otro fiador';
  static String quitarFiadorDe(String nombre) => 'Quitar a $nombre como fiador';
  static const buscarFiadorPista = 'Buscar por nombre o cédula';
  static const crearFiador = 'Crear fiador nuevo';
  // TODO(diseño): sin diseño para crear un fiador nuevo ni para la búsqueda sin resultados.
  static const crearFiadorNoDisponible = 'Crear un fiador nuevo todavía no está disponible.';
  static const sinResultados = 'No hay clientes que coincidan con la búsqueda.';
  static const apto = 'Apto';
  static const enMora = 'En mora';
  static String fiadurias(int n) => n == 1 ? '1 fiaduría' : '$n fiadurías';

  // ---------------------------------------------------------------- escaneo (13, ADR-026)
  static const cerrarEscaneo = 'Cerrar el escaneo';
  static const camara = 'Cámara';
  static const acercaCedula = 'Acerca la cédula';
  static const masLuz = 'Más luz, evita reflejos';
  static const mantenQuieto = 'Mantén quieto…';
  // TODO(diseño): guías sin diseño (tarjeta inclinada o demasiado cerca).
  static const enderezaCedula = 'Endereza la cédula';
  static const alejaCedula = 'Aleja un poco la cédula';
  static const frenteListo = 'Frente listo';
  static const reversoListo = 'Reverso listo';
  static const volteaCedula = 'Ahora voltea la cédula';
  static const leyendoDatosTitulo = 'Leyendo datos';
  static const comparando = 'Comparando frente y reverso…';
  static const acercaCamara = 'Acerca la cámara';
  static String faltaLeer(String campo) => 'Falta leer ${camposRevisar[campo] ?? campo}';
  static String faltaLeerDel(String campo, String lado) => '${faltaLeer(campo)} del $lado';
  static const leyendoImagenes = 'Leyendo imágenes';
  static const recortandoYLeyendo = 'Recortando y leyendo datos…';
  static String subeOtro(String lado) => 'Sube otro $lado';
  static String subeEl(String lado) => 'Sube el $lado';
  static String falta(String lado) => 'Falta el $lado';
  static const seVeBorroso = 'Este se ve borroso';
  static const noEsMismoDocumento = 'No es del mismo documento';
  static String sonDelMismoLado(String lado) => 'Las dos son del $lado';
  static const elegirOtraImagen = 'Elegir otra imagen';
  static const escaneando = 'Escaneando el documento';
  // TODO(diseño): sin diseño para la cámara que no abre.
  static const sinCamara = 'No se pudo abrir la cámara';
  static const usaGaleria = 'Permite la cámara en los ajustes o elige imágenes';

  // ---------------------------------------------------------------- información del cliente (7)
  static const obligatorio = 'Obligatorio';
  static const agregarFoto = 'Agregar foto';
  static const editarFoto = 'Editar';
  // TODO(diseño): la hoja "Editar / Agregar foto" no tiene diseño.
  static const fotoCliente = 'Foto del cliente';
  static const verDocumentos = 'Ver documentos';
  static const repetirEscaneo = 'Repetir escaneo';
  static const cambiarFoto = 'Cambiar foto';
  static const sinOtraFoto = 'No hay otro rostro en las imágenes del documento';
  static const tiposTelefono = {
    'movil': 'móvil',
    'casa': 'casa',
    'trabajo': 'trabajo',
    'referencia': 'referencia',
    'otro': 'otro',
  };
  static String tipoTelefono(String t) => tiposTelefono[t] ?? t;
  static const tipoDeTelefono = 'Tipo de teléfono';
  static const anadirTelefono = 'añadir teléfono';
  static String quitarTelefono(String tipo) => 'Quitar el teléfono $tipo';
  static const volver = 'Volver';

  // ---------------------------------------------------------------- crédito (6)
  static const notas = 'Notas';
  static const escanearDocumento = 'Escanear documento';
  static const nuevoFiador = 'Nuevo fiador';
  static const indiceAlfabetico = 'Índice alfabético';

  /// Título de una solicitud creada en otro equipo: el pull no trae datos personales.
  static String solicitudDel(String fecha) => 'Solicitud del $fecha';
}

/// Versión del texto de consentimiento: se guarda con la fecha en cada solicitud.
const versionConsentimiento = 'co-2026-12';
