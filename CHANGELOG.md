# Changelog

## 0.1.0 (sin publicar)

- Servidor MCP por stdio, de solo lectura, para Bancard y Pagopar.
- Herramientas para buscar y leer la documentación, comparar pasarelas, generar la configuración y revisar una app Rails.
- La revisión de Bancard marca como error decidir un rechazo solo con `"N"` o una aprobación solo con `"S"`, y recomienda `rejected?` y `approved?`.
- La configuración instala bancard-rails desde RubyGems. pagopar-rails sigue desde GitHub hasta que se publique.
- La documentación se copia de cada gema con `rake docs:sync` y queda fijada a un commit.
