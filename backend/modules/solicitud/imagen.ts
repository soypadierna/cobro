/**
 * Verificación de imágenes subidas: el tipo real (por la firma, no por el Content-Type) y que
 * no traigan metadatos (EXIF, XMP, IPTC). La app los quita al comprimir; el servidor nunca
 * confía en la app y rechaza las que los tengan.
 */
export type MimeImagen = 'image/jpeg' | 'image/png' | 'image/webp';

export function tipoImagen(b: Buffer): MimeImagen | null {
  if (b.length > 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return 'image/jpeg';
  if (b.length > 8 && b.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) {
    return 'image/png';
  }
  if (b.length > 12 && b.toString('latin1', 0, 4) === 'RIFF' && b.toString('latin1', 8, 12) === 'WEBP') {
    return 'image/webp';
  }
  return null;
}

function jpegConMetadatos(b: Buffer): boolean {
  let i = 2;
  while (i + 4 <= b.length) {
    if (b[i] !== 0xff) return false; // estructura inesperada: lo decide el decodificador
    const marcador = b[i + 1]!;
    if (marcador === 0xd9 || marcador === 0xda) return false; // fin o inicio de los datos de imagen
    if (marcador >= 0xd0 && marcador <= 0xd7) {
      i += 2;
      continue;
    }
    const largo = b.readUInt16BE(i + 2);
    const datos = b.subarray(i + 4, i + 2 + largo);
    if (marcador === 0xe1) {
      const cab = datos.toString('latin1', 0, 29);
      if (cab.startsWith('Exif\0') || cab.startsWith('http://ns.adobe.com/xap/1.0/')) return true;
    }
    if (marcador === 0xed) return true; // APP13: Photoshop / IPTC
    i += 2 + largo;
  }
  return false;
}

function pngConMetadatos(b: Buffer): boolean {
  let i = 8;
  while (i + 8 <= b.length) {
    const largo = b.readUInt32BE(i);
    const tipo = b.toString('latin1', i + 4, i + 8);
    if (['eXIf', 'tEXt', 'iTXt', 'zTXt'].includes(tipo)) return true;
    if (tipo === 'IEND') return false;
    i += 12 + largo;
  }
  return false;
}

function webpConMetadatos(b: Buffer): boolean {
  let i = 12;
  while (i + 8 <= b.length) {
    const tipo = b.toString('latin1', i, i + 4);
    const largo = b.readUInt32LE(i + 4);
    if (tipo === 'EXIF' || tipo === 'XMP ') return true;
    i += 8 + largo + (largo % 2);
  }
  return false;
}

export function tieneMetadatos(b: Buffer, mime: MimeImagen): boolean {
  switch (mime) {
    case 'image/jpeg':
      return jpegConMetadatos(b);
    case 'image/png':
      return pngConMetadatos(b);
    case 'image/webp':
      return webpConMetadatos(b);
  }
}
