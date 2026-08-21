# frozen_string_literal: true

require 'minitest/autorun'
require 'zeitwerk'

# Domain tests need no GTK: Zeitwerk autoloads only the constants a test
# references, so GTK-dependent UI classes are never loaded here.
module Portland; end
module HyprManager; end
module Airlock; end

loader = Zeitwerk::Loader.new
loader.inflector.inflect('ui' => 'UI')
# lib/ carries no namespace prefix: Network::… and GtkKit::… are top-level.
loader.push_dir(File.expand_path('../lib', __dir__))
loader.push_dir(File.expand_path('../apps/portland', __dir__), namespace: Portland)
loader.push_dir(File.expand_path('../apps/hypr-manager', __dir__), namespace: HyprManager)
loader.push_dir(File.expand_path('../apps/airlock', __dir__), namespace: Airlock)
loader.setup

# Exposed so autoloading_test can assert the roots above stay wired up.
TEST_LOADER = loader
