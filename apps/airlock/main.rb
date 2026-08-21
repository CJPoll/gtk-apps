# frozen_string_literal: true

require 'gtk4'
require 'zeitwerk'

module Airlock; end

loader = Zeitwerk::Loader.new
loader.inflector.inflect('ui' => 'UI')
loader.push_dir(File.expand_path('../../lib', __dir__))
loader.push_dir(__dir__, namespace: Airlock)
loader.ignore(__FILE__)
loader.setup

# Not a layer-shell client: airlock is an ordinary tiled window.

Airlock::Application.new.run(ARGV)
