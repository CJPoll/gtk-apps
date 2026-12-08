# frozen_string_literal: true

require 'yaml'

module TypingTutor
  module Adapters
    # Reads YAML data files (layouts, the lesson plan, lessons) into plain
    # hashes. Domain code validates the hash; this only does the I/O, and
    # turns a missing or unparsable file into one error that names the path.
    module YamlFiles
      class Error < StandardError; end

      module_function

      def read(path)
        YAML.safe_load_file(path, aliases: true)
      rescue Errno::ENOENT
        raise Error, "#{path}: file not found"
      rescue Psych::Exception => e
        raise Error, "#{path}: not valid YAML (#{e.message})"
      end
    end
  end
end
