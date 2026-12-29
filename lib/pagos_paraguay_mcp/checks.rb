# frozen_string_literal: true

module PagosParaguayMcp
  # Comprobaciones comunes a todas las pasarelas. Son búsquedas sobre el texto del código:
  # señalan dónde mirar, no demuestran que la integración esté bien.
  # Un hallazgo dice archivo y línea, nunca el contenido, para no mostrar claves.
  class Checks
    Finding = Struct.new(:level, :message, :file, :line, :page)
    LEVELS = %i[error aviso nota].freeze

    ORDER = /@?(?:current_)?(?:order|pedido|compra|cart|carrito)\.id\b/
    PLACEHOLDER = /\A(?:[.\sxX*_-]*|<.*>|.*\.\.\.)\z/
    KEY_NAME = /(?:qr_)?(?:private|public|secret)_key/
    # Dónde suele estar lo que corre fuera de una petición web.
    SCHEDULES = %w[config/recurring.yml config/schedule.rb config/schedule.yml config/sidekiq.yml
                   config/sidekiq_cron.yml config/initializers/ config/application.rb config/environments/].freeze

    class << self
      # Los nombres se muestran como "sin hallazgos" cuando la comprobación no encuentra nada.
      def check(method, title)
        own_checks[method] = title
      end

      def own_checks = (@own_checks ||= {})
      def all = (superclass.respond_to?(:all) ? superclass.all : {}).merge(own_checks)
    end

    attr_reader :gateway, :project, :findings

    def initialize(gateway, project)
      @gateway = gateway
      @project = project
    end

    # Devuelve los hallazgos y los títulos de lo que no tuvo ninguno.
    def run
      clean = []
      all = self.class.all.flat_map do |method, title|
        @findings = []
        public_send(method)
        clean << title if @findings.empty?
        @findings
      end
      [all.uniq.sort_by.with_index { |finding, i| [LEVELS.index(finding.level), i] }, clean]
    end

    check :gem_installed, "La gema está en el Gemfile"
    def gem_installed
      return if project.file("Gemfile")&.code&.match?(/["']#{gateway.gem_name}["']/)

      add :error, "Falta `gem \"#{gateway.gem_name}\"` en el Gemfile.", page: "inicio-rapido"
    end

    check :hardcoded_keys, "No hay claves escritas en el código"
    def hardcoded_keys
      project.app_files.each do |file|
        if file.path.end_with?(".yml", ".yaml")
          yaml_keys(file)
        elsif file.code.match?(/\b#{gateway.name}\b/)
          ruby_keys(file)
        end
      end
      default_keys
    end

    check :ignored_key_files, "Los archivos de claves están en .gitignore"
    def ignored_key_files
      if project.exist?(".env") && !project.ignored?(".env", ".env*", ".env.*", "*.env")
        add :error, "Hay un `.env` que no figura en `.gitignore`.", file: ".gitignore", page: "inicio-rapido"
      end
      return unless project.exist?("config/master.key")
      return if project.ignored?("config/master.key", "config/*.key", "*.key", "master.key")

      add :error, "`config/master.key` no figura en `.gitignore`.", file: ".gitignore", page: "inicio-rapido"
    end

    check :engine_mounted, "El engine está montado y antes de las rutas comodín"
    def engine_mounted
      mount = project.matches(/\bmount[ (]+#{gateway.name}::Engine\b/, "config/routes").first
      if mount.nil?
        return if own_notice_controller?

        return add gateway.notice_level, "Falta montar el engine que recibe los avisos: `#{gateway.mount_line}`.",
                   file: "config/routes.rb", page: "inicio-rapido"
      end

      wildcard = project.matches(/^\s*(?:get|match|post)[ (]+["'][^"']*\*\w+/, mount.file.path)
                        .find { |match| match.line < mount.line }
      return unless wildcard

      add :error, "Una ruta comodín está antes del `mount` y puede capturar los avisos. Poné el engine arriba.",
          at: wildcard, page: "tips"
    end

    check :notice_handled, "Hay código que atiende los avisos"
    def notice_handled
      return if notice_blocks.any? || own_notice_controller?
      return if project.match?(/subscribe[ (]+["']#{Regexp.escape(gateway.event)}["']/)

      add gateway.notice_level, "Nadie atiende los avisos: falta configurar `#{gateway.callback}`.",
          file: "config/initializers/#{gateway.key}.rb", page: gateway.notices_page
    end

    check :reconciliation, "Hay un job programado que consulta los pagos pendientes"
    def reconciliation
      unless project.match?(gateway.query)
        return add :error, "No encontré ninguna consulta del estado de un pago (`#{gateway.query_example}`). " \
                           "Si un aviso se pierde, ese pago queda pendiente.", page: gateway.notices_page
      end
      return if scheduled_reconciliation?

      add :aviso, "La consulta existe, pero no encontré un job programado que revise los pagos pendientes. " \
                  "Si lo programás fuera del proyecto, confirmalo.", page: gateway.notices_page
    end

    check :attempt_identifier, "Cada intento de pago tiene su propio identificador"
    def attempt_identifier
      name = gateway.identifier
      project.matches(/\b#{name}:\s*(?:#{ORDER}(?:\.to_s)?\s*[,)\n]|"[^"#]*\#\{#{ORDER}\}[^"#]*")/).each do |match|
        add :aviso, "`#{name}` parece ser el id del pedido. Usá uno por intento, o el cliente no puede reintentar.",
            at: match, page: "tips"
      end
    end

    check :idempotency, "La actualización del pago usa un bloqueo"
    def idempotency
      return if project.match?(/\bwith_lock\b|\.lock!|\.lock\b|advisory_lock/)

      add :aviso, "No encontré `with_lock`. El aviso y la conciliación pueden actualizar el mismo pago a la vez.",
          page: "tips"
    end

    check :security_policy, "La CSP deja cargar el formulario"
    def security_policy
      gateway.frame_hosts.each do |environment, host|
        level = environment == :production ? :error : :aviso
        gateway.csp_directives.each { |directive| check_directive(directive, host, level) }
      end
    end

    private

    def add(level, message, page:, at: nil, file: nil)
      @findings << Finding.new(level, message, at ? at.file.path : file, at&.line, page)
    end

    def yaml_keys(file)
      inside = false
      file.raw.each_line.with_index(1) do |line, number|
        inside = line.start_with?("#{gateway.key}:") if line.match?(/\A\S/)
        value = line[/\A\s*#{"#{gateway.key}_" unless inside}#{KEY_NAME}:\s*["']?([^"'\s#]+)/, 1]
        next if value.nil? || value.match?(PLACEHOLDER) || value.start_with?("<%", "$")

        add_key(line, Project::Match.new(file, number))
      end
    end

    def ruby_keys(file)
      areas = configure_blocks(file) + client_calls(file)
      areas.each do |offset, text|
        text.to_enum(:scan, /\b#{KEY_NAME}\s*(?:=|:)\s*(?<quote>["'])(?<value>(?:(?!\k<quote>).)+)\k<quote>/).each do
          data = Regexp.last_match
          next if data[:value].match?(PLACEHOLDER) || data[:value].include?('#{')

          add_key(data[0], Project::Match.new(file, file.line_at(offset + data.begin(0))))
        end
      end
    end

    def default_keys
      pattern = /ENV\.fetch\(\s*["']\w*#{gateway.name.upcase}\w*KEY\w*["']\s*,
                 \s*(?<quote>["'])(?<value>(?:(?!\k<quote>).)+)\k<quote>/x
      project.matches(pattern).each do |match|
        add_key(match.data[0], match) unless match.data[:value].match?(PLACEHOLDER)
      end
    end

    def add_key(text, match)
      return if findings.any? { |finding| finding.file == match.file.path && finding.line == match.line }

      if text.match?(/public_key/i)
        add :aviso, "La clave pública está escrita en el código. Pasala a las credenciales de Rails.",
            at: match, page: "inicio-rapido"
      else
        add :error, "Hay una clave privada escrita en el código. Pedí otra a #{gateway.name}, porque la actual queda " \
                    "en el historial de git, y cargala en las credenciales de Rails.", at: match, page: "inicio-rapido"
      end
    end

    # Bloques `Bancard.configure do |config| ... end` y asignaciones a `Bancard.configuration`.
    def configure_blocks(file)
      scan_with_offset(file, /^( *)#{gateway.name}\.configure\b.*?^\1(?:end|\})/m) +
        scan_with_offset(file, /\b#{gateway.name}\.configuration\.\w+\s*=[^\n]*/)
    end

    def client_calls(file)
      scan_with_offset(file, /\b#{gateway.name}::\w*Client\.new\([^)]*\)/m)
    end

    def scan_with_offset(file, pattern)
      file.code.to_enum(:scan, pattern).map { [Regexp.last_match.begin(0), Regexp.last_match[0]] }
    end

    # Texto de cada callback de avisos, con el nombre de su parámetro.
    def notice_blocks
      @notice_blocks ||= project.matches(
        /^(?<indent>\ *)\S*\.#{gateway.callback}\s*=\s*
          (?<body>[^\n]*(?:\bdo\b|\{)[^\n}]*$.*?^\k<indent>(?:end|\})|[^\n]+)/mx
      ).reject { |match| match.data[:body].strip == "nil" }
    end

    def notice_parameter(match)
      match.data[:body][/->\s*\(?\s*(\w+)/, 1] || match.data[:body][/\|\s*(\w+)/, 1]
    end

    def own_notice_controller?
      project.match?(/\b#{gateway.name}::#{gateway.notice_class}\.new\b/, "app/controllers")
    end

    # Un controlador propio que arma el aviso tiene que validar el token.
    def require_valid_in_controllers
      project.app_files("app/controllers").each do |file|
        next if file.code.match?(/\.valid\?/)

        match = project.matches(/\b#{gateway.name}::#{gateway.notice_class}\.new\b/, file.path).first or next
        add :error, "Este controlador recibe el aviso sin llamar a `valid?`: cualquiera podría imitarlo.",
            at: match, page: gateway.notices_page
      end
    end

    def scheduled_reconciliation?
      files = project.app_files(SCHEDULES).select do |file|
        file.path.match?(/recurring|schedule|sidekiq|cron|good_job/) || file.code.match?(/\bcron\b/)
      end
      files.any? do |file|
        file.code.match?(/reconcil|concilia/i) ||
          file.code.scan(/\b[A-Z]\w*(?:::\w+)*(?:Job|Worker)\b/).any? { |name| reconciliation_job?(name) }
      end
    end

    def reconciliation_job?(name)
      project.app_files("app/").any? do |file|
        file.code.match?(/\bclass (?:\w+::)*#{name.split('::').last}\b/) &&
          file.code.match?(/\bpending\b|\bpendientes?\b|#{gateway.query}/)
      end
    end

    # Revisa una directiva de la CSP, si la app tiene una política activa.
    def check_directive(directive, host, level)
      policies.each do |match|
        statement = csp_statement(match.data[0], directive) or next
        next if statement.match?(/:https\b|["']https:["']/) || csp_allows?(statement, match.file.code, host)

        add level, "La CSP no habilita `#{host}` en `#{directive}`: el formulario queda en blanco.",
            at: match, page: "tips"
      end
    end

    def policies
      @policies ||= project.matches(/^( *)\S*content_security_policy\s+do\b.*?^\1end/m, %w[config/ app/controllers/])
    end

    # `frame_src` hereda de `child_src` y `default_src`. `form_action` no hereda.
    def csp_statement(policy, directive)
      names = directive == :frame_src ? %i[frame_src child_src default_src] : [directive]
      names.filter_map { |name| policy[/\.#{name}\b[^\n]*(?:,\s*\n[^\n]*)*/] }.first
    end

    def csp_allows?(statement, code, host)
      exact = /#{Regexp.escape(host)}(?![:\w.-])/
      return true if statement.match?(exact)

      # La lista puede venir de una variable: `policy.frame_src :self, *servidores`.
      statement.match?(/\*\s*\w+|,\s*[a-zA-Z_]\w*/) && code.match?(exact)
    end

    def check_stimulus(helper, level, message)
      match = project.matches(/\b#{helper}\b/, "app/").first
      return if match.nil? || project.match?(/addEventListener\(\s*["']message["']/, "app/")

      add level, message, at: match, page: "inicio-rapido"
    end

    def check_environment(wrong)
      project.app_files.each do |file|
        configure_blocks(file).each do |offset, text|
          text.to_enum(:scan, /\benvironment\s*=\s*([^\n]+)/).each do
            data = Regexp.last_match
            at = Project::Match.new(file, file.line_at(offset + data.begin(0)))
            check_environment_value(data[1], wrong, at)
          end
        end
      end
    end

    def check_environment_value(value, wrong, at)
      if value.match?(/:#{wrong}\b|["']#{wrong}["']/)
        add :error, "`:#{wrong}` no es un entorno de #{gateway.name}. Usá #{gateway.environments}.",
            at: at, page: "referencia"
      elsif value.include?("Rails.env.production?")
        add :nota, "Con `RAILS_ENV=production` esto cobra de verdad, también en un servidor de pruebas. " \
                   "Si tenés uno, definí el entorno con una variable.", at: at, page: "tips"
      end
    end

    def check_stored_alias
      match = project.matches(/\balias_token\b/, "db/schema.rb").first or return
      add :aviso, "La base guarda `alias_token`, que es temporal. Pedilo justo antes de usarlo.",
          at: match, page: "tarjetas"
    end

    # Un timeout al cobrar no dice si se cobró.
    def check_blind_charge(charge, safe_query)
      match = project.matches(charge, "app/").first
      return if match.nil?
      return if project.match?(/#{gateway.name}::(?:ConnectionError|Error)\b/) && project.match?(safe_query)

      add :aviso, "Este cobro no contempla `#{gateway.name}::ConnectionError`. Después de un timeout consultá antes " \
                  "de volver a cobrar.", at: match, page: "tarjetas"
    end
  end
end
