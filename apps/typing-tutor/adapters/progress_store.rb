# frozen_string_literal: true

require 'fileutils'
require 'json'

module TypingTutor
  module Adapters
    # The progress file (JSON). Reads and writes plain hashes; Domain::Progress
    # gives them meaning. The path is injected, so tests use a temp dir.
    class ProgressStore
      class Corrupt < StandardError; end

      # ${XDG_STATE_HOME:-~/.local/state}/typing-tutor/progress.json, from
      # the environment hash given (ENV in the app).
      def self.default_path(env)
        base = env['XDG_STATE_HOME'].to_s
        base = File.join(env.fetch('HOME'), '.local', 'state') if base.empty?
        File.join(base, 'typing-tutor', 'progress.json')
      end

      attr_reader :path

      def initialize(path)
        @path = path
      end

      # The stored hash, or nil when no file exists yet.
      def load
        JSON.parse(File.read(@path))
      rescue Errno::ENOENT
        nil
      rescue JSON::ParserError => e
        raise Corrupt, "#{@path}: not valid JSON (#{e.message.lines.first&.strip})"
      end

      # Atomic: a temp file in the same directory, then rename, so a crash
      # mid-write never leaves a half-written progress file. Mode 0600.
      def save(hash)
        dir = File.dirname(@path)
        FileUtils.mkdir_p(dir)
        tmp = File.join(dir, ".#{File.basename(@path)}.#{Process.pid}.tmp")
        File.open(tmp, File::WRONLY | File::CREAT | File::TRUNC, 0o600) do |f|
          f.write(JSON.pretty_generate(hash))
          f.flush
          f.fsync
        end
        File.rename(tmp, @path)
      ensure
        File.delete(tmp) if tmp && File.exist?(tmp)
      end
    end
  end
end
