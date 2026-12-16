# Servicio OCR interno (Fase 1): Tesseract (spa) + zxing-cpp (PDF417, QR y otros códigos) +
# detección de rostro con OpenCV (cascada Haar incluida en el paquete) para el avatar y preparación
# del documento (recorte, perspectiva y orientación; preparacion.py).
# Solo se alcanza desde la red docker "interna" a través de la API (POST /m/solicitud/ocr y /preparar, y la verificación de frente y reverso al
# recibir una solicitud).
# No guarda nada en disco ni registra el contenido de las imágenes o del texto.
FROM python:3.13-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends tesseract-ocr tesseract-ocr-spa \
 && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir "zxing-cpp==2.3.0" "pillow==11.3.0" "opencv-python-headless==4.12.0.88"

WORKDIR /app
COPY servidor.py preparacion.py extractor_cr.py ./
USER 65534
EXPOSE 8080
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
CMD ["python", "-I", "servidor.py"]
