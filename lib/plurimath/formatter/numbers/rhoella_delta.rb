# frozen_string_literal: true

module Plurimath
  module Formatter
    module Numbers
      # Translates plurimath's formatter option vocabulary into a rhoella
      # inline format delta (docs/number-profiles/SPEC.md §3), the runtime
      # seam Rhoella.render_number(delta:) merges over the resolved profile
      # (plurimath#652). Keys the delta algebra cannot express are reported
      # through `unsupported` so the caller can keep the native renderer for
      # those calls instead of silently dropping the option.
      module RhoellaDelta
        NATATION_NAMES = {
          e: "e", scientific: "scientific", engineering: "engineering",
        }.freeze
        UNSUPPORTED = %i[padding_digits padding_group_digits padding].freeze

        module_function

        def unsupported(symbols)
          UNSUPPORTED & symbols.keys
        end

        def build(symbols, precision)
          delta = {}
          decimal(symbols, delta)
          grouping(symbols, delta)
          notation(symbols, delta)
          exponent(symbols, delta)
          precision_policy(symbols, precision, delta)
          signs(symbols, delta)
          radix(symbols, delta)
          delta
        end

        def decimal(symbols, delta)
          delta["decimal"] = symbols[:decimal] if symbols.key?(:decimal)
        end

        def grouping(symbols, delta)
          integer = {}
          integer["separator"] = symbols[:group] if symbols.key?(:group)
          integer["size"] = symbols[:group_digits] if symbols.key?(:group_digits)
          fraction = {}
          fraction["separator"] = symbols[:fraction_group] if symbols.key?(:fraction_group)
          if symbols.key?(:fraction_group_digits)
            fraction["size"] = symbols[:fraction_group_digits]
          end
          grouping = {}
          grouping["integer"] = integer unless integer.empty?
          grouping["fraction"] = fraction unless fraction.empty?
          delta["grouping"] = grouping unless grouping.empty?
        end

        def notation(symbols, delta)
          name = symbols[:notation]
          return if name.nil?

          delta["notation"] = { "primary" => NATATION_NAMES.fetch(name.to_sym, "basic") }
        end

        def exponent(symbols, delta)
          exponent = {}
          exponent["glyph"] = symbols[:e].to_s if symbols.key?(:e)
          exponent["times"] = symbols[:times] if symbols.key?(:times)
          if symbols.key?(:exponent_sign)
            exponent["sign"] = symbols[:exponent_sign].to_s == "plus" ? "plus" : "none"
          end
          delta["exponent"] = exponent unless exponent.empty?
        end

        def precision_policy(symbols, precision, delta)
          count = precision || symbols[:precision]
          if !count.nil?
            delta["precision"] = { "policy" => "fractional", "count" => count.to_i }
          elsif symbols.key?(:significant)
            delta["precision"] = { "policy" => "significant", "count" => symbols[:significant].to_i }
          elsif symbols.key?(:digit_count)
            delta["precision"] = { "policy" => "total", "count" => symbols[:digit_count].to_i }
          end
        end

        def signs(symbols, delta)
          return unless symbols.key?(:number_sign)

          delta["signs"] = { "positive" => symbols[:number_sign].to_s == "plus" ? "+" : nil }
        end

        def radix(symbols, delta)
          return unless symbols.key?(:base)

          radix = { "base" => symbols[:base].to_i }
          radix["case"] = symbols[:hex_capital].to_s == "true" ? "upper" : "lower" if symbols.key?(:hex_capital)
          radix["prefix"] = symbols[:base_prefix] if symbols.key?(:base_prefix)
          radix["postfix"] = symbols[:base_postfix] if symbols.key?(:base_postfix)
          delta["radix"] = radix
        end
      end
    end
  end
end
