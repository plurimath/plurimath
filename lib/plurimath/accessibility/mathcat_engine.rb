# frozen_string_literal: true

require "open3"

module Plurimath
  module Accessibility
    # Optional external speech/braille adapter for a MathCAT-compatible
    # command-line executable. MathCAT is not a gem dependency and is never
    # loaded into the Ruby process; the adapter runs the configured command
    # (default `mathcat`, or the PLURIMATH_MATHCAT environment variable) and
    # pipes intent-annotated Presentation MathML on standard input:
    #
    #   mathcat --speech ClearSpeak --mathml -
    #   mathcat --braille nemeth --mathml -
    #
    # The command writes speech or braille text on standard output and exits
    # zero. If a MathCAT build uses a different CLI, pass command: (a
    # wrapper) or speech_argv:/braille_argv: callables that receive the style
    # or braille code and return an argv array. See docs/accessibility.adoc.
    class MathcatEngine
      NAME = :mathcat
      DEFAULT_COMMAND = "mathcat"
      COMMAND_ENV = "PLURIMATH_MATHCAT"

      attr_reader :command

      def initialize(command: nil, speech_argv: nil, braille_argv: nil)
        @command = (command || ENV.fetch(COMMAND_ENV, DEFAULT_COMMAND)).to_s
        @speech_argv = speech_argv
        @braille_argv = braille_argv
      end

      def name
        NAME
      end

      def available?
        !executable.nil?
      end

      # The resolved executable path, or nil when the command is absent.
      def executable
        resolve_executable
      end

      def speech(mathml, style: :clearspeak)
        style_name = speech_style(style)
        argv = if @speech_argv
                 @speech_argv.call(style_name)
               else
                 [resolved_executable!, "--speech", style_name, "--mathml", "-"]
               end
        run(argv, mathml, "speech")
      end

      def braille(mathml, code: :nemeth)
        code_name = braille_code(code)
        argv = if @braille_argv
                 @braille_argv.call(code_name)
               else
                 [resolved_executable!, "--braille", code_name,
                  "--mathml", "-"]
               end
        run(argv, mathml, "braille")
      end

      private

      def speech_style(style)
        return "ClearSpeak" if style.to_s.downcase == "clearspeak"

        style.to_s
      end

      def braille_code(code)
        code.to_s.downcase
      end

      def resolved_executable!
        executable || raise(
          Errors::AccessibilityEngineUnavailable.new(NAME, executable: command),
        )
      end

      def run(argv, mathml, kind)
        stdout, stderr, status = Open3.capture3(*argv, stdin_data: mathml)
        unless status.success?
          raise Errors::AccessibilityEngineFailed.new(
            NAME, status: status.exitstatus, stderr: stderr
          )
        end

        text = stdout.to_s.strip
        if text.empty?
          raise Errors::AccessibilityEngineFailed.new(
            NAME, status: status.exitstatus, stderr: stderr,
                  reason: "the #{kind} command produced no output"
          )
        end

        text
      rescue Errno::ENOENT, Errno::EACCES => e
        raise Errors::AccessibilityEngineUnavailable.new(
          NAME, executable: argv.first
        ), cause: e
      end

      def resolve_executable
        return nil if command.empty?

        if command_path?
          return command if executable_file?(command)

          return candidate_names.find { |name| executable_file?(name) }
        end

        ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).each do |dir|
          next if dir.empty?

          candidate_names.each do |name|
            path = File.join(dir, name)
            return path if executable_file?(path)
          end
        end
        nil
      end

      def command_path?
        separators = [File::SEPARATOR, File::ALT_SEPARATOR].compact
        separators.any? { |separator| command.include?(separator) }
      end

      def candidate_names
        extensions = if Gem.win_platform?
                       ENV.fetch("PATHEXT", ".COM;.EXE;.BAT;.CMD").split(";")
                     else
                       [""]
                     end
        extensions.map { |ext| "#{command}#{ext}" }
      end

      def executable_file?(path)
        return false unless File.file?(path)

        Gem.win_platform? || File.executable?(path)
      end
    end
  end
end
