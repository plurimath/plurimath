# frozen_string_literal: true

module Plurimath
  module Autoformalization
    # Parses +text+ in an input notation through Plurimath::Math.parse and
    # writes the requested canonical target notations through the existing
    # writers. Every refusal becomes a structured Diagnostic; the public
    # entry point never raises for input it was asked to judge.
    module Normalizer
      TARGET_WRITERS = {
        "asciimath" => ->(formula, _options) { formula.to_asciimath },
        "latex" => ->(formula, _options) { formula.to_latex },
        "unicode" => ->(formula, _options) { formula.to_unicodemath },
        "html" => ->(formula, _options) { formula.to_html },
        "mathml" => ->(formula, _options) { formula.to_mathml },
        "omml" => ->(formula, _options) { formula.to_omml },
        "unitsml" => lambda do |formula, _options|
          formula.to_mathml(unitsml: { xml: true })
        end,
        "openmath" => lambda do |formula, options|
          formula.to_openmath(version: options.fetch(:version, 2))
        end,
        "content_mathml" => lambda do |formula, options|
          formula.to_content_mathml(version: options.fetch(:version, 2))
        end,
      }.freeze

      module_function

      def normalize(text, notation, targets: Autoformalization::DEFAULT_TARGETS)
        notation_name = notation_name(notation)
        diagnostics = []
        check_text!(text, diagnostics)
        target_names = resolve_targets(targets, diagnostics)
        return failure(notation_name, text, diagnostics) unless diagnostics.empty?

        formula, stats = parse!(text, notation, diagnostics)
        return failure(notation_name, text, diagnostics) if formula.nil?

        outputs = write_outputs(formula, target_names, diagnostics)
        NormalForm.new(notation: notation_name, text: text, model: formula,
                       outputs: outputs, stats: stats,
                       diagnostics: diagnostics)
      end

      # The canonical String name of +notation+, or its String form when the
      # notation is unknown (validation reports invalid_notation).
      def notation_name(notation)
        return notation.to_s if notation.is_a?(String) || notation.is_a?(Symbol)

        notation.inspect
      end

      def failure(notation_name, text, diagnostics)
        NormalForm.new(notation: notation_name, text: text,
                       diagnostics: diagnostics)
      end

      def check_text!(text, diagnostics)
        unless text.is_a?(String) && text.valid_encoding?
          diagnostics << Diagnostic.new(
            code: "invalid_input",
            message: "input must be a String with valid encoding",
          )
          return
        end
        unless text.encoding.ascii_compatible?
          diagnostics << Diagnostic.new(
            code: "invalid_input",
            message: "input encoding must be UTF-8 or ASCII-compatible",
          )
          return
        end
        return unless text.strip.empty?

        diagnostics << Diagnostic.new(code: "empty_input",
                                      message: "input is blank")
      end

      def resolve_targets(targets, diagnostics)
        list = normalize_target_list(targets, diagnostics)
        return [] if list.nil?

        list = list.uniq
        if list.empty?
          diagnostics << Diagnostic.new(
            code: "invalid_option",
            message: "targets must list at least one writable notation",
          )
          return []
        end

        writable = Autoformalization.writable_notations
        list.each do |target|
          next if writable.include?(target)

          diagnostics << Diagnostic.new(
            code: "unsupported_target",
            message: "notation #{target.inspect} has no writer; " \
                     "writable targets: #{writable.join(', ')}",
          )
        end
        list
      end

      def normalize_target_list(targets, diagnostics)
        raw = targets.is_a?(Array) ? targets : [targets]
        raw.map do |target|
          unless target.is_a?(String) || target.is_a?(Symbol)
            diagnostics << Diagnostic.new(
              code: "invalid_option",
              message: "target notations must be strings or symbols",
            )
            return nil
          end
          target.to_s
        end
        
      end

      def parse!(text, notation, diagnostics)
        return [nil, nil] unless notation_known?(notation, diagnostics)

        formula = Math.parse(text, notation.to_sym)
        stats = { "bytes" => text.bytesize }.merge(ModelStats.measure(formula))
        [formula, stats]
      rescue Math::MissingDependencyError => e
        diagnostics << diagnostic_for("missing_dependency", e)
        [nil, nil]
      rescue Math::InvalidTypeError => e
        diagnostics << diagnostic_for("invalid_notation", e)
        [nil, nil]
      rescue Math::ParseError => e
        diagnostics << parse_diagnostic(e)
        [nil, nil]
      rescue SystemStackError => e
        diagnostics << Diagnostic.new(
          code: "depth_exceeded",
          message: "input nesting exceeded the parser stack limit",
          cause: e,
        )
        [nil, nil]
      rescue StandardError => e
        diagnostics << internal_diagnostic(e)
        [nil, nil]
      end

      def notation_known?(notation, diagnostics)
        unless notation.is_a?(String) || notation.is_a?(Symbol)
          diagnostics << Diagnostic.new(
            code: "invalid_notation",
            message: "notation must be a String or Symbol; valid notations: " \
                     "#{Autoformalization.input_notations.join(', ')}",
          )
          return false
        end
        return true if Math.valid_type?(notation)

        diagnostics << Diagnostic.new(
          code: "invalid_notation",
          message: "unknown notation #{notation.inspect}; valid notations: " \
                   "#{Autoformalization.input_notations.join(', ')}",
        )
        false
      end

      def diagnostic_for(code, error)
        Diagnostic.new(code: code, message: error.message.to_s.strip,
                       cause: error)
      end

      def parse_diagnostic(error)
        detail = (error.cause&.message || error.message).to_s.strip
        Diagnostic.new(
          code: "parse_error",
          message: detail,
          byte_offset: error.byte_offset,
          char_offset: error.char_offset,
          category: error.category,
          cause: error.cause || error,
        )
      end

      def internal_diagnostic(error)
        Diagnostic.new(
          code: "internal_error",
          message: "internal error: #{error.class}: #{error.message}",
          cause: error,
        )
      end

      def write_outputs(formula, target_names, diagnostics)
        target_names.each_with_object({}) do |target, outputs|
          writer = TARGET_WRITERS.fetch(target)
          begin
            outputs[target] = writer.call(formula, {})
          rescue Openmath::UnsupportedError,
                 Errors::UnsupportedSerialization => e
            diagnostics << Diagnostic.new(
              code: "unsupported_output",
              message: "cannot write #{target} output: #{e.message}".strip,
              cause: e,
            )
          rescue Math::MissingDependencyError => e
            diagnostics << Diagnostic.new(
              code: "missing_dependency",
              message: e.message.to_s.strip, cause: e
            )
          rescue Math::ParseError => e
            detail = (e.cause&.message || e.message).to_s.strip
            diagnostics << Diagnostic.new(
              code: "write_error",
              message: "cannot write #{target} output: #{detail}",
              byte_offset: e.byte_offset, char_offset: e.char_offset,
              category: e.category, cause: e.cause || e
            )
          rescue SystemStackError => e
            diagnostics << Diagnostic.new(
              code: "depth_exceeded",
              message: "target writer recursion exceeded the stack limit",
              cause: e,
            )
          rescue StandardError => e
            diagnostics << Diagnostic.new(
              code: "write_error",
              message: "cannot write #{target} output: " \
                       "#{e.class}: #{e.message}".strip,
              cause: e,
            )
          end
        end
      end
    end
  end
end
