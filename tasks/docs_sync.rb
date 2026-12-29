# frozen_string_literal: true

require "fileutils"
require "open3"
require "tmpdir"
require "yaml"

# Copia docs/*.md y las reglas de AGENTS.md de cada gema a pasarelas/, con el commit de origen.
# Falla si encuentra tarjetas de prueba o IPs, que algunas pasarelas entregan solo a sus comercios.
module DocsSync
  ROOT = File.expand_path("../pasarelas", __dir__)
  KEYS = %w[bancard pagopar].freeze

  # Tarjetas de prueba, completas o por terminación, e IPs públicas (menos las reservadas para ejemplos).
  RESTRICTED = /\b\d{4}\ \d{4}\ \d{4}\ \d{4}\b|\bterminada\ en\ \d{4}|
                \b(?!203\.0\.113\.|198\.51\.100\.|127\.|10\.)(?:\d{1,3}\.){3}\d{1,3}\b/x

  # Errores conocidos de la documentación. En staging, el 28/12/2026, Bancard informó un rechazo con
  # response "S" y response_code "51". Cuando la gema lo corrija, estas líneas dejan de encontrar algo: borralas.
  CORRECTIONS = [
    ['es aprobado, `"N"` es rechazado (el motivo está en `response_description`).',
     'es aprobado. Cualquier otro resultado es un rechazo: `"N"`, o `"S"` con otro código, como `"51"` por fondos ' \
     'insuficientes. `"S"` significa que Bancard procesó el pago, no que lo aprobó. El motivo está en ' \
     "`response_description` y `extended_response_description`."],
    ['Para probar un rechazo, cambiá `response` a `"N"` y `response_code` a otro valor.',
     'Para probar un rechazo, cambiá `response_code` a otro valor, como `"51"`. Probalo con `response` en `"N"` y ' \
     'también en `"S"`, porque Bancard puede mandar los dos.']
  ].freeze

  module_function

  def run(root = ROOT)
    sources = KEYS.to_h do |key|
      Dir.mktmpdir do |dir|
        git("clone", "--quiet", "--depth", "1", "https://github.com/macsimacsi/#{key}-rails", dir)
        copy(dir, File.join(root, key))
        [key, { "version" => File.read("#{dir}/lib/#{key}/version.rb")[/VERSION = "(.+)"/, 1],
                "commit" => git("-C", dir, "rev-parse", "HEAD").strip }]
      end
    end
    File.write(File.join(root, "versiones.yml"), "# Generado por `rake docs:sync`. No lo edites.\n#{sources.to_yaml}")
  end

  def copy(gem_dir, target)
    FileUtils.rm_rf(target)
    FileUtils.mkdir_p(target)
    pages(gem_dir).each { |name, text| File.write(File.join(target, name), text) }
  end

  # Nombre y contenido de cada página, ya sin datos restringidos.
  def pages(gem_dir)
    docs = Dir["#{gem_dir}/docs/*.md"].to_h { |file| [File.basename(file), clean(read(file), file)] }
    docs.merge("reglas.md" => clean(rules(read("#{gem_dir}/AGENTS.md")), "AGENTS.md"))
  end

  def clean(text, file)
    text = CORRECTIONS.reduce(text) do |result, (pattern, replacement)|
      result.gsub(pattern, replacement)
    end
    raise "#{file} todavía tiene tarjetas de prueba o IPs: sacalas antes de copiar" if text.match?(RESTRICTED)

    text
  end

  # De AGENTS.md interesa lo que es para quien integra, no para quien cambia la gema.
  def rules(text)
    body = text[/^## Si estás integrando.*?(?=^## Si estás cambiando)/m] or raise "AGENTS.md cambió de estructura"
    <<~HEADER + body.sub(/\A.*\n/, "").strip.gsub("](docs/", "](").concat("\n")
      ---
      title: Reglas de integración
      description: Lo que un agente tiene que respetar, lo que falta verificar y lo que decide una persona.
      ---
    HEADER
  end

  def read(file)
    File.read(file, encoding: "UTF-8")
  end

  def git(*args)
    output, status = Open3.capture2("git", *args)
    raise "git #{args.first} falló" unless status.success?

    output
  end
end
