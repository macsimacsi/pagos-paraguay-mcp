# frozen_string_literal: true

require "test_helper"
require "ripper"
require "rails"
require "action_controller/railtie"
require "bancard-rails"
require "pagopar-rails"
require_relative "../tasks/docs_sync"

# Compara lo que dice el MCP con el código real de las gemas, en el commit de pasarelas/versiones.yml.
class GemsTest < Minitest::Test
  GATEWAYS = PagosParaguayMcp::Gateway.all

  def gem_dir(gateway)
    Gem.loaded_specs.fetch(gateway.gem_name).full_gem_path
  end

  def test_docs_are_the_ones_in_the_gem
    GATEWAYS.each do |gateway|
      dir = File.join(DocsSync::ROOT, gateway.key)
      copied = Dir["#{dir}/*.md"].to_h { |file| [File.basename(file), DocsSync.read(file)] }

      assert_equal DocsSync.pages(gem_dir(gateway)), copied, "Corré `bundle exec rake docs:sync`"
    end
  end

  def test_docs_do_not_include_restricted_data
    Dir["#{DocsSync::ROOT}/**/*"].select { |file| File.file?(file) }.each do |file|
      refute_match DocsSync::RESTRICTED, DocsSync.read(file), file
    end
  end

  # "S" con otro código también es un rechazo.
  def test_docs_do_not_say_that_only_n_is_a_rejection
    assert_includes DocsSync.read("#{DocsSync::ROOT}/bancard/tarjetas.md"), '`"S"` con otro código'
    refute_includes DocsSync.read("#{DocsSync::ROOT}/bancard/tarjetas.md"), '`"N"` es rechazado'
  end

  def test_sync_fails_if_restricted_data_remains
    assert_raises(RuntimeError) { DocsSync.clean("Usá 1111 2222 3333 4444", "x.md") }
    assert_raises(RuntimeError) { DocsSync.clean("Desde 8.8.8.8", "x.md") }
  end

  def test_generated_ruby_is_valid_and_uses_real_options_and_methods
    GATEWAYS.each do |gateway|
      mod = Object.const_get(gateway.name)
      ruby = PagosParaguayMcp::SetupGuide.new(gateway).files.select { |block| block.language == "ruby" }

      ruby.each do |block|
        refute_nil Ripper.sexp(block.code), "#{gateway.key}: #{block.path}"
        block.code.scan(/#{gateway.name}\.client\.(\w+)/).flatten.each do |name|
          assert_includes mod::Client.public_instance_methods, name.to_sym
        end
      end
      initializer = ruby.find { |block| block.path == "config/initializers/#{gateway.key}.rb" }
      options = initializer.code.scan(/config\.(\w+)\s*=/).flatten

      assert_includes options, gateway.callback
      options.each { |name| assert_respond_to mod.configuration, "#{name}=" }
    end
  end

  def test_mount_line_is_the_one_from_the_install_generator
    GATEWAYS.each do |gateway|
      generator = File.read("#{gem_dir(gateway)}/lib/generators/#{gateway.key}/install/install_generator.rb")

      assert_includes generator, "route '#{gateway.mount_line}'"
      assert_includes PagosParaguayMcp::SetupGuide.new(gateway).to_s, gateway.mount_line
    end
  end

  def test_initializer_sets_the_same_basic_options_as_the_template
    GATEWAYS.each do |gateway|
      template = File.read("#{gem_dir(gateway)}/lib/generators/#{gateway.key}/install/templates/#{gateway.key}.rb")
      expected = template.scan(/^  config\.(\w+)\s*=/).flatten.grep_v(/\A(qr_|commerce_)/)
      actual = PagosParaguayMcp::SetupGuide.new(gateway).files.find { |b| b.path == "config/initializers/#{gateway.key}.rb" }

      expected.each { |name| assert_match(/config\.#{name}\s*=/, actual.code, gateway.key) }
    end
  end

  def test_gateway_facts_match_the_code
    GATEWAYS.each do |gateway|
      mod = Object.const_get(gateway.name)

      assert mod.const_defined?(gateway.notice_class)
      controller = File.read(Dir["#{gem_dir(gateway)}/app/controllers/**/*.rb"].first)

      assert_includes controller, %("#{gateway.event}")
      assert_includes mod::Client.public_instance_methods, gateway.query_example.split(".").last.to_sym
      start = mod::Client.public_instance_methods(false).flat_map { |m| mod::Client.instance_method(m).parameters }

      assert_includes start.map(&:last), gateway.identifier.to_sym
    end
  end

  def test_form_hosts_match_the_code
    assert_equal PagosParaguayMcp::Gateway.find("bancard").frame_hosts, Bancard::Configuration::VPOS_URLS
  end
end
