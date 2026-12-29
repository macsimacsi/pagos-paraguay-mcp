# frozen_string_literal: true

require "pathname"
require "ripper"

module PagosParaguayMcp
  # Lectura acotada de una app Rails. Nunca abre credenciales, claves ni archivos .env,
  # y no sigue enlaces simbólicos que salgan del proyecto.
  class Project
    PATTERNS = ["Gemfile", "app/**/*.{rb,erb,haml,slim,js,ts,jbuilder}", "config/**/*.{rb,yml,yaml}",
                "lib/**/*.{rb,rake}", "db/schema.rb", "db/structure.sql", "script/**/*.rb",
                "{test,spec}/**/*.rb"].freeze
    PRIVATE = %r{(\A|/)(credentials|secrets)[^/]*\.(yml|yaml|enc)\z|(\A|/)credentials/|(\A|/)\.env|\.key\z}
    MAX_BYTES = 500_000
    MAX_FILES = 5_000

    # `raw` es el archivo tal cual; `code` es lo mismo sin comentarios y con las mismas líneas.
    SourceFile = Struct.new(:path, :raw, :code) do
      def test?
        path.start_with?("test/", "spec/")
      end

      def line_at(offset, text = code)
        text[0...offset].count("\n") + 1
      end
    end
    Match = Struct.new(:file, :line, :data)

    attr_reader :root, :skipped

    def initialize(path)
      @root = Pathname(path).expand_path.realpath
      unless exist?("config/application.rb")
        raise Error,
              "No parece una app Rails: falta config/application.rb en #{path}"
      end
    rescue Errno::ENOENT, Errno::ENOTDIR, Errno::EACCES
      raise Error, "No se puede abrir la carpeta #{path}"
    end

    def exist?(path)
      @root.join(path).file?
    end

    def files
      @files ||= load_files
    end

    # Archivos de la app, sin los tests.
    def app_files(prefix = nil)
      files.reject { |file| file.test? || (prefix && !file.path.start_with?(*prefix)) }
    end

    # Busca en el código sin comentarios.
    def matches(pattern, prefix = nil)
      app_files(prefix).flat_map do |file|
        file.code.to_enum(:scan, pattern).map do
          data = Regexp.last_match
          Match.new(file, file.line_at(data.begin(0)), data)
        end
      end
    end

    def match?(pattern, prefix = nil)
      app_files(prefix).any? { |file| file.code.match?(pattern) }
    end

    def file(path)
      files.find { |file| file.path == path }
    end

    # Solo pregunta si está ignorado; no abre el archivo.
    def ignored?(*names)
      gitignore = @root.join(".gitignore")
      return false unless gitignore.file?

      lines = gitignore.read(encoding: "UTF-8").scrub.lines.map { |line| line.strip.delete_prefix("/") }
      lines.intersect?(names)
    end

    private

    def load_files
      paths = PATTERNS.flat_map { |pattern| Dir.glob(pattern, base: @root.to_s) }.uniq
                      .grep_v(PRIVATE).select { |path| readable?(path) }
      @skipped = [paths.size - MAX_FILES, 0].max
      paths.first(MAX_FILES).map do |path|
        raw = @root.join(path).read(encoding: "UTF-8").scrub
        SourceFile.new(path, raw, strip_comments(path, raw))
      end
    end

    def readable?(path)
      real = @root.join(path).realpath
      real.file? && real.readable? && real.size <= MAX_BYTES && real.to_s.start_with?("#{@root}/") &&
        !real.to_s.match?(PRIVATE)
    rescue SystemCallError
      false
    end

    def strip_comments(path, raw)
      case File.extname(path)
      when ".rb", ".rake", "", ".jbuilder" then strip_ruby(raw)
      when ".erb" then raw.gsub(/<%#.*?%>|<!--.*?-->/m) { |text| blank(text) }
      when ".js", ".ts" then raw.gsub(%r{^[ \t]*//[^\n]*|/\*.*?\*/}m) { |text| blank(text) }
      when ".yml", ".yaml" then raw.gsub(/^\s*#.*$/) { |text| blank(text) }
      else raw
      end
    end

    def strip_ruby(raw)
      Ripper.lex(raw).map do |_, type, text, _|
        %i[on_comment on_embdoc_beg on_embdoc on_embdoc_end].include?(type) ? blank(text) : text
      end.join
    end

    def blank(text)
      text.gsub(/[^\n]/, " ")
    end
  end
end
