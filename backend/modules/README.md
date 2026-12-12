# Módulos de backend

Cada módulo vive en `backend/modules/<id>/` y exporta `registerModule(app, ctx)` desde `index.ts`,
declara sus permisos y trae su carpeta `migrations/`. Ver docs/modules/_TEMPLATE.md.

En la Fase 0 no hay módulos de backend: los mocks de la app trabajan con datos locales.
