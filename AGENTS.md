# AGENTS.md

Instrucciones para agentes de código. pagos-paraguay-mcp es un servidor MCP que ayuda a integrar pasarelas de pago de Paraguay en apps Rails. No es un producto oficial de ninguna.

```sh
bundle install
bundle exec rake test
bundle exec rubocop
bundle exec rake docs:sync  # copia docs/ y las reglas de AGENTS.md de cada gema a pasarelas/
```

## Dónde está cada cosa

- `gateways/`: lo que cambia de una empresa a otra, incluidas sus reglas de revisión.
- `checks.rb`: reglas de revisión comunes.
- `project.rb`: qué archivos se leen de la app revisada.
- `setup_guide.rb`: arma la configuración con los ejemplos de la documentación.
- `tools.rb`: herramientas que ve el agente.
- `tasks/docs_sync.rb`: sincronización. No viaja en la gema.

## Reglas

- El servidor solo lee. No agregues herramientas que escriban, salgan a la red o usen credenciales.
- Un hallazgo dice archivo y línea, nunca el contenido: podría ser una clave.
- No edites `pasarelas/`. Corregí la gema y corré `rake docs:sync`. Los tests comparan contra la gema en el commit de `pasarelas/versiones.yml`.
- `CORRECTIONS`, en `tasks/docs_sync.rb`, es para errores conocidos que la gema todavía no corrigió. Borrá cada línea cuando se arregle allá.
- No copies datos que una pasarela entrega solo a sus comercios, como tarjetas de prueba o IPs.
- Cada regla de revisión necesita un caso en `test/review_test.rb`, y la app de ejemplo sin cambios no puede tener errores ni avisos.
- Un cambio de comportamiento necesita una línea en `CHANGELOG.md`.
- Escribí en español rioplatense, con voseo. No prometas soporte oficial ni inventes usuarios, métricas o testimonios.

## Sumar una pasarela

1. Agregá su clave a `KEYS` en `tasks/docs_sync.rb` y corré `rake docs:sync`.
2. Creá su clase en `gateways/`, con los mismos temas en `comparison` que las demás, y cargala en `pagos_paraguay_mcp.rb`.
3. Sumá sus casos de revisión y su `require` en `test/gems_test.rb`.
