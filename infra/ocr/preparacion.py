"""Preparación de la foto de un documento de identidad (tarjeta ID-1, 85,6 × 54 mm) antes del análisis.

Pasos (ADR-021):
  1. Detectar el documento: contornos casi rectangulares con la proporción ID-1 sobre varios mapas
     (bordes Canny y umbrales Otsu de gris, saturación y canales Lab). Si la tarjeta no tiene borde
     visible (tarjeta clara sobre papel claro), plan B: el rectángulo mínimo del contenido (texto,
     foto) una vez quitadas las líneas largas del fondo (rayas del papel, bordes de la mesa).
  2. Recortar y corregir la perspectiva: el lado largo queda horizontal.
  3. Orientar por contenido (no por EXIF): entre 0° y 180° gana la que Tesseract lee con más
     confianza. Si ninguna tiene texto legible, no se detectó un documento.

El mismo algoritmo corre en la app (opencv_dart) con los mismos umbrales: si se cambia algo aquí,
se cambia en modules/solicitud/lib/src/preparacion/ y se vuelve a medir (tool/precision).

Nunca escribe imágenes en disco ni en los logs.
"""

import subprocess

import cv2
import numpy

RAZON_ID1 = 85.6 / 54.0
LADO_DETECCION = 800
ANCHO_MAXIMO = 2000


def _ordenar(puntos):
    """Esquinas en orden: arriba-izquierda, arriba-derecha, abajo-derecha, abajo-izquierda."""
    p = puntos.reshape(4, 2).astype(numpy.float32)
    suma = p.sum(1)
    resta = numpy.diff(p, axis=1).ravel()
    return numpy.array([p[numpy.argmin(suma)], p[numpy.argmin(resta)], p[numpy.argmax(suma)], p[numpy.argmax(resta)]],
                       numpy.float32)


def _mapas(red):
    gris = cv2.cvtColor(red, cv2.COLOR_BGR2GRAY)
    suave = cv2.GaussianBlur(gris, (5, 5), 0)
    k = numpy.ones((5, 5), numpy.uint8)
    for bajo, alto in ((20, 60), (40, 120), (75, 200)):
        bordes = cv2.Canny(suave, bajo, alto)
        yield cv2.morphologyEx(cv2.dilate(bordes, numpy.ones((3, 3), numpy.uint8)), cv2.MORPH_CLOSE, k, iterations=2)
    hsv = cv2.cvtColor(red, cv2.COLOR_BGR2HSV)
    lab = cv2.cvtColor(red, cv2.COLOR_BGR2LAB)
    for canal in (suave, hsv[:, :, 1], lab[:, :, 0], lab[:, :, 2]):
        _, umbral = cv2.threshold(cv2.GaussianBlur(canal, (7, 7), 0), 0, 255, cv2.THRESH_BINARY + cv2.THRESH_OTSU)
        for mapa in (umbral, 255 - umbral):
            yield cv2.morphologyEx(mapa, cv2.MORPH_OPEN, k, iterations=2)


def _por_contorno(red):
    """El mejor cuadrilátero con forma de tarjeta, o None."""
    h, w = red.shape[:2]
    area_img = h * w
    mejor = None
    for mapa in _mapas(red):
        contornos, _ = cv2.findContours(mapa, cv2.RETR_LIST, cv2.CHAIN_APPROX_SIMPLE)
        for c in contornos:
            area = cv2.contourArea(c)
            if area < 0.06 * area_img or area > 0.97 * area_img:
                continue
            casco = cv2.convexHull(c)
            rect = cv2.minAreaRect(casco)
            rw, rh = rect[1]
            if min(rw, rh) < 1:
                continue
            razon = max(rw, rh) / min(rw, rh)
            rectangularidad = cv2.contourArea(casco) / (rw * rh)
            if rectangularidad < 0.85 or not 1.35 < razon < 1.85:
                continue
            # El marco de la foto (o una mesa que llena la imagen) toca dos o más bordes: no es la tarjeta.
            x, y, bw, bh = cv2.boundingRect(casco)
            margen = 0.015 * max(w, h)
            if (x <= margen) + (y <= margen) + (x + bw >= w - margen) + (y + bh >= h - margen) >= 2:
                continue
            puntaje = 2 * rectangularidad - 3 * abs(razon - RAZON_ID1) + area / area_img
            if mejor is not None and puntaje <= mejor[0]:
                continue
            perimetro = cv2.arcLength(casco, True)
            area_casco = cv2.contourArea(casco)
            # Candidatos: las aproximaciones de 4 lados y el rectángulo mínimo. Gana el que mejor calza
            # con el casco (IoU): una esquina mal puesta deja fuera un trozo de la tarjeta, y el
            # rectángulo mínimo de una tarjeta en perspectiva agrega fondo y la deforma.
            candidatos = [a for a in (cv2.approxPolyDP(casco, e * perimetro, True)
                                      for e in (0.015, 0.02, 0.03, 0.04, 0.06)) if len(a) == 4]
            candidatos.append(numpy.round(cv2.boxPoints(rect)).astype(numpy.int32).reshape(-1, 1, 2))
            elegido = None
            for q in candidatos:
                interseccion, _ = cv2.intersectConvexConvex(q.astype(numpy.float32), casco.astype(numpy.float32))
                iou = interseccion / (cv2.contourArea(q) + area_casco - interseccion)
                if elegido is None or iou > elegido[0]:
                    elegido = (iou, q)
            mejor = (puntaje, _ordenar(elegido[1]))
    return None if mejor is None else mejor[1]


def _por_contenido(red):
    """Plan B sin borde visible: el rectángulo mínimo del bloque de contenido (texto, foto) más grande."""
    h, w = red.shape[:2]
    bordes = cv2.Canny(cv2.GaussianBlur(cv2.cvtColor(red, cv2.COLOR_BGR2GRAY), (3, 3), 0), 30, 90)
    # Fuera: trazos finos y largos (rayas del papel, bordes de la mesa) y lo que toca el marco de la foto.
    # Una apertura con un elemento largo borraría también las líneas de texto.
    n, etiquetas, datos, _ = cv2.connectedComponentsWithStats(bordes, connectivity=8)
    fuera = numpy.zeros(n, bool)
    for i in range(1, n):
        x, y, bw, bh, _ = datos[i]
        fino = (bh <= 4 and bw >= 0.04 * w) or (bw <= 4 and bh >= 0.04 * h)
        if fino or x <= 1 or y <= 1 or x + bw >= w - 1 or y + bh >= h - 1:
            fuera[i] = True
    bordes[fuera[etiquetas]] = 0
    k = max(9, int(max(h, w) * 0.03))
    masa = cv2.morphologyEx(bordes, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_RECT, (k, k)), iterations=2)
    contornos, _ = cv2.findContours(masa, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    contornos = sorted((c for c in contornos if cv2.contourArea(c) > 0.003 * h * w), key=cv2.contourArea, reverse=True)
    if not contornos:
        return None
    # El bloque mayor más los que quedan a menos de 2k de él (la tarjeta), no los restos sueltos del fondo.
    union = [contornos[0]]
    x0, y0, bw, bh = cv2.boundingRect(contornos[0])
    x1, y1 = x0 + bw, y0 + bh
    resto = contornos[1:]
    cambio = True
    while cambio:
        cambio = False
        for c in list(resto):
            x, y, bw, bh = cv2.boundingRect(c)
            if x <= x1 + 2 * k and x + bw >= x0 - 2 * k and y <= y1 + 2 * k and y + bh >= y0 - 2 * k:
                union.append(c)
                resto.remove(c)
                cambio = True
                x0, y0, x1, y1 = min(x0, x), min(y0, y), max(x1, x + bw), max(y1, y + bh)
    puntos = numpy.vstack(union)
    if cv2.contourArea(cv2.convexHull(puntos)) < 0.08 * h * w:
        return None
    (cx, cy), (rw, rh), angulo = cv2.minAreaRect(puntos)
    if rw < rh:
        rw, rh, angulo = rh, rw, angulo + 90
    rw, rh = rw * 1.06, rh * 1.06  # el contenido no llega al borde de la tarjeta
    if rw / rh < RAZON_ID1:
        rw = rh * RAZON_ID1
    else:
        rh = rw / RAZON_ID1
    return _ordenar(cv2.boxPoints(((cx, cy), (rw, rh), angulo)))


def _puntaje_texto(gris):
    """Suma de confianzas de palabras de 3+ caracteres alfanuméricos (Tesseract, texto disperso)."""
    ok, png = cv2.imencode(".png", gris)
    salida = subprocess.run(
        ["tesseract", "stdin", "stdout", "-l", "spa", "--psm", "11", "tsv"],
        input=png.tobytes(), capture_output=True, timeout=60, check=True,
    ).stdout.decode("utf-8", errors="replace")
    total = 0.0
    for fila in salida.splitlines()[1:]:
        c = fila.split("\t")
        if len(c) < 12 or c[0] != "5":
            continue
        palabra = "".join(ch for ch in c[11] if ch.isalnum())
        conf = float(c[10])
        if len(palabra) >= 3 and conf > 0:
            total += conf / 100
    return total


def preparar(datos):
    """Devuelve (imagen BGR preparada o None, meta). meta: detectado, metodo, rotacion."""
    img = cv2.imdecode(numpy.frombuffer(datos, numpy.uint8), cv2.IMREAD_COLOR | cv2.IMREAD_IGNORE_ORIENTATION)
    if img is None:
        raise ValueError("imagen_invalida")
    alto_img, ancho_img = img.shape[:2]
    escala = LADO_DETECCION / max(alto_img, ancho_img)
    red = cv2.resize(img, (int(ancho_img * escala), int(alto_img * escala)), interpolation=cv2.INTER_AREA)

    metodo = "contorno"
    cuad = _por_contorno(red)
    if cuad is None:
        # Ya recortada (escáner de documentos del sistema): toda la imagen tiene la proporción ID-1.
        razon = max(ancho_img, alto_img) / min(ancho_img, alto_img)
        if abs(razon - RAZON_ID1) < 0.035:
            metodo = "completa"
            w, h = red.shape[1] - 1, red.shape[0] - 1
            cuad = numpy.array([[0, 0], [w, 0], [w, h], [0, h]], numpy.float32)
        else:
            metodo = "contenido"
            cuad = _por_contenido(red)
    if cuad is None:
        return None, {"detectado": False, "metodo": None, "rotacion": 0}

    cuad = cuad / escala
    ancho_q = max(numpy.linalg.norm(cuad[1] - cuad[0]), numpy.linalg.norm(cuad[2] - cuad[3]))
    alto_q = max(numpy.linalg.norm(cuad[3] - cuad[0]), numpy.linalg.norm(cuad[2] - cuad[1]))
    if alto_q > ancho_q:
        cuad = numpy.roll(cuad, -1, axis=0)  # lado largo horizontal
    ancho = int(min(ANCHO_MAXIMO, max(ancho_q, alto_q)))
    alto = int(round(ancho / RAZON_ID1))
    destino = numpy.array([[0, 0], [ancho - 1, 0], [ancho - 1, alto - 1], [0, alto - 1]], numpy.float32)
    plano = cv2.warpPerspective(img, cv2.getPerspectiveTransform(cuad, destino), (ancho, alto), flags=cv2.INTER_CUBIC)

    # Orientación: Tesseract sobre una copia de 1000 px a 0° y 180°.
    gris = cv2.cvtColor(plano, cv2.COLOR_BGR2GRAY)
    e = 1000 / ancho
    gris = cv2.resize(gris, (1000, int(alto * e)), interpolation=cv2.INTER_AREA)
    derecho = _puntaje_texto(gris)
    girado = _puntaje_texto(cv2.rotate(gris, cv2.ROTATE_180))
    if max(derecho, girado) < 3:
        return None, {"detectado": False, "metodo": metodo, "rotacion": 0}
    rotacion = 0
    if girado > derecho:
        plano = cv2.rotate(plano, cv2.ROTATE_180)
        rotacion = 180
    return plano, {"detectado": True, "metodo": metodo, "rotacion": rotacion}
