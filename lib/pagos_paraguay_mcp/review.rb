# frozen_string_literal: true

module PagosParaguayMcp
  # Revisa una app Rails sin modificarla y escribe el informe.
  class Review
    TITLES = { error: "Errores", aviso: "Avisos", nota: "Para confirmar con una persona" }.freeze

    def initialize(path, gateways: nil)
      @project = Project.new(path)
      @gateways = gateways || Gateway.all.select { |gateway| gateway.used_in?(@project) }
    end

    def results
      @results ||= @gateways.to_h { |gateway| [gateway, gateway.checks(@project).run] }
    end

    def to_s
      return "No encontré #{Gateway.all.map(&:gem_name).join(' ni ')} en #{@project.root}." if @gateways.empty?

      [*results.map { |gateway, (findings, clean)| section(gateway, findings, clean) }, footer].join("\n\n")
    end

    private

    def section(gateway, findings, clean)
      parts = ["# #{gateway.name}"]
      TITLES.each do |level, title|
        group = findings.select { |finding| finding.level == level }
        parts << "## #{title}\n\n#{group.map { |finding| line(finding) }.join("\n")}" if group.any?
      end
      parts << "## Sin hallazgos\n\n#{clean.map { |title| "- #{title}" }.join("\n")}" if clean.any?
      parts.join("\n\n")
    end

    def line(finding)
      place = finding.file && "`#{[finding.file, finding.line].compact.join(':')}` "
      "- #{place}#{finding.message} (página `#{finding.page}`)"
    end

    def footer
      text = "---\nEs una búsqueda sobre el texto del código: puede marcar de más o pasar algo por alto, y no " \
             "demuestra que los pagos funcionen. No se abrieron credenciales ni archivos `.env`, y no se " \
             "modificó nada. #{UNVERIFIED}"
      if @project.skipped.positive?
        text += "\nQuedaron #{@project.skipped} archivos sin revisar por el límite de cantidad."
      end
      text
    end
  end
end
