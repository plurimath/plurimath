# frozen_string_literal: true

module Plurimath
  module Math
    module Symbols
      class Symbol < Core
        autoload :DisplayTreeMethods, "plurimath/math/symbols/symbol/display_tree_methods"

        extend SymbolDocumentation

        attribute :value, :string
        attribute :slashed, :boolean
        attribute :mini_sub_sized, :boolean
        attribute :mini_sup_sized, :boolean
        attribute :options, :hash

        # Options keep their key types, which JSON would turn into strings,
        # so they are written and read back through Core.dump_keys and
        # Core.load_keys.
        key_value do
          map "__class", to: :__class
          map "value", to: :value
          map "slashed", to: :slashed
          map "mini_sub_sized", to: :mini_sub_sized
          map "mini_sup_sized", to: :mini_sup_sized
          map "options", with: { to: :options_to_kv, from: :options_from_kv }
        end

        def options_to_kv(model, doc)
          options = model.instance_variable_get(:@options)
          doc["options"] = Core.dump_keys(options, stringify: false) if options.is_a?(::Hash)
        end

        def options_from_kv(model, value)
          model.instance_variable_set(:@options, Core.load_keys(value))
        end

        INPUT = {}.freeze

        # Thick space (5/18 em) as a MathML 4 length. MathML 4 dropped the
        # named space `thickmathspace`, so plurimath emits the numeric form.
        THICK_RSPACE = "0.2778em"
        # Values read as an explicit thick space; the named form still
        # arrives in MathML 3 input.
        THICK_RSPACE_VALUES = [THICK_RSPACE, "thickmathspace"].freeze

        def initialize(sym = nil,
                       slashed = nil,
                       mini_sub_sized: false,
                       mini_sup_sized: false,
                       options: {},
                       lutaml_register: nil)
          @lutaml_register = lutaml_register if lutaml_register
          @using_default = {}
          @value = sym.is_a?(Array) ? sym.join : sym&.to_s
          @slashed = slashed if slashed
          @mini_sub_sized = mini_sub_sized if mini_sub_sized
          @mini_sup_sized = mini_sup_sized if mini_sup_sized
          @options = options unless options.empty?
        end

        def ==(object)
          object.respond_to?(:value) &&
            object.class == self.class &&
            comparable_value(object) == comparable_value(self) &&
            object.slashed == slashed &&
            object.mini_sub_sized == mini_sub_sized &&
            object.mini_sup_sized == mini_sup_sized &&
            object.options == options
        end

        # The markup readers keep a token's text as entity references, so the
        # symbol tables match. A text notation takes the characters: an
        # entity reference is neither AsciiMath nor LaTeX.
        def to_asciimath(**)
          return "" if value.nil?

          Utility.html_entity_to_unicode(value)
        end

        def value=(value)
          @value = value.is_a?(Array) ? value.join : value&.to_s
        end

        def to_mathml_without_math_tag(_intent, **)
          attributes = {}
          if value&.include?("&#x2147;")
            attributes[:intent] = Utility.html_entity_to_unicode(value)
          end
          # `rspace` is an operator attribute: MathML 4 allows it on `mo` (and
          # `mpadded`), never on `mi`. A generic token that carries one must
          # therefore serialize as `mo`, whatever produced it.
          rspace = @options&.[](:rspace)
          attributes[:rspace] = rspace unless rspace.nil?
          tag_name = rspace.nil? ? "mi" : "mo"
          attributes.merge!(mathml_style_attributes) if tag_name == "mi"
          token_tag = xml_element(tag_name, attributes: attributes)
          return token_tag if ["{:", ":}"].include?(value)

          value ? token_tag << value : token_tag
        end

        # Explicit style signal for MathML token output (plurimath#129).
        # `options[:mathvariant]` is a caller-chosen style and always wins.
        # Otherwise `options[:constant]` marks the token as a constant and
        # renders it upright. With neither, nothing is added, so ordinary
        # variables keep the renderer or profile default.
        def mathml_style_attributes
          variant = @options&.[](:mathvariant)
          return { mathvariant: variant.to_s } unless variant.nil?
          return { mathvariant: "normal" } if @options&.[](:constant)

          {}
        end

        def to_latex(**)
          returned = specific_values
          return returned if returned

          Utility.html_entity_to_unicode(value)
        end

        def to_html(**)
          value
        end

        def to_omml_without_math_tag(_, **)
          # Office Math represents thick spacing with U+2004. Keep this
          # explicit request separate from ordinary invisible multiplication.
          if value == "&#x2062;" &&
              THICK_RSPACE_VALUES.include?(@options&.[](:rspace))
            return "&#x2004;"
          end
          # TODO: remove this condition once to word rendering issue is resolved, plurimath/plurimath/pull/328
          return if value == "&#x2062;"

          value
        end

        def to_unicodemath(**)
          return "\\#{value}" if slashed || special_chars
          return mini_sub if mini_sub_sized
          return mini_sup if mini_sup_sized

          value
        end

        def insert_t_tag(_, options:)
          # TODO: remove this condition once to word rendering issue is resolved, plurimath/plurimath/pull/328
          return if value == "&#x2062;" && !to_omml_without_math_tag(nil)

          [XmlHelper.xml_element("r", namespace: "m") << t_tag(options: options)]
        end

        def tag_name
          "subsup"
        end

        def omml_tag_name
          "subSup"
        end

        def font_style_t_tag(_, options:)
          t_tag(options: options)
        end

        def nary_attr_value(options:)
          value || Utility.html_entity_to_unicode(to_omml_without_math_tag(
                                                    true, options: options
                                                  ))
        end

        def validate_function_formula
          false
        end

        # Some parser paths emit basic operators as generic symbols instead
        # of their semantic classes, and a hand-built Formula may hold any of
        # them, so the generic symbol answers for every operator from its own
        # value (parsed `+`/`^` arrive as Plus/Hat, so these are inert there).
        def plus_operator?
          value == "+"
        end

        def minus_operator?
          value == "-"
        end

        def multiply_operator?
          value == "*"
        end

        def divide_operator?
          value == "/"
        end

        def power_operator?
          value == "^"
        end

        # A plain symbol names a variable through its `value`. Symbol
        # subclasses (Pi, Plus, ...) carry no `value`, so they return nil here
        # and are never treated as variables.
        def variable_name
          return if reserved_constant || value.nil? || value.empty? || operator?

          value
        end

        # Symbol classes that represent constants (e.g. Pi) override
        # #reserved_constant; everything else resolves through bindings.
        def evaluate(evaluator)
          constant = reserved_constant
          return constant if constant

          name = variable_name
          evaluator.unsupported(self) unless name

          evaluator.value_for(name)
        end

        def omml_nodes(_, options:)
          Array(t_tag(options: options))
        end

        def t_tag(options:)
          output = if value == "&#x2062;"
                     to_omml_without_math_tag(nil, options: options)
                   else
                     value || to_omml_without_math_tag(nil, options: options)
                   end
          return t_element unless output

          t_element << output
        end

        def separate_table
          ["&", "\\\\"].include?(value) ||
            is_a?(Math::Symbols::Ampersand)
        end

        def linebreak?
          value == "\\\\"
        end

        def mini_sized?
          mini_sub_sized || mini_sup_sized
        end

        def to_asciimath_math_zone(spacing = "", _last = false, _indent = true,
options:)
          Symbol.include(DisplayTreeMethods) unless Symbol < DisplayTreeMethods
          super
        end

        def to_latex_math_zone(spacing = "", _last = false, _indent = true,
options:)
          Symbol.include(DisplayTreeMethods) unless Symbol < DisplayTreeMethods
          super
        end

        def to_omml_math_zone(spacing = "", _last = false, _indent = true,
display_style:, options:)
          Symbol.include(DisplayTreeMethods) unless Symbol < DisplayTreeMethods
          super
        end

        def to_mathml_math_zone(spacing = "", _last = false, _indent = true,
options:)
          Symbol.include(DisplayTreeMethods) unless Symbol < DisplayTreeMethods
          super
        end

        def to_unicodemath_math_zone(spacing = "", _last = false, _indent = true,
options:)
          Symbol.include(DisplayTreeMethods) unless Symbol < DisplayTreeMethods
          super
        end

        def paren?
          false
        end

        def input(lang)
          self.class.input(lang)
        end

        def self.input(lang)
          if defined?(Ractor) && Ractor.current != Ractor.main
            prefix = "Plurimath::Math::Symbols::"
            if name&.start_with?(prefix)
              key = name.delete_prefix(prefix)
              indexed = Math::SymbolIndex::INPUTS[lang.to_sym]
              return indexed[key] if indexed&.key?(key)
            end
          end

          self::INPUT[lang]
        end

        private

        def comparable_value(symbol)
          normalize_value(symbol.value || symbol.send(:default_value_for_comparison))
        end

        def default_value_for_comparison
          return if instance_of?(Symbol)

          to_unicodemath
        end

        def normalize_value(raw_value)
          return if raw_value.nil?

          Utility.html_entity_to_unicode(raw_value.to_s)
        end

        def t_element
          XmlHelper.xml_element("t", namespace: "m")
        end

        def explicit_checks(unicode)
          return true if [unicode, value].any? { |v| ["∣", "|"].include?(v) }

          true if unicode_const(:ACCENT_SYMBOLS).has_value?(value)
        end

        def specific_values
          return "" if ["{:", ":}"].include?(value)

          return "\\#{value}" if ["{", "}"].include?(value) || value == "_"

          "\\operatorname{if}" if value == "if"
        end

        def mini_sub
          unicode_const(:SUB_ALPHABETS)[value.to_sym] ||
            unicode_const(:SUB_OPERATORS)[value.to_sym] ||
            mini_sized_parenthesis(unicode_const(:SUB_PARENTHESIS))
        end

        def mini_sup
          unicode_const(:SUP_ALPHABETS)[value.to_sym] ||
            unicode_const(:SUP_OPERATORS)[value.to_sym] ||
            mini_sized_parenthesis(unicode_const(:SUP_PARENTHESIS))
        end

        def unicode_const(const)
          UnicodeMath::Constants.const_get(const)
        end

        def mini_sized_parenthesis(parens)
          parens.values.find do |paren|
            paren[value.to_sym]
          end&.dig(value.to_sym)
        end

        def special_chars
          %w[& @ ^].include?(value)
        end

        def parsing_wrapper(string, lang:)
          case lang
          when :asciimath, :unicode then "\"P{#{string}}\""
          when :latex then "\\text{P[#{string}]}"
          end
        end

        def self.parsing_wrapper(input_arr, lang:)
          input_arr.map do |input|
            case lang
            when :asciimath, :unicode then "\"P{#{input}}\""
            when :latex then "\\text{P[#{input}]}"
            end
          end
        end
      end
    end
  end
end
