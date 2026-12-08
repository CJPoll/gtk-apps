# frozen_string_literal: true

require 'minitest/autorun'
require 'zeitwerk'

# Domain tests need no GTK: Zeitwerk autoloads only the constants a test
# references, so GTK-dependent UI classes are never loaded here.
module Portland; end
module HyprManager; end
module Bar; end
module TypingTutor; end
module Airlock; end

loader = Zeitwerk::Loader.new
loader.inflector.inflect('ui' => 'UI')
# lib/ carries no namespace prefix: Network::… and GtkKit::… are top-level.
loader.push_dir(File.expand_path('../lib', __dir__))
loader.push_dir(File.expand_path('../apps/portland', __dir__), namespace: Portland)
loader.push_dir(File.expand_path('../apps/hypr-manager', __dir__), namespace: HyprManager)
loader.push_dir(File.expand_path('../apps/bar', __dir__), namespace: Bar)
loader.push_dir(File.expand_path('../apps/typing-tutor', __dir__), namespace: TypingTutor)
# tools/ holds CLI scripts and main.rb boots GTK: neither defines a constant.
loader.ignore(File.expand_path('../apps/typing-tutor/tools', __dir__),
              File.expand_path('../apps/typing-tutor/main.rb', __dir__))
loader.push_dir(File.expand_path('../apps/airlock', __dir__), namespace: Airlock)
# main.rb boots GTK and defines no constant (as typing-tutor's).
loader.ignore(File.expand_path('../apps/airlock/main.rb', __dir__))
loader.setup

# Exposed so autoloading_test can assert the roots above stay wired up.
TEST_LOADER = loader
