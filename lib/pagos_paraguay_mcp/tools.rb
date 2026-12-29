# frozen_string_literal: true

module PagosParaguayMcp
  # Herramientas que ve el agente. Ninguna escribe ni sale a la red.
  module Tools
    GATEWAY = { type: "string", enum: Gateway.keys, description: "Pasarela de pago" }.freeze
    NAMES = Gateway.all.map(&:name).join(", ").freeze
    PAGES = Gateway.all.map { |gateway| "#{gateway.key}: #{gateway.docs.pages.map(&:id).join(', ')}" }.join(". ").freeze

    # Lo común: solo lectura y errores como texto para el agente.
    class Base < MCP::Tool
      def self.inherited(subclass)
        super
        subclass.annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true,
                             open_world_hint: false)
      end

      def self.answer
        MCP::Tool::Response.new([{ type: "text", text: yield.to_s }])
      rescue Error => e
        MCP::Tool::Response.new([{ type: "text", text: e.message }], error: true)
      end
    end

    # Búsqueda por secciones.
    class SearchDocs < Base
      MAX_TEXT = 1_500

      tool_name "buscar_documentacion"
      title "Buscar en la documentación"
      description "Busca en la documentación de las gemas para cobrar en Rails con #{NAMES}. " \
                  "Sin `pasarela` busca en todas."
      input_schema(properties: { consulta: { type: "string", minLength: 2, description: "Qué buscar, en español" },
                                 pasarela: GATEWAY,
                                 limite: { type: "integer", minimum: 1, maximum: 15, description: "5 por defecto" } },
                   required: ["consulta"])

      def self.call(consulta:, pasarela: nil, limite: 5, server_context: nil) # rubocop:disable Lint/UnusedMethodArgument
        answer do
          gateways = pasarela ? [Gateway.find(pasarela)] : Gateway.all
          results = Documentation.search(gateways, consulta, limit: limite)
          next "Sin resultados para \"#{consulta}\". Probá con otras palabras o leé una página." if results.empty?

          results.map { |result| render(result) }.join("\n\n")
        end
      end

      def self.render(result)
        page = result.section.page
        text = result.section.text.strip
        if text.length > MAX_TEXT
          text = "#{text[0, MAX_TEXT]}…"
          text += "\n```" if text.scan(/^```/).size.odd?
        end
        title = [result.gateway.name, page.title, result.section.heading].compact.join(" > ")
        "# #{title}\nPágina: `#{page.id}` de `#{result.gateway.key}`\n\n#{text}"
      end
    end

    # Una página completa.
    class ReadDocs < Base
      tool_name "leer_documentacion"
      title "Leer una página"
      description "Devuelve una página completa. Empezá por `reglas` y `inicio-rapido`. Un enlace como `tips.md` es " \
                  "la página `tips` de la misma pasarela. Páginas por pasarela: #{PAGES}."
      input_schema(properties: { pasarela: GATEWAY, pagina: { type: "string", description: "Nombre de la página" } },
                   required: %w[pasarela pagina])

      def self.call(pasarela:, pagina:, server_context: nil) # rubocop:disable Lint/UnusedMethodArgument
        answer do
          docs = Gateway.find(pasarela).docs
          page = docs.page(pagina)
          raise Error, "No existe esa página. Las de #{pasarela} son: #{docs.pages.map(&:id).join(', ')}" unless page

          source = "(#{pasarela}-rails #{docs.version}, commit #{docs.commit[0, 7]})"
          "# #{page.title}\n#{page.description}\n#{source}\n\n#{page.body}"
        end
      end
    end

    # Diferencias técnicas, cada una con la página de donde sale.
    class Compare < Base
      tool_name "comparar_pasarelas"
      title "Comparar pasarelas"
      description "Compara #{NAMES} desde el lado técnico de la integración en Rails."
      input_schema(properties: {})

      def self.call(server_context: nil) # rubocop:disable Lint/UnusedMethodArgument
        answer do
          gateways = Gateway.all
          topics = gateways.first.comparison.keys
          sections = topics.map do |topic|
            "## #{topic}\n\n#{gateways.map { |gateway| fact(gateway, topic) }.join("\n")}"
          end
          ["# Comparación técnica", *sections, limits].join("\n\n")
        end
      end

      def self.fact(gateway, topic)
        text, page = gateway.comparison.fetch(topic)
        "- **#{gateway.name}:** #{text} (página `#{page}`)."
      end

      def self.limits
        "## Lo que no está acá\n\nComisiones, plazos de acreditación y requisitos comerciales: hay que pedírselos a " \
          "cada empresa. #{UNVERIFIED}"
      end
    end

    # Archivos para copiar y adaptar.
    class GenerateSetup < Base
      tool_name "generar_configuracion"
      title "Generar la configuración"
      description "Devuelve los archivos para integrar una pasarela en una app Rails: inicializador, rutas, avisos y " \
                  "conciliación, y con alcance `completo` también modelo, controladores y vistas. No escribe nada."
      input_schema(properties: { pasarela: GATEWAY,
                                 alcance: { type: "string", enum: SetupGuide::SCOPES,
                                            description: "`completo` (por defecto) o `configuracion`, si la app ya " \
                                                         "tiene modelo de pagos y vistas" } },
                   required: ["pasarela"])

      def self.call(pasarela:, alcance: "completo", server_context: nil) # rubocop:disable Lint/UnusedMethodArgument
        answer { SetupGuide.new(Gateway.find(pasarela), scope: alcance) }
      end
    end

    # Revisión de una app.
    class ReviewIntegration < Base
      tool_name "revisar_integracion"
      title "Revisar la integración"
      description "Lee una app Rails y marca errores comunes: claves en el código, avisos sin verificar, falta de " \
                  "conciliación, CSP. No modifica nada, no abre credenciales y no muestra las claves que encuentra."
      input_schema(properties: { ruta: { type: "string", description: "Ruta absoluta de la app Rails. Por defecto, " \
                                                                      "el proyecto abierto" },
                                 pasarela: GATEWAY.merge(description: "Por defecto, las que use la app") })

      def self.call(ruta: nil, pasarela: nil, server_context: nil) # rubocop:disable Lint/UnusedMethodArgument
        answer do
          Review.new(ruta || ENV["CLAUDE_PROJECT_DIR"] || Dir.pwd, gateways: pasarela && [Gateway.find(pasarela)])
        end
      end
    end

    ALL = [SearchDocs, ReadDocs, Compare, GenerateSetup, ReviewIntegration].freeze
  end
end
