# frozen_string_literal: true

require "yaml"

module PagosParaguayMcp
  # Documentación de una pasarela, copiada de su gema con `rake docs:sync`.
  class Documentation
    ROOT = File.expand_path("../../pasarelas", __dir__)
    SOURCES = YAML.load_file(File.join(ROOT, "versiones.yml")).freeze

    Page = Struct.new(:id, :title, :description, :body)
    Section = Struct.new(:page, :heading, :text)
    Block = Struct.new(:path, :language, :code)
    Result = Struct.new(:gateway, :section, :score)

    # Palabras que usa quien pregunta y los términos que usan los docs.
    SYNONYMS = {
      "webhook" => %w[aviso notificacion confirmacion], "callback" => %w[aviso notificacion confirmacion],
      "ipn" => %w[aviso notificacion confirmacion], "refund" => %w[reversa rollback],
      "devolucion" => %w[reversa rollback], "devolver" => %w[reversa rollback], "reembolso" => %w[reversa rollback],
      "anular" => %w[reversa rollback], "sandbox" => %w[staging pruebas], "token" => %w[alias_token],
      "suscripcion" => %w[tarjetas guardada], "recurrente" => %w[tarjetas guardada],
      "polling" => %w[conciliacion], "cron" => %w[conciliacion], "credenciales" => %w[claves]
    }.freeze
    STOPWORDS = %w[a al ante como con cual cuando de del donde el en es esta hay hago la las lo los me mi
                   no o para pero por puede puedo que se si sin son su tengo un una uso y].freeze

    def self.normalize(text)
      text.unicode_normalize(:nfd).gsub(/\p{Mn}/, "").downcase
    end

    def self.tokens(text)
      normalize(text).scan(/[a-z0-9_]+/).reject { |word| STOPWORDS.include?(word) }.map { |word| stem(word) }
    end

    # Alcanza para juntar singular y plural.
    def self.stem(word)
      word.length > 4 ? word.sub(/(?<=[^aeiou])es\z|s\z/, "") : word
    end

    # Busca en varias pasarelas a la vez, con los pesos calculados sobre todo lo buscado.
    def self.search(gateways, query, limit: 5)
      terms = query_terms(query)
      entries = gateways.flat_map { |gateway| gateway.docs.index.map { |section, counts| [gateway, section, counts] } }
      weights = terms.to_h { |term, _| [term, inverse_frequency(entries, term)] }

      results = entries.filter_map do |gateway, section, counts|
        score = score(terms, weights, counts)
        Result.new(gateway, section, score) if score.positive?
      end
      results.sort_by.with_index { |result, i| [-result.score, i] }.first(limit)
    end

    def self.query_terms(query)
      words = tokens(query).uniq
      related = words.flat_map { |word| tokens(synonyms.fetch(word, []).join(" ")) }
      related.to_h { |word| [word, 0.5] }.merge(words.to_h { |word| [word, 1.0] })
    end

    def self.score(terms, weights, counts)
      terms.sum { |term, boost| boost * weights[term] * (counts[term] / (counts[term] + 1.5)) }
    end

    def self.synonyms
      @synonyms ||= SYNONYMS.transform_keys { |word| stem(word) }
    end

    def self.inverse_frequency(entries, term)
      found = entries.count { |_, _, counts| counts[term].positive? }
      found.zero? ? 0 : Math.log(1 + (entries.size.to_f / found))
    end
    private_class_method :query_terms, :score, :synonyms, :inverse_frequency

    def initialize(key)
      @directory = File.join(ROOT, key)
      @source = SOURCES.fetch(key)
    end

    def version = @source["version"]
    def commit = @source["commit"]

    def pages
      @pages ||= Dir[File.join(@directory, "*.md")].map { |file| parse(file) }
    end

    # Acepta el nombre o un enlace, como `errores.md#sintomas`.
    def page(id)
      name = id.to_s.sub(/#.*\z/, "").delete_suffix(".md")
      pages.find { |page| page.id == name }
    end

    def sections
      @sections ||= pages.flat_map { |page| split(page) }
    end

    # Secciones con la cantidad de veces que aparece cada palabra. El título pesa más.
    def index
      @index ||= sections.map do |section|
        words = self.class.tokens("#{"#{section.page.title} #{section.heading} " * 3}#{section.text}")
        [section, Hash.new(0).merge(words.tally)]
      end
    end

    # Bloques de código que dicen en su primera línea a qué archivo van.
    def files
      pages.flat_map do |page|
        page.body.scan(/^```(\w+)\n(.*?)^```/m).filter_map do |language, code|
          path = file_path(code)
          Block.new(path, language, code) if path
        end
      end
    end

    private

    def parse(file)
      front_matter, body = File.read(file, encoding: "UTF-8").match(/\A---\n(.*?)\n---\n(.*)\z/m).captures
      data = YAML.safe_load(front_matter)
      Page.new(File.basename(file, ".md"), data["title"], data["description"], body)
    end

    # Corta por títulos, sin confundirlos con comentarios dentro del código.
    def split(page)
      sections = [Section.new(page, nil, +"")]
      fenced = false
      page.body.each_line do |line|
        fenced = !fenced if line.start_with?("```")
        if !fenced && (heading = line[/\A\#{2,3} (.+)/, 1])
          sections << Section.new(page, heading, +"")
        else
          sections.last.text << line
        end
      end
      sections.reject { |section| section.text.strip.empty? }
    end

    def file_path(code)
      return "config/routes.rb" if code.start_with?("Rails.application.routes.draw")

      code[%r{\A(?:#|//|<%#) ((?:app|config|db|test|script)/[\w./]+)}, 1]
    end
  end
end
