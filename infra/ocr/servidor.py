"""OCR y lectura de códigos para Cobro (red interna).

POST /procesar   cuerpo: la imagen (JPEG, PNG o WebP).
  -> {"codigos": [{"formato": str, "texto": str}],
      "texto": str, "lineas": [{"texto": str, "confianza": float}], "confianza": float | null,
      "pasadas": [{"nombre": str, "lineas": [...], "confianza": float | null}],
      "rostro": {"x": int, "y": int, "ancho": int, "alto": int} | null}
  pasadas: el OCR sobre cuatro versiones de la imagen (gris y CLAHE tal cual; realzada y umbral
    adaptativo sobre una copia ampliada y enfocada solo para el análisis). Con fotos
    reales ninguna gana siempre: el fondo (p. ej. hojas rayadas) hace fallar la segmentación de
    Tesseract en una y no en otra. La app extrae de cada pasada y se queda, por campo, con el valor
    válido de mayor confianza. "texto", "lineas" y "confianza" son los de la primera (gris).
  rostro: el rostro más grande (foto del carnet), en píxeles de la imagen recibida.
POST /preparar   cuerpo: la foto (JPEG, PNG o WebP), tal como salió de la cámara o la galería.
  -> {"detectado": true, "metodo": "contorno" | "completa" | "contenido", "rotacion": 0 | 180,
      "imagen": str (JPEG base64, documento recortado, enderezado y orientado, lado largo <= 2000)}
  -> 422 {"codigo": "documento_no_detectado"} si no hay una tarjeta con texto legible.
  Ver preparacion.py (ADR-021). La orientación sale del contenido, nunca del EXIF.
POST /comparar   cuerpo JSON: {"imagenes": [str, str]} (JPEG base64: frente y reverso guardados).
  -> {"coincide": bool | null, "motivo": "numero" | "tipo" | null}
  Lee las dos con el OCR y el extractor de Costa Rica (extractor_cr.py) y dice si son del mismo
  documento. null: no se pudo leer el número de alguna. Nunca devuelve los valores leídos.
GET  /health     -> {"estado": "ok"}

Nunca escribe la imagen ni el texto en disco ni en los logs.
"""

import base64
import io
import json
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import cv2
import numpy
import zxingcpp
from PIL import Image, ImageOps

# Corre con python -I (sin la carpeta del script en sys.path): /app es de root y solo lectura.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from preparacion import preparar  # noqa: E402
from extractor_cr import comparar, identificar  # noqa: E402

MAX_BYTES = 15 * 1024 * 1024
FORMATOS = zxingcpp.BarcodeFormat.PDF417 | zxingcpp.BarcodeFormat.QRCode | zxingcpp.BarcodeFormat.DataMatrix \
    | zxingcpp.BarcodeFormat.Code128 | zxingcpp.BarcodeFormat.Code39


def leer_codigos(img):
    """Códigos de la imagen. La tarjeta preparada mide ~900 px y el QR del reverso queda chico:
    si no se lee tal cual, se prueba ampliada (solo para leer; nada se guarda)."""
    gris = numpy.asarray(img.convert("L"))
    for escala in (1, 2, 3):
        x = gris if escala == 1 else cv2.resize(gris, None, fx=escala, fy=escala, interpolation=cv2.INTER_CUBIC)
        codigos = [
            {"formato": r.format.name, "texto": r.text}
            for r in zxingcpp.read_barcodes(x, formats=FORMATOS, try_rotate=True, try_downscale=True)
            if r.valid
        ]
        if codigos:
            return codigos
    return []


# Cascada frontal que viene dentro de opencv-python-headless (sin descargar modelos aparte).
CASCADA = cv2.CascadeClassifier(cv2.data.haarcascades + "haarcascade_frontalface_default.xml")


def rostro(img):
    gris = numpy.asarray(img.convert("L"))
    lado = min(gris.shape)
    caras = CASCADA.detectMultiScale(
        gris, scaleFactor=1.1, minNeighbors=6, minSize=(max(24, lado // 12),) * 2,
    )
    if len(caras) == 0:
        return None
    x, y, w, h = max(caras, key=lambda c: c[2] * c[3])
    return {"x": int(x), "y": int(y), "ancho": int(w), "alto": int(h)}


# Realce solo para el análisis (nunca se guarda): las fotos llegan comprimidas y la tarjeta
# preparada mide ~900 px de ancho; Tesseract lee mejor con el texto más grande y nítido.
ANCHO_ANALISIS = 2000


def realzar(gris):
    """Amplía (si hace falta) y enfoca con máscara de desenfoque."""
    alto, ancho = gris.shape[:2]
    if ancho < ANCHO_ANALISIS:
        escala = ANCHO_ANALISIS / ancho
        gris = cv2.resize(gris, (ANCHO_ANALISIS, round(alto * escala)), interpolation=cv2.INTER_CUBIC)
    suave = cv2.GaussianBlur(gris, (0, 0), 2.0)
    return cv2.addWeighted(gris, 1.6, suave, -0.6, 0)


def variantes(img):
    """Gris y CLAHE (poco contraste) tal cual, y gris y umbral adaptativo (fondos con líneas o
    sombras) realzados. Cada una lee mejor unas fotos que otras: la app se queda, por campo, con
    el mejor valor."""
    gris = numpy.asarray(img.convert("L"))
    clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8)).apply(gris)
    realzada = realzar(gris)
    adaptativa = cv2.adaptiveThreshold(realzada, 255, cv2.ADAPTIVE_THRESH_GAUSSIAN_C, cv2.THRESH_BINARY, 41, 15)
    return [("gris", gris), ("clahe", clahe), ("realzada", realzada), ("adaptativa", adaptativa)]


def ocr(gris):
    png = io.BytesIO()
    Image.fromarray(gris).save(png, format="PNG")
    salida = subprocess.run(
        ["tesseract", "stdin", "stdout", "-l", "spa", "--psm", "3", "tsv"],
        input=png.getvalue(), capture_output=True, timeout=60, check=True,
    ).stdout.decode("utf-8", errors="replace")
    lineas = {}
    confs = []
    for fila in salida.splitlines()[1:]:
        c = fila.split("\t")
        if len(c) < 12 or c[0] != "5" or not c[11].strip():
            continue
        conf = float(c[10])
        if conf < 0:
            continue
        clave = (int(c[2]), int(c[3]), int(c[4]))  # bloque, párrafo, línea
        lineas.setdefault(clave, []).append((c[11], conf))
        confs.append(conf)
    resultado = []
    for clave in sorted(lineas):
        palabras = lineas[clave]
        resultado.append({
            "texto": " ".join(p for p, _ in palabras),
            "confianza": round(sum(c for _, c in palabras) / len(palabras) / 100, 3),
        })
    return {
        "texto": "\n".join(l["texto"] for l in resultado),
        "lineas": resultado,
        "confianza": round(sum(confs) / len(confs) / 100, 3) if confs else None,
    }


class Manejador(BaseHTTPRequestHandler):
    def log_message(self, formato, *args):  # sin registros: las rutas y cuerpos no se escriben
        pass

    def responder(self, codigo, cuerpo):
        datos = json.dumps(cuerpo, ensure_ascii=False).encode("utf-8")
        self.send_response(codigo)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(datos)))
        self.end_headers()
        self.wfile.write(datos)

    def do_GET(self):
        if self.path == "/health":
            return self.responder(200, {"estado": "ok"})
        self.responder(404, {"codigo": "no_encontrado"})

    def do_POST(self):
        if self.path not in ("/procesar", "/preparar", "/comparar"):
            return self.responder(404, {"codigo": "no_encontrado"})
        largo = int(self.headers.get("Content-Length") or 0)
        if largo <= 0 or largo > (3 * MAX_BYTES if self.path == "/comparar" else MAX_BYTES):
            return self.responder(413, {"codigo": "tamano_invalido"})
        cuerpo = self.rfile.read(largo)
        if self.path == "/preparar":
            return self.preparar(cuerpo)
        if self.path == "/comparar":
            return self.comparar(cuerpo)
        try:
            img = ImageOps.exif_transpose(Image.open(io.BytesIO(cuerpo)))
            img.load()
        except Exception:
            return self.responder(415, {"codigo": "imagen_invalida"})
        try:
            vs = variantes(img)
            with ThreadPoolExecutor(max_workers=len(vs)) as hilos:
                pasadas = list(hilos.map(lambda v: {"nombre": v[0], **ocr(v[1])}, vs))
            primera = pasadas[0]
            resultado = {
                "codigos": leer_codigos(img),
                "texto": primera["texto"],
                "lineas": primera["lineas"],
                "confianza": primera["confianza"],
                "pasadas": [{k: p[k] for k in ("nombre", "lineas", "confianza")} for p in pasadas],
                "rostro": rostro(img),
            }
        except Exception:
            return self.responder(500, {"codigo": "error_ocr"})
        self.responder(200, resultado)

    def comparar(self, cuerpo):
        try:
            datos = json.loads(cuerpo)
            imagenes = [base64.b64decode(i, validate=True) for i in datos["imagenes"]]
            if len(imagenes) != 2:
                raise ValueError
            imgs = [ImageOps.exif_transpose(Image.open(io.BytesIO(b))) for b in imagenes]
        except Exception:
            return self.responder(415, {"codigo": "imagen_invalida"})
        try:
            leidas = []
            for img in imgs:
                vs = variantes(img)
                with ThreadPoolExecutor(max_workers=len(vs)) as hilos:
                    pasadas = list(hilos.map(lambda v: ocr(v[1]), vs))
                leidas.append(identificar([[l["texto"] for l in p["lineas"]] for p in pasadas]))
            resultado = comparar(*leidas)
        except Exception:
            return self.responder(500, {"codigo": "error_ocr"})
        self.responder(200, resultado)

    def preparar(self, cuerpo):
        try:
            plano, meta = preparar(cuerpo)
        except ValueError:
            return self.responder(415, {"codigo": "imagen_invalida"})
        except Exception:
            return self.responder(500, {"codigo": "error_preparacion"})
        if plano is None:
            return self.responder(422, {"codigo": "documento_no_detectado"})
        ok, jpg = cv2.imencode(".jpg", plano, [cv2.IMWRITE_JPEG_QUALITY, 92])
        meta["imagen"] = base64.b64encode(jpg.tobytes()).decode("ascii")
        self.responder(200, meta)


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8080), Manejador).serve_forever()
