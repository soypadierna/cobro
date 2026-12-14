# Servicio OCR interno (Fase 1): Tesseract (spa) + zxing-cpp (PDF417, QR y otros códigos).
# Solo se alcanza desde la red docker "interna" a través de la API (POST /m/solicitud/ocr).
# No guarda nada en disco ni registra el contenido de las imágenes o del texto.
FROM python:3.13-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends tesseract-ocr tesseract-ocr-spa \
 && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir "zxing-cpp==2.3.0" "pillow==11.3.0"

WORKDIR /app
COPY servidor.py .
USER 65534
EXPOSE 8080
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
CMD ["python", "-I", "servidor.py"]
