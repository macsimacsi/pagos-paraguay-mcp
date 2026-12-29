# frozen_string_literal: true

source "https://rubygems.org"

gemspec

gem "minitest", "~> 5.20"
gem "rake"
gem "rubocop", require: false

# Las gemas en el commit del que salió pasarelas/: los tests comparan contra su código real.
require "yaml"
YAML.load_file(File.join(__dir__, "pasarelas/versiones.yml")).each do |key, source|
  gem "#{key}-rails", github: "macsimacsi/#{key}-rails", ref: source["commit"], require: false
end
gem "actionpack", ">= 7.1"
gem "railties", ">= 7.1"
