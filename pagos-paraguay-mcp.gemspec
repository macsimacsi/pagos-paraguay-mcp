# frozen_string_literal: true

require_relative "lib/pagos_paraguay_mcp/version"

Gem::Specification.new do |spec|
  spec.name = "pagos-paraguay-mcp"
  spec.version = PagosParaguayMcp::VERSION
  spec.authors = ["Maxi"]
  spec.summary = "Servidor MCP para integrar Bancard y Pagopar en Ruby on Rails"
  spec.description = "Le da a un agente de código la documentación de bancard-rails y pagopar-rails, " \
                     "genera la configuración y revisa la integración. Corre en tu máquina y solo lee."
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1"

  spec.homepage = "https://github.com/macsimacsi/pagos-paraguay-mcp"
  spec.metadata["changelog_uri"] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir["lib/**/*", "exe/*", "pasarelas/**/*", "README.md", "AGENTS.md", "LICENSE", "CHANGELOG.md"]
  spec.bindir = "exe"
  spec.executables = ["pagos-paraguay-mcp"]
  spec.require_paths = ["lib"]

  spec.add_dependency "mcp", "~> 1.15"
end
