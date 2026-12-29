# frozen_string_literal: true

require "mcp"

require "pagos_paraguay_mcp/version"
require "pagos_paraguay_mcp/documentation"
require "pagos_paraguay_mcp/project"
require "pagos_paraguay_mcp/checks"
require "pagos_paraguay_mcp/gateway"
require "pagos_paraguay_mcp/gateways/bancard"
require "pagos_paraguay_mcp/gateways/pagopar"
require "pagos_paraguay_mcp/setup_guide"
require "pagos_paraguay_mcp/review"
require "pagos_paraguay_mcp/tools"

# Servidor MCP para integrar pasarelas de pago de Paraguay en apps Rails.
# Solo lee: no usa credenciales, no sale a la red y no modifica archivos.
module PagosParaguayMcp
  class Error < StandardError; end

  UNVERIFIED = "Los tests de las gemas usan respuestas simuladas: antes de cobrar, probá el recorrido completo en " \
               "el entorno de pruebas de la pasarela."

  INSTRUCTIONS = <<~TEXT.freeze
    Ayuda a integrar pagos de Paraguay en apps Ruby on Rails: #{Gateway.all.map { |g| "#{g.name} (#{g.gem_name})" }.join(', ')}.
    No es un producto oficial de esas empresas.
    Para integrar: leé la página "reglas" de la pasarela, pedí generar_configuracion, adaptá los archivos
    a la app y al final corré revisar_integracion. #{UNVERIFIED}
    Cargar claves, usar producción y reversar pagos reales lo decide una persona.
  TEXT

  def self.server
    MCP::Server.new(name: "pagos-paraguay-mcp", title: "Pagos Paraguay", version: VERSION,
                    instructions: INSTRUCTIONS, tools: Tools::ALL)
  end

  def self.start
    MCP::Server::Transports::StdioTransport.new(server).open
  end
end
