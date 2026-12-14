"""OCR y lectura de códigos para Cobro (red interna).

POST /procesar   cuerpo: la imagen (JPEG, PNG o WebP).
  -> {"codigos": [{"formato": str, "texto": str}],
      "texto": str, "lineas": [{"texto": str, "confianza": float}], "confianza": float | null,
      "rostro": {"x": int, "y": int, "ancho": int, "alto": int} | null}
  rostro: el rostro más grande (foto del carnet), en píxeles de la imagen recibida.
GET  /health     -> {"estado": "ok"}

Nunca escribe la imagen ni el texto en disco ni en los logs.
"""

import io
import json
import subprocess
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import cv2
import numpy
import zxingcpp
from PIL import Image, ImageOps

MAX_BYTES = 15 * 1024 * 1024
FORMATOS = zxingcpp.BarcodeFormat.PDF417 | zxingcpp.BarcodeFormat.QRCode | zxingcpp.BarcodeFormat.DataMatrix \
    | zxingcpp.BarcodeFormat.Code128 | zxingcpp.BarcodeFormat.Code39


def leer_codigos(img):
    codigos = []
    for r in zxingcpp.read_barcodes(img, formats=FORMATOS, try_rotate=True, try_downscale=True):
        if r.valid:
            codigos.append({"formato": r.format.name, "texto": r.text})
    return codigos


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


def ocr(img):
    png = io.BytesIO()
    img.convert("L").save(png, format="PNG")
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
        if self.path != "/procesar":
            return self.responder(404, {"codigo": "no_encontrado"})
        largo = int(self.headers.get("Content-Length") or 0)
        if largo <= 0 or largo > MAX_BYTES:
            return self.responder(413, {"codigo": "tamano_invalido"})
        cuerpo = self.rfile.read(largo)
        try:
            img = ImageOps.exif_transpose(Image.open(io.BytesIO(cuerpo)))
            img.load()
        except Exception:
            return self.responder(415, {"codigo": "imagen_invalida"})
        try:
            resultado = {"codigos": leer_codigos(img), **ocr(img), "rostro": rostro(img)}
        except Exception:
            return self.responder(500, {"codigo": "error_ocr"})
        self.responder(200, resultado)


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8080), Manejador).serve_forever()
