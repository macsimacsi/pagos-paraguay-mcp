# frozen_string_literal: true

module PagosParaguayMcp
  # Arma los archivos de una integración con los ejemplos de la documentación de cada gema,
  # así no hay una segunda versión que mantener.
  class SetupGuide
    BASIC = %w[config/initializers/ config/recurring.yml app/jobs/].freeze
    SCOPES = %w[completo configuracion].freeze

    def initialize(gateway, scope: "completo")
      @gateway = gateway
      @scope = scope
    end

    def files
      pages = ["inicio-rapido", @gateway.notices_page, "tips"]
      blocks = pages.flat_map { |id| @gateway.docs.files.select { |block| in_page?(block, id) } }.uniq(&:path)
      blocks = blocks.reject { |block| block.path.start_with?("config/environments/") }
      return blocks if @scope == "completo"

      blocks.select { |block| block.path.start_with?(*BASIC) }
    end

    def to_s
      [header, install, *files.map { |block| render(block) }, manual, closing].join("\n\n")
    end

    private

    def in_page?(block, id)
      @gateway.docs.page(id).body.include?(block.code)
    end

    def header
      <<~TEXT.strip
        # Integrar #{@gateway.name} con #{@gateway.gem_name}

        Todavía no se escribió nada: adaptá estos archivos a la app. Sale de la documentación de #{@gateway.gem_name} \
        #{@gateway.docs.version} (commit #{@gateway.docs.commit[0, 7]}). #{UNVERIFIED}

        - Los ejemplos suponen un modelo `Order` con `total` en guaraníes y un modelo `Payment` con un registro por intento.
          Usá los nombres de la app. Si ya cobra con otra pasarela, no pises su modelo ni sus jobs.
        - Creá las migraciones con `bin/rails generate migration`, para que tengan su propia fecha.
        - En los archivos que ya existen, como las rutas, sumá solo lo que falte.
      TEXT
    end

    def install
      <<~TEXT.strip
        ## Instalar

        ```ruby
        # Gemfile
        #{gemfile_line}
        ```

        ```sh
        bundle install
        bin/rails generate #{@gateway.key}:install
        ```

        El generador crea el inicializador y agrega esta línea a `config/routes.rb`, que va antes de cualquier ruta comodín:

        ```ruby
        #{@gateway.mount_line}
        ```
      TEXT
    end

    # Sale de la documentación: cambia sola cuando una gema se publica en RubyGems.
    def gemfile_line
      @gateway.docs.page("inicio-rapido").body[/^gem "#{@gateway.gem_name}".*$/]
    end

    def render(block)
      csp = block.path.include?("content_security_policy")
      note = "\nSolo si la app ya usa una CSP. Sumá estas líneas a la política que tenga.\n" if csp
      "## `#{block.path}`\n#{note}\n```#{block.language}\n#{block.code}```"
    end

    def manual
      "## Lo que hace una persona\n\n#{@gateway.manual_steps.map { |step| "- #{step}" }.join("\n")}\n\n" \
        "No escribas claves en el código, en los tests ni en los logs."
    end

    def closing
      "## Después\n\nAgregá los tests de la página `pruebas` y corré `revisar_integracion`."
    end
  end
end
