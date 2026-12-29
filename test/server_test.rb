# frozen_string_literal: true

require "test_helper"
require "open3"

class ServerTest < Minitest::Test
  def setup
    @server = PagosParaguayMcp.server
  end

  # Pasa por JSON, como con un cliente real.
  def call_tool(name, arguments = {})
    request = { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: name, arguments: arguments } }
    result = JSON.parse(@server.handle_json(JSON.generate(request))).fetch("result")
    [result["content"].first["text"], result["isError"]]
  end

  def test_lists_read_only_tools
    list = JSON.parse(@server.handle_json(JSON.generate(jsonrpc: "2.0", id: 1, method: "tools/list")))
    tools = list.dig("result", "tools")

    names = %w[buscar_documentacion leer_documentacion comparar_pasarelas generar_configuracion revisar_integracion]

    assert_equal(names, tools.map { |tool| tool["name"] })
    assert(tools.all? { |tool| tool.dig("annotations", "readOnlyHint") && !tool.dig("annotations", "openWorldHint") })
  end

  def test_search_understands_accents_plurals_and_synonyms
    { "devolución" => "tips", "iframe en blanco" => "errores", "webhook" => "notificaciones" }.each do |query, page|
      text, error = call_tool("buscar_documentacion", consulta: query)

      refute error
      assert_includes text, "Página: `#{page}`", query
    end
  end

  def test_search_can_be_limited_to_one_gateway
    text, = call_tool("buscar_documentacion", consulta: "conciliación", pasarela: "pagopar", limite: 3)

    assert_equal %w[pagopar], text.scan(/^Página: `[\w-]+` de `(\w+)`/).flatten.uniq
    assert_operator text.scan(/^Página:/).size, :<=, 3
  end

  def test_search_without_results
    text, error = call_tool("buscar_documentacion", consulta: "xyzzy")

    refute error
    assert_match(/Sin resultados/, text)
  end

  def test_reads_a_page
    text, error = call_tool("leer_documentacion", pasarela: "pagopar", pagina: "notificaciones.md#el-token")

    refute error
    assert_match(/El token no firma el pago/, text)
  end

  def test_unknown_page_lists_the_available_ones
    text, error = call_tool("leer_documentacion", pasarela: "bancard", pagina: "../../etc/passwd")

    assert error
    assert_includes text, "inicio-rapido"
  end

  def test_rejects_unknown_gateway
    _, error = call_tool("generar_configuracion", pasarela: "stripe")

    assert error
  end

  def test_compare_covers_every_topic_and_cites_pages
    gateways = PagosParaguayMcp::Gateway.all

    assert_equal 1, gateways.map { |gateway| gateway.comparison.keys }.uniq.size
    gateways.each { |gateway| gateway.comparison.each_value { |_, page| assert gateway.docs.page(page), page } }
    assert_includes call_tool("comparar_pasarelas").first, "Comisiones"
  end

  def test_setup_scopes
    full, = call_tool("generar_configuracion", pasarela: "bancard")
    basic, = call_tool("generar_configuracion", pasarela: "bancard", alcance: "configuracion")

    assert_includes full, "app/models/payment.rb`"
    refute_includes basic, "app/models/payment.rb`"
    [full, basic].each { |text| assert_includes text, "config/initializers/bancard.rb`" }
  end

  def test_setup_installs_each_gem_from_where_it_is_published
    assert_match(/^gem "bancard-rails"$/, call_tool("generar_configuracion", pasarela: "bancard").first)
    assert_match(%r{^gem "pagopar-rails", github: "macsimacsi/pagopar-rails"$},
                 call_tool("generar_configuracion", pasarela: "pagopar").first)
  end

  def test_review_reports_errors_as_text
    text, error = call_tool("revisar_integracion", ruta: "/no/existe")

    assert error
    assert_match(/No se puede abrir/, text)
  end

  def test_answers_over_stdio
    hello = { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "t", version: "1" } }
    messages = [{ jsonrpc: "2.0", id: 1, method: "initialize", params: hello },
                { jsonrpc: "2.0", method: "notifications/initialized" },
                { jsonrpc: "2.0", id: 2, method: "tools/call", params: { name: "comparar_pasarelas" } }]
    exe = File.expand_path("../exe/pagos-paraguay-mcp", __dir__)
    output, status = Open3.capture2(RbConfig.ruby, "-I", File.expand_path("../lib", __dir__), exe,
                                    stdin_data: messages.map { |message| "#{JSON.generate(message)}\n" }.join)
    first, second = output.lines.map { |line| JSON.parse(line) }

    assert_predicate status, :success?
    assert_equal "pagos-paraguay-mcp", first.dig("result", "serverInfo", "name")
    assert_includes second.dig("result", "content", 0, "text"), "Pagopar"
  end
end
