# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "minitest/autorun"
require "fileutils"
require "json"
require "tmpdir"
require "pagos_paraguay_mcp"

module AppHelper
  # App de ejemplo armada con los archivos que devuelve generar_configuracion.
  def with_app(key, changes = {})
    Dir.mktmpdir do |dir|
      gateway = PagosParaguayMcp::Gateway.find(key)
      write(dir, "config/application.rb", "module Tienda\n  class Application < Rails::Application\n  end\nend\n")
      write(dir, "Gemfile", %(gem "rails"\ngem "turbo-rails"\ngem "#{gateway.gem_name}"\n))
      write(dir, "app/views/orders/show.html.erb", <<~ERB)
        <%= button_to "Pagar", order_payments_path(@order), form: { data: { turbo: false } } %>
      ERB
      PagosParaguayMcp::SetupGuide.new(gateway).files.each { |block| write(dir, block.path, block.code) }
      changes.each { |path, change| apply(dir, path, change) }
      yield dir
    end
  end

  def review(dir, key)
    gateway = PagosParaguayMcp::Gateway.find(key)
    PagosParaguayMcp::Review.new(dir, gateways: [gateway]).results.fetch(gateway).first
  end

  def write(dir, path, content)
    file = File.join(dir, path)
    FileUtils.mkdir_p(File.dirname(file))
    File.write(file, content)
  end

  private

  # Un texto reemplaza el archivo, nil lo borra y [antes, después] cambia una parte.
  def apply(dir, path, change)
    file = File.join(dir, path)
    return File.delete(file) if change.nil?
    return write(dir, path, change) if change.is_a?(String)

    content = File.read(file)
    raise "#{path} no contiene #{change.first.inspect}" unless content.include?(change.first)

    File.write(file, content.sub(change.first) { change.last })
  end
end

# Define un test por caso: pasarela, nivel, parte del mensaje y qué se rompe en la app de ejemplo.
module ReviewCases
  SECRET = "k9Zq4Lw8Tn2Vb7Xc"

  def define_cases(cases)
    cases.each do |name, (key, level, text, changes)|
      define_method(:"test_finds_#{name}") do
        with_app(key, changes) do |dir|
          all = review(dir, key)
          found = all.select { |finding| finding.level == level && finding.message.include?(text) }

          assert_equal 1, found.size, all.map(&:to_a).inspect
          refute_includes PagosParaguayMcp::Review.new(dir).to_s, SECRET
          all.each { |finding| assert PagosParaguayMcp::Gateway.find(key).docs.page(finding.page), finding.page }
        end
      end
    end
  end
end

Minitest::Test.include(AppHelper)
