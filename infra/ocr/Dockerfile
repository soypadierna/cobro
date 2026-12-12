# Placeholder del servicio OCR. Solo responde /health. Se implementará en otra fase.
FROM busybox:1.37
RUN mkdir -p /www && echo '{"estado":"ok","servicio":"ocr-placeholder"}' > /www/health
USER 65534
EXPOSE 8080
CMD ["httpd", "-f", "-p", "8080", "-h", "/www"]
