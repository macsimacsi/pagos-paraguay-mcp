# pagos-paraguay-mcp

Servidor [MCP](https://modelcontextprotocol.io) para que tu agente de código (Claude Code, Cursor u otro) te ayude a cobrar con **Bancard** y **Pagopar** desde Ruby on Rails.

- Consulta la documentación de [bancard-rails](https://github.com/macsimacsi/bancard-rails) y [pagopar-rails](https://github.com/macsimacsi/pagopar-rails), sin internet.
- Genera la configuración: inicializador, rutas, avisos y conciliación.
- Revisa tu integración y marca errores comunes, con archivo y línea.

Corre en tu máquina. No necesita credenciales, no sale a la red y no modifica archivos.

> Proyecto independiente y de código abierto. No es un producto oficial de Bancard ni de Pagopar, ni tiene su respaldo. Las marcas son de sus titulares.

## Instalar

Necesitás Ruby 3.1 o superior. Todavía no está en RubyGems, así que se instala desde el repositorio:

```sh
git clone https://github.com/macsimacsi/pagos-paraguay-mcp
cd pagos-paraguay-mcp
gem build pagos-paraguay-mcp.gemspec
gem install pagos-paraguay-mcp-0.1.0.gem
```

En **Claude Code**, desde la carpeta de tu app:

```sh
claude mcp add --transport stdio pagos-paraguay -- pagos-paraguay-mcp
```

En **Cursor**, en `.cursor/mcp.json`:

```json
{
  "mcpServers": {
    "pagos-paraguay": { "command": "pagos-paraguay-mcp" }
  }
}
```

Si usás rbenv, asdf o mise y tu app tiene otra versión de Ruby, instalá la gema también en esa versión.

## Qué pedirle

- "¿Qué diferencia hay entre Bancard y Pagopar para integrarlos?"
- "Integrá Bancard en esta app."
- "Revisá mi integración con Pagopar."

## Herramientas

| Herramienta | Qué hace |
|---|---|
| `buscar_documentacion` | Busca en la documentación de una pasarela o de todas |
| `leer_documentacion` | Devuelve una página completa |
| `comparar_pasarelas` | Compara lo técnico y cita la página de cada dato |
| `generar_configuracion` | Devuelve los archivos para copiar y adaptar. No los escribe |
| `revisar_integracion` | Lee la app y marca errores |

## Qué mira la revisión

Claves escritas en el código, avisos sin validar, pagos que se marcan sin verificar, montos sin comparar, falta de conciliación, CSP que bloquea el formulario y otros errores de cada pasarela.

- No abre las credenciales de Rails, archivos `.key` ni `.env`.
- Si encuentra una clave, dice dónde está pero no la muestra.
- Busca sobre el texto del código. Puede marcar de más o pasar algo por alto, y no reemplaza una prueba completa en el entorno de la pasarela.

## Estado

- Los tests de las gemas usan respuestas simuladas. Antes de cobrar, probá el recorrido completo.
- Solo Ruby on Rails.
- Dinelco todavía no está incluido.

## Desarrollo

```sh
bundle install
bundle exec rake test
bundle exec rubocop
bundle exec rake docs:sync # trae la documentación publicada de cada gema
```

Las reglas para cambiar el código están en [AGENTS.md](AGENTS.md).
