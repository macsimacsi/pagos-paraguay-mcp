# frozen_string_literal: true

require "bundler/gem_tasks"
require "rake/testtask"
require_relative "tasks/docs_sync"

Rake::TestTask.new(:test) do |t|
  t.libs << "test" << "lib"
  t.test_files = FileList["test/**/*_test.rb"]
end

namespace :docs do
  desc "Copia la documentación publicada en main de cada gema a pasarelas/"
  task(:sync) { DocsSync.run }
end

task default: :test
