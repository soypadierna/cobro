"""Tipo y número de un documento de identidad de Costa Rica a partir del OCR (ADR-021, P8).

Mismas reglas que ExtractorCostaRica de la app (modules/solicitud/lib/src/extraccion/extractor.dart):
  - MRZ TD1 "IDCRI" + número (9) + dígito de control: cédula, con el dígito verificado.
  - Palabras de la DGME (MIGRACIÓN, EXTRANJERÍA, DIMEX, RESIDENTE, EXPEDIENTE): DIMEX, número de
    11 o 12 dígitos que empieza en 1.
  - TRIBUNAL / ELECCIONES / CÉDULA DE IDENTIDAD / "1°Apellido": cédula, número "X XXXX XXXX".
Solo lo usa POST /comparar: los valores nunca salen del servicio.
"""

import re
import unicodedata
from collections import Counter

_ES_DIMEX = re.compile(r"MIGRACI|EXTRANJER|DGME|DIMEX|RESIDENTE|EXPEDIENTE")
_ES_CEDULA = re.compile(r"TRIBUNAL|ELECCIONES|CEDULA DE IDENTIDAD|\dAPEL+I?DO\b|\d\W{1,2}APEL+I?DO\b")
_CEDULA = re.compile(r"(?<![\d<])([1-9])[\s.\-]?(\d{4})[\s.\-]?(\d{4})(?![\d<])")
_DIMEX = re.compile(r"(?<!\d)(1\d{10,11})(?!\d)")
_MRZ_CR = re.compile(r"[I1][DC<]CR[I1]([0-9O]{9})([0-9O])")


def _sin_tildes(t):
    return "".join(c for c in unicodedata.normalize("NFD", t) if unicodedata.category(c) != "Mn").upper()


def _control(datos):
    """Dígito de control ICAO 9303 (pesos 7, 3, 1)."""
    valor = {str(i): i for i in range(10)}
    valor.update({chr(ord("A") + i): 10 + i for i in range(26)})
    valor["<"] = 0
    return sum(valor.get(c, 0) * (7, 3, 1)[i % 3] for i, c in enumerate(datos)) % 10


def identificar_pasada(lineas):
    """(tipo | None, número | None) de una pasada del OCR (lista de textos de línea)."""
    texto = _sin_tildes("\n".join(lineas))
    for linea in lineas:
        m = _MRZ_CR.search(linea.replace(" ", "").upper())
        if m:
            numero = m.group(1).replace("O", "0")
            if _control(numero) == int(m.group(2).replace("O", "0")) and numero[0] != "0":
                return "cedula", numero
    if _ES_DIMEX.search(texto):
        for linea in lineas:
            m = _DIMEX.search(linea)
            if m:
                return "dimex", m.group(1)
        return "dimex", None
    tipo = "cedula" if _ES_CEDULA.search(texto) else None
    for linea in lineas:
        if "<" in linea:
            continue
        m = _CEDULA.search(linea)
        if m:
            return tipo, m.group(1) + m.group(2) + m.group(3)
    return tipo, None


def identificar(pasadas):
    """Tipo y número más comunes entre las pasadas (cada una, lista de textos de línea)."""
    resultados = [identificar_pasada(p) for p in pasadas]
    tipos = Counter(t for t, _ in resultados if t)
    numeros = Counter(n for _, n in resultados if n)
    return (tipos.most_common(1)[0][0] if tipos else None, numeros.most_common(1)[0][0] if numeros else None)


def comparar(a, b):
    """{"coincide": bool | None, "motivo": "numero" | "tipo" | None} sin valores. None: no se puede saber."""
    (tipo_a, num_a), (tipo_b, num_b) = a, b
    if tipo_a and tipo_b and tipo_a != tipo_b:
        return {"coincide": False, "motivo": "tipo"}
    if num_a and num_b:
        return {"coincide": num_a == num_b, "motivo": None if num_a == num_b else "numero"}
    return {"coincide": None, "motivo": None}
