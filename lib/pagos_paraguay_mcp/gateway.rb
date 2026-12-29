# frozen_string_literal: true

module PagosParaguayMcp
  # Todo lo que cambia de una empresa a otra. Sumar una pasarela es sumar una clase
  # en gateways/ y su documentación en pasarelas/.
  class Gateway
    @all = []

    class << self
      attr_reader :all

      def inherited(subclass)
        super
        Gateway.all << subclass.new
      end

      def keys = all.map(&:key)

      def find(key)
        all.find { |gateway| gateway.key == key } or raise Error, "Pasarela desconocida. Usá: #{keys.join(', ')}"
      end
    end

    # Cada subclase define: name, notices_page, hosts, manual_steps, comparison y checks_class.
    def key = name.downcase
    def gem_name = "#{key}-rails"
    def repository = "macsimacsi/#{gem_name}"
    def mount_line = %(mount #{name}::Engine => "/#{key}")

    def docs
      @docs ||= Documentation.new(key)
    end

    def used_in?(project)
      project.match?(/["']#{gem_name}["']|\b#{name}(::|\.)[A-Za-z]/)
    end

    def checks(project)
      checks_class.new(self, project)
    end
  end
end
