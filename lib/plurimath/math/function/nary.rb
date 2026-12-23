# frozen_string_literal: true

module Plurimath
  module Math
    module Function
      class Nary < Core
        extend Documentation

        # --- Catalog documentation (see Plurimath::Documentation) ---
        # The page slug is "n-ary" rather than the derived "nary".
        CATALOG_NAME = "n-ary"
        CATALOG_TYPE = :binary
        DESCRIPTION = "A large n-ary operator, such as an integral, sum, or product, carrying optional lower and upper limits and an operand."
        REFERENCE = "https://www.unicode.org/notes/tn28/UTN28-PlainTextMath-v3.2.pdf"
        EXAMPLE = -> { new(sym("v"), sym("x"), sym("y"), sym("z")) }
        # --- end catalog documentation ---

        node_fields :parameter_one, :parameter_two, :parameter_three,
                    :parameter_four, hashes: %i[options]

        def initialize(parameter_one = nil,
                       parameter_two = nil,
                       parameter_three = nil,
                       parameter_four = nil,
                       options = {})
          @parameter_one = parameter_one
          @parameter_two = parameter_two
          @parameter_three = parameter_three
          @parameter_four = parameter_four
          @options = options
          ModelHelper.validate_left_right([parameter_one, parameter_two,
                                           parameter_three, parameter_four])
        end

        def ==(object)
          self.class == object.class &&
            object.parameter_one == parameter_one &&
            object.parameter_two == parameter_two &&
            object.parameter_three == parameter_three &&
            object.parameter_four == parameter_four &&
            object.options == options
        end

        def to_asciimath(options:)
          first_value  = parameter_one&.to_asciimath(options: options) || "int"
          second_value = "_(#{parameter_two.to_asciimath(options: options)})" if parameter_two
          third_value  = "^(#{parameter_three.to_asciimath(options: options)})" if parameter_three
          fourth_value = " #{parameter_four.to_asciimath(options: options)}" if parameter_four
          "#{first_value}#{second_value}#{third_value}#{fourth_value}"
        end

        def to_latex(options:)
          first_value  = parameter_one&.to_latex(options: options) || "\\int"
          second_value = "_{#{parameter_two.to_latex(options: options)}}" if parameter_two
          third_value  = "^{#{parameter_three.to_latex(options: options)}}" if parameter_three
          fourth_value = " #{parameter_four.to_latex(options: options)}" if parameter_four
          "#{first_value}#{second_value}#{third_value}#{fourth_value}"
        end

        def to_mathml_without_math_tag(intent, options:)
          new_arr = [
            validate_mathml_fields(parameter_one, intent, options: options),
            validate_mathml_fields(parameter_two, intent, options: options),
            validate_mathml_fields(parameter_three, intent, options: options),
          ]
          layout = options[:presentation_profile]&.layout
          element = layout&.mathml_limits(self, layout.nary_kind(self)) || xml_element(tag_name)
          subsup_tag = XmlHelper.update_nodes(element, new_arr)
          masked_tag(subsup_tag) if self.options[:mask]
          return subsup_tag unless parameter_four

          intentify(
            XmlHelper.update_nodes(
              xml_element("mrow"),
              [
                subsup_tag,
                wrap_mrow(
                  validate_mathml_fields(parameter_four, intent,
                                         options: options), true
                ),
              ],
            ),
            intent,
            func_name: :naryand,
            intent_name: intent_name,
          )
        end

        def to_omml_without_math_tag(display_style, options:)
          nary_element = XmlHelper.xml_element("nary", namespace: "m")
          XmlHelper.update_nodes(nary_element,
                               omml_nary_tag(display_style, options: options))
          Array(nary_element)
        end

        def to_unicodemath(options:)
          first_value = sub_value(options: options) if parameter_two
          second_value = sup_value(options: options) if parameter_three
          if prime_unicode?(parameter_three)
            "#{parameter_one&.to_unicodemath(options: options)}#{second_value}#{first_value}#{naryand_value(
              parameter_four, options: options
            )}"
          else
            "#{parameter_one&.to_unicodemath(options: options)}#{first_value}#{second_value}#{naryand_value(
              parameter_four, options: options
            )}"
          end
        end

        def line_breaking(obj)
          parameter_one&.line_breaking(obj)
          if obj.value_exist?
            obj.update(
              self.class.new(
                Utility.filter_values(obj.value),
                parameter_two,
                parameter_three,
                parameter_four,
                options,
              ),
            )
            self.parameter_two = nil
            self.parameter_three = nil
            self.parameter_four = nil
            return
          end

          parameter_two&.line_breaking(obj)
          if obj.value_exist?
            obj.update(
              self.class.new(
                nil,
                Utility.filter_values(obj.value),
                parameter_three,
                parameter_four,
                options,
              ),
            )
            self.parameter_three = nil
            self.parameter_four = nil
            return
          end

          parameter_four&.line_breaking(obj)
          if obj.value_exist?
            obj.update(Utility.filter_values(obj.value))
          end
        end

        def intent_names
          Context.current.runtime.reference(:nary_intent_names) do
            nary_symbol_classes.map.with_object({}) do |symbol, hash|
              sym_instance = symbol.new
              next unless sym_instance.is_nary_symbol?

              intent_name = sym_instance.nary_intent_name
              next if intent_name.nil?

              hash[intent_name.gsub(/\s|-/, "_").to_sym] = intent_name
            end
          end
        end

        def is_nary_function?
          true
        end

        # The n-ary symbol classes (from the index) plus any unindexed
        # symbol subclass, so only the n-ary symbol files are loaded.
        def nary_symbol_classes
          Symbols.nary_classes
        end

        protected

        def chr_value(narypr, options:)
          first_value = Utility.html_entity_to_unicode(parameter_one&.nary_attr_value(options: options))
          unless first_value == "∫"
            narypr << XmlHelper.xml_element("chr", namespace: "m",
                                                   attributes: { "m:val": first_value })
          end

          layout = options[:presentation_profile]&.layout
          location = self.options[:type] || layout&.limits(self, layout.nary_kind(self)) || "subSup"
          narypr << XmlHelper.xml_element("limLoc", namespace: "m",
                                                    attributes: { "m:val": location.to_s })
          hide_tags(narypr, parameter_two, "sub")
          hide_tags(narypr, parameter_three, "sup")
          narypr
        end

        def hide_tags(nar, field, tag_prefix)
          return nar unless field.nil?

          # ST_OnOff spells its values on and off.
          nar << XmlHelper.xml_element("#{tag_prefix}Hide", namespace: "m",
                                                            attributes: { "m:val": "on" })
        end

        def omml_nary_tag(display_style, options:)
          narypr = XmlHelper.xml_element("naryPr", namespace: "m")
          chr_value(narypr, options: options)
          [
            (narypr << XmlHelper.pr_element("ctrl", true, namespace: "m")),
            omml_parameter(parameter_two, display_style, tag_name: "sub",
                                                         options: options),
            omml_parameter(parameter_three, display_style, tag_name: "sup",
                                                           options: options),
            omml_parameter(parameter_four, display_style, tag_name: "e",
                                                          options: options),
          ]
        end

        def sup_value(options:)
          if parameter_three.mini_sized? || prime_unicode?(parameter_three)
            parameter_three.to_unicodemath(options: options)
          elsif parameter_three.is_a?(Math::Function::Power)
            "^#{parameter_three.to_unicodemath(options: options)}"
          elsif parameter_one.is_a?(Math::Function::Power) && parameter_one&.prime_unicode?(parameter_one&.parameter_two)
            "^#{parameter_three.to_unicodemath(options: options)}"
          else
            "^#{unicodemath_parens(parameter_three, options: options)}"
          end
        end

        def sub_value(options:)
          if parameter_two.mini_sized?
            parameter_two.to_unicodemath(options: options)
          elsif parameter_two.is_a?(Math::Function::Base)
            "_#{parameter_two.to_unicodemath(options: options)}"
          else
            "_#{unicodemath_parens(parameter_two, options: options)}"
          end
        end

        def naryand_value(field, options:)
          return "" unless field

          field_value = field.to_unicodemath(options: options)
          field.is_a?(Math::Function::Fenced) ? "▒#{field_value}" : "▒〖#{field_value}〗"
        end

        def tag_name
          tag = options[:type] == "undOvr" ? "munderover" : "msubsup"
          if parameter_two && parameter_three
            tag
          elsif parameter_two
            tag == "munderover" ? "munder" : "msub"
          elsif parameter_three
            tag == "munderover" ? "mover" : "msup"
          else
            "mrow"
          end
        end

        # Function calling intent name for a specific symbol
        def intent_name
          return ":n-ary" unless parameter_one&.is_nary_symbol?

          parameter_one.nary_intent_name
        end
      end
    end
  end
end
