# frozen_string_literal: true

module Plurimath
  class Asciimath
    class Mapper
      # The rule table that builds Formula objects from the capture tree of an
      # amath model node (see Mapper#captures).
      class Rules < Parslet::Transform
        include Plurimath::BaseNumberPrefix::Transform

        rule(mod: simple(:mod))       { mod }
        rule(frac: simple(:frac))     { frac }
        rule(unary: simple(:unary))   { unary }
        rule(table: simple(:table))   { table }
        rule(comma: simple(:comma))   { Utility.asciimath_symbol_object(comma) }
        rule(slash: simple(:slash))   { Math::Function::Linebreak.new }
        rule(unary: sequence(:unary)) { Utility.filter_values(unary) }
        rule(rparen: simple(:rparen)) { Utility.asciimath_symbol_object(rparen) }
        rule(number: simple(:number)) { Math::Number.new(number) }

        rule(negative_mod_operand: simple(:operand)) do
          if operand.is_a?(Math::Number)
            Math::Number.new("-#{operand.value}")
          else
            Math::Formula.new([Math::Symbols::Minus.new, operand])
          end
        end

        rule(ternary: simple(:ternary))       { ternary }
        rule(sequence: simple(:sequence))     { sequence }
        rule(table_row: simple(:table_row))   { table_row }
        rule(sequence: sequence(:sequence))   { sequence }
        rule(power_base: simple(:power_base)) { power_base }
        rule(left_right: simple(:left_right)) { left_right }
        rule(table_left: simple(:table_left)) { table_left }

        rule(left_right: sequence(:left_right))      { left_right }
        rule(power_base: sequence(:power_base))      { power_base }
        rule(table_right: simple(:table_right))      { table_right }
        rule(intermediate_exp: simple(:int_exp))     { int_exp }
        rule(power_value: sequence(:power_value))    { power_value }
        rule(mod: simple(:mod), expr: simple(:expr)) { [mod, expr] }

        rule(unitsml: simple(:unitsml)) do
          Unitsml.new(unitsml.to_s).to_formula
        end

        rule(bold_fonts: simple(:font)) do
          Math::Function::FontStyle::DoubleStruck.new(
            Utility.asciimath_symbol_object(font.to_s[0]),
            "mathbf",
          )
        end

        rule(unary_class: simple(:unary)) do
          Utility.get_class(unary).new
        end

        rule(binary_class: simple(:binary)) do
          Utility.get_class(binary).new
        end

        rule(ternary_class: simple(:ternary)) do
          Utility.get_class(ternary).new
        end

        rule(comma_separated: subtree(:comma_separated)) do
          comma_separated.flatten
        end

        rule(symbol: simple(:symbol)) do
          Utility.asciimath_symbol_object(symbol)
        end

        rule(expr: subtree(:expr)) do
          case expr
          when Array
            expr.flatten.compact
          else
            expr
          end
        end

        rule(text: simple(:text)) do
          text.is_a?(Slice) ? Utility.get_class("text").new(text) : text
        end

        rule(text: sequence(:text)) do
          Utility.get_class("text").new(text.join)
        end

        rule(power_value: simple(:power_value)) do
          power_value
        end

        rule(base_value: simple(:base_value)) do
          base_value
        end

        rule(base_value: sequence(:base_value)) do
          Utility.filter_values(base_value)
        end

        rule(numerator: simple(:numerator),
             denominator: simple(:denominator)) do
          new_arr = []
          first_value = numerator.value.shift if Utility.frac_values(numerator)
          new_arr << first_value
          first_value = Utility.unfenced_value(numerator)
          second_value = denominator.value.pop if Utility.frac_values(denominator)
          new_arr << second_value
          second_value = Utility.unfenced_value(denominator)
          frac = Math::Function::Frac.new(
            first_value,
            second_value,
          )
          if new_arr.compact.empty?
            frac
          else
            Math::Formula.new(new_arr.insert(1, frac).compact)
          end
        end

        rule(numerator: simple(:numerator),
             denominator: sequence(:denominator)) do
          new_arr = []
          first_value = numerator.value.shift if Utility.frac_values(numerator)
          new_arr << first_value
          first_value = Utility.unfenced_value(numerator)
          second_value = denominator.pop if Utility.frac_values(denominator)
          new_arr << second_value
          second_value = Utility.unfenced_value(denominator)
          frac = Math::Function::Frac.new(
            first_value,
            second_value,
          )
          if new_arr.compact.empty?
            frac
          else
            Math::Formula.new(new_arr.insert(1, frac).compact)
          end
        end

        rule(sequence: simple(:sequence),
             left_right: simple(:left_right)) do
          new_arr = [sequence]
          new_arr << left_right unless left_right.to_s.strip.empty?
          new_arr
        end

        rule(sequence: simple(:sequence),
             left_right: sequence(:left_right)) do
          new_arr = [sequence]
          new_arr += left_right unless left_right.empty?
          new_arr
        end

        rule(sequence: simple(:sequence),
             number: simple(:number)) do
          [sequence, Math::Number.new(number.to_s)]
        end

        rule(table_row: simple(:table_row),
             expr: simple(:expr)) do
          new_arr = [table_row]
          new_arr << expr unless expr.to_s.strip.empty?
          new_arr
        end

        rule(table_row: simple(:table_row),
             expr: sequence(:expr)) do
          expr.flatten.compact.insert(0, table_row)
        end

        rule(comma: simple(:comma),
             expr: simple(:expr)) do
          new_arr = [Utility.asciimath_symbol_object(comma)]
          new_arr << expr unless expr.to_s.strip.empty?
          new_arr
        end

        rule(comma: simple(:comma),
             expr: sequence(:expr)) do
          expr.flatten.compact.insert(0, Utility.asciimath_symbol_object(comma))
        end

        rule(symbol: simple(:symbol),
             expr: sequence(:expr)) do
          expr.flatten.compact.insert(0, Utility.asciimath_symbol_object(symbol))
        end

        rule(rparen: simple(:rparen),
             expr: simple(:expr)) do
          [
            Utility.asciimath_symbol_object(rparen),
            expr,
          ]
        end

        rule(rparen: simple(:rparen),
             expr: sequence(:expr)) do
          expr.flatten.compact.insert(0, Utility.asciimath_symbol_object(rparen))
        end

        rule(rparen: simple(:rparen),
             power: simple(:power)) do
          Math::Function::Power.new(
            Utility.asciimath_symbol_object(rparen),
            Utility.unfenced_value(power),
          )
        end

        rule(rparen: simple(:rparen),
             power: simple(:power),
             expr: simple(:expr)) do
          power_object = Math::Function::Power.new(
            Utility.asciimath_symbol_object(rparen),
            Utility.unfenced_value(power),
          )
          new_arr = [power_object]
          new_arr << expr unless expr.to_s.strip.empty?
          new_arr
        end

        rule(rparen: simple(:rparen),
             power: simple(:power),
             expr: sequence(:expr)) do
          power_object = Math::Function::Power.new(
            Utility.asciimath_symbol_object(rparen),
            Utility.unfenced_value(power),
          )
          new_arr = [power_object]
          new_arr += expr
          new_arr
        end

        rule(rparen: simple(:rparen),
             base: simple(:base)) do
          Math::Function::Base.new(
            Utility.asciimath_symbol_object(rparen),
            Utility.unfenced_value(base),
          )
        end

        rule(rparen: simple(:rparen),
             base: simple(:base),
             expr: simple(:expr)) do
          base_object = Math::Function::Base.new(
            Utility.asciimath_symbol_object(rparen),
            Utility.unfenced_value(base),
          )
          new_arr = [base_object]
          new_arr << expr unless expr.to_s.strip.empty?
          new_arr
        end

        rule(rparen: simple(:rparen),
             power: simple(:power),
             comma: simple(:comma)) do
          [
            Math::Function::Power.new(
              Utility.asciimath_symbol_object(rparen),
              Utility.unfenced_value(power),
            ),
            Utility.asciimath_symbol_object(comma),
          ]
        end

        rule(rparen: simple(:rparen),
             power: simple(:power),
             comma: simple(:comma),
             expr: simple(:expr)) do
          exponent = Math::Function::Power.new(
            Utility.asciimath_symbol_object(rparen),
            Utility.unfenced_value(power),
          )
          new_arr = [
            exponent,
            Utility.asciimath_symbol_object(comma),
          ]
          new_arr << expr unless expr.to_s.strip.empty?
          new_arr
        end

        rule(rparen: simple(:rparen),
             power: simple(:power),
             comma: simple(:comma),
             expr: sequence(:expr)) do
          exponent = Math::Function::Power.new(
            Utility.asciimath_symbol_object(rparen),
            Utility.unfenced_value(power),
          )
          new_arr = [
            exponent,
            Utility.asciimath_symbol_object(comma),
          ]
          new_arr += expr
          new_arr
        end

        rule(rparen: simple(:rparen),
             base: simple(:base),
             comma: simple(:comma)) do
          [
            Math::Function::Base.new(
              Utility.asciimath_symbol_object(rparen),
              Utility.unfenced_value(base),
            ),
            Utility.asciimath_symbol_object(comma),
          ]
        end

        rule(comma: simple(:comma),
             left_right: simple(:left_right)) do
          [
            Utility.asciimath_symbol_object(comma),
            left_right,
          ]
        end

        rule(td: simple(:td)) do
          if td.is_a?(Math::Formula) && td.value.any?(Math::Function::Table)
            Utility.td_values(td.value, ",")
          else
            Math::Function::Td.new(
              [
                Utility.td_value(td),
              ],
            )
          end
        end

        rule(td: sequence(:td)) do
          Utility.td_values(td, ",")
        end

        rule(open_tr: simple(:tr),
             tds_list: simple(:tds_list)) do
          Math::Function::Tr.new([tds_list])
        end

        rule(open_tr: simple(:tr),
             tds_list: sequence(:tds_list)) do
          Math::Function::Tr.new(tds_list)
        end

        rule(fonts_class: simple(:font_style),
             fonts_value: simple(:fonts_value)) do
          Utility::FONT_STYLES[font_style.to_sym].new(
            Utility.unfenced_value(fonts_value),
            font_style.to_s,
          )
        end

        rule(unary_class: simple(:function),
             fonts_class: simple(:font_style),
             fonts_value: simple(:fonts_value)) do
          font_object = Utility::FONT_STYLES[font_style.to_sym].new(
            Utility.unfenced_value(fonts_value),
            font_style.to_s,
          )
          first_value = if Utility::UNARY_CLASSES.include?(function)
                          font_object
                        else
                          Utility.unfenced_value(font_object)
                        end
          Utility.get_class(function).new(first_value)
        end

        rule(power_base: simple(:power_base),
             expr: subtree(:expr)) do
          expr.flatten.compact.insert(0, power_base)
        end

        rule(power_base: simple(:power_base),
             expr: simple(:expr)) do
          new_arr = [power_base]
          new_arr << expr unless expr.to_s.strip.empty?
          new_arr
        end

        rule(frac: simple(:frac),
             expr: subtree(:expr)) do
          case expr
          when Array
            expr.flatten.compact.insert(0, frac)
          else
            new_arr = [frac]
            new_arr << expr unless expr.to_s.strip.empty?
            new_arr
          end
        end

        rule(mod: simple(:mod),
             expr: sequence(:expr)) do
          expr.flatten.compact.insert(0, mod)
        end

        rule(frac: simple(:frac),
             left_right: simple(:left_right)) do
          new_arr = [frac]
          new_arr << left_right unless left_right.to_s.strip.empty?
          new_arr
        end

        rule(power_base: simple(:power_base),
             power: sequence(:power)) do
          first_value = power.shift if Utility.frac_values(power)
          power_object = Math::Function::Power.new(power_base, first_value)
          if power.empty?
            power_object
          else
            [power_object] + power
          end
        end

        rule(power_base: simple(:power_base),
             left_right: simple(:left_right)) do
          new_arr = [power_base]
          new_arr << left_right unless left_right.to_s.strip.empty?
          new_arr
        end

        rule(power_base: simple(:power_base),
             power: simple(:power)) do
          Math::Function::Power.new(
            power_base,
            Utility.unfenced_value(power),
          )
        end

        rule(power_base: simple(:power_base),
             power: simple(:power),
             expr: sequence(:expr)) do
          power_object = Math::Function::Power.new(
            power_base,
            Utility.unfenced_value(power),
          )
          Math::Formula.new(
            expr.flatten.compact.insert(0, power_object),
          )
        end

        rule(power_base: simple(:power_base),
             base: simple(:base)) do
          if base.is_a?(Math::Formula) && base.value.any?(Math::Symbols::Comma)
            sliced = base.value.slice_before do |object|
              object.is_a?(Math::Symbols::Comma)
            end.to_a
            base_object = Math::Function::Base.new(
              power_base,
              Utility.filter_values(
                Utility.unfenced_value(sliced.shift),
              ),
            )
            [
              base_object,
              sliced.shift.first,
              Utility.filter_values(sliced),
            ].compact
          else
            Math::Function::Base.new(
              power_base,
              Utility.unfenced_value(base),
            )
          end
        end

        rule(power_base: simple(:power_base),
             base: simple(:base),
             expr: sequence(:expr)) do
          base_object = Math::Function::Base.new(
            power_base,
            Utility.unfenced_value(base),
          )
          Math::Formula.new(
            expr.flatten.compact.insert(0, base_object),
          )
        end

        rule(power_base: simple(:power_base),
             base: simple(:base),
             expr: simple(:expr)) do
          base_object = Math::Function::Base.new(
            power_base,
            Utility.unfenced_value(base),
          )
          formula_array = [base_object]
          formula_array << expr unless expr.to_s.strip.empty?

          Math::Formula.new(formula_array)
        end

        rule(power_base: simple(:power_base),
             base_value: simple(:base_value),
             power_value: simple(:power_value)) do
          Math::Function::PowerBase.new(
            power_base,
            Utility.unfenced_value(base_value),
            Utility.unfenced_value(power_value),
          )
        end

        rule(power_base: simple(:power_base),
             base_value: simple(:base_value),
             power_value: sequence(:power_value)) do
          first_value = power_value
          first_value = power_value.shift if Utility.frac_values(power_value)
          power_base_object = Math::Function::PowerBase.new(
            power_base,
            Utility.unfenced_value(base_value),
            Utility.filter_values(first_value),
          )
          power_value.insert(0, power_base_object)
        end

        rule(power_base: simple(:power_base),
             base_value: simple(:base_value),
             power_value: simple(:power_value),
             expr: sequence(:expr)) do
          power_base_object = Math::Function::PowerBase.new(
            power_base,
            Utility.unfenced_value(base_value),
            Utility.unfenced_value(power_value),
          )
          Math::Formula.new(
            expr.flatten.compact.insert(0, power_base_object),
          )
        end

        rule(rparen: simple(:rparen),
             base_value: simple(:base_value),
             power_value: simple(:power_value)) do
          Math::Function::PowerBase.new(
            Utility.asciimath_symbol_object(rparen),
            Utility.unfenced_value(base_value),
            Utility.unfenced_value(power_value),
          )
        end

        rule(rparen: simple(:rparen),
             base_value: simple(:base_value),
             power_value: simple(:power_value),
             expr: simple(:expr)) do
          power_base = Math::Function::PowerBase.new(
            Utility.asciimath_symbol_object(rparen),
            Utility.unfenced_value(base_value),
            Utility.unfenced_value(power_value),
          )
          new_arr = [power_base]
          new_arr << expr unless expr.to_s.strip.empty?
          new_arr
        end

        rule(rparen: simple(:rparen),
             base_value: sequence(:base_value),
             power_value: simple(:power_value),
             expr: simple(:expr)) do
          power_base = Math::Function::PowerBase.new(
            Utility.asciimath_symbol_object(rparen),
            Utility.unfenced_value(base_value),
            Utility.unfenced_value(power_value),
          )
          new_arr = [power_base]
          new_arr << expr unless expr.to_s.strip.empty?
          new_arr
        end

        rule(rparen: simple(:rparen),
             base_value: simple(:base_value),
             power_value: simple(:power_value),
             expr: sequence(:expr)) do
          power_base = Math::Function::PowerBase.new(
            Utility.asciimath_symbol_object(rparen),
            Utility.unfenced_value(base_value),
            Utility.unfenced_value(power_value),
          )
          expr.flatten.compact.insert(0, power_base)
        end

        rule(rparen: simple(:rparen),
             base_value: sequence(:base_value),
             power_value: simple(:power_value),
             expr: sequence(:expr)) do
          power_base = Math::Function::PowerBase.new(
            Utility.asciimath_symbol_object(rparen),
            Utility.unfenced_value(base_value),
            Utility.unfenced_value(power_value),
          )
          expr.flatten.compact.insert(0, power_base)
        end

        rule(rparen: simple(:rparen),
             base_value: sequence(:base_value),
             power_value: simple(:power_value),
             comma: simple(:comma),
             expr: sequence(:expr)) do
          coma = Utility.asciimath_symbol_object(comma)
          power_base = Math::Function::PowerBase.new(
            Utility.asciimath_symbol_object(rparen),
            Utility.unfenced_value(base_value),
            Utility.unfenced_value(power_value),
          )
          new_arr = [power_base, coma]
          new_arr += expr.flatten.compact unless expr.to_s.strip.empty?
          new_arr
        end

        rule(rparen: simple(:rparen),
             base_value: simple(:base_value),
             power_value: simple(:power_value),
             comma: simple(:comma),
             expr: sequence(:expr)) do
          coma = Utility.asciimath_symbol_object(comma)
          power_base = Math::Function::PowerBase.new(
            Utility.asciimath_symbol_object(rparen),
            Utility.unfenced_value(base_value),
            Utility.unfenced_value(power_value),
          )
          new_arr = [power_base, coma]
          new_arr += expr.flatten.compact unless expr.to_s.strip.empty?
          new_arr
        end

        rule(power_base: sequence(:power_base),
             expr: simple(:expr)) do
          new_arr = power_base
          new_arr << expr unless expr.to_s.strip.empty?
          new_arr
        end

        rule(power_base: sequence(:power_base),
             expr: sequence(:expr)) do
          power_base + expr
        end

        rule(sequence: simple(:sequence),
             expr: subtree(:expr)) do
          case expr
          when Array
            expr.flatten.compact.insert(0, sequence)
          else
            new_array = [sequence]
            new_array << expr unless expr.to_s.strip.empty?
            new_array
          end
        end

        rule(sequence: sequence(:sequence),
             expr: simple(:expr)) do
          new_arr = sequence.flatten.compact
          new_arr << expr unless expr.to_s.strip.empty?
          new_arr
        end

        rule(sequence: sequence(:sequence),
             left_right: simple(:left_right)) do
          new_arr = sequence.flatten.compact
          new_arr << left_right unless left_right.to_s.strip.empty?
          new_arr
        end

        rule(sequence: sequence(:sequence),
             expr: sequence(:expr)) do
          sequence.flatten.compact + expr.flatten.compact
        end

        rule(sequence: simple(:sequence),
             symbol: simple(:symbol)) do
          [
            sequence,
            Utility.asciimath_symbol_object(symbol),
          ]
        end

        rule(binary_class: simple(:function),
             base_value: simple(:base)) do
          Utility.get_class(function).new(
            Utility.unfenced_value(base),
          )
        end

        rule(d: simple(:d),
             x: simple(:x)) do
          Math::Formula.new(
            [
              Utility.asciimath_symbol_object(d),
              Utility.asciimath_symbol_object(x),
            ],
          )
        end

        rule(binary_class: simple(:function),
             base: simple(:base)) do
          Utility.get_class(function).new(
            Utility.unfenced_value(base),
          )
        end

        rule(binary_class: simple(:function),
             power: simple(:power)) do
          Utility.get_class(function).new(
            nil,
            Utility.unfenced_value(power),
          )
        end

        rule(sequence: simple(:sequence),
             symbol: simple(:sym),
             expr: simple(:expr)) do
          symbol = Utility.asciimath_symbol_object(sym)
          [sequence, symbol, expr]
        end

        rule(sequence: simple(:sequence),
             symbol: simple(:sym),
             expr: sequence(:expr)) do
          symbol = Utility.asciimath_symbol_object(sym)
          new_arr = [sequence, symbol]
          new_arr += expr.flatten.compact unless expr.to_s.strip.empty?
          new_arr
        end

        rule(binary_class: simple(:function),
             base_value: simple(:base),
             power_value: simple(:power)) do
          Utility.get_class(function).new(
            Utility.unfenced_value(base),
            Utility.unfenced_value(power),
          )
        end

        rule(ternary_class: simple(:function),
             base_value: simple(:base),
             power_value: simple(:power)) do
          Utility.get_class(function).new(
            Utility.unfenced_value(base),
            Utility.unfenced_value(power),
          )
        end

        rule(ternary_class: simple(:function),
             base: simple(:base)) do
          Utility.get_class(function).new(
            Utility.unfenced_value(base),
          )
        end

        rule(ternary_class: simple(:function),
             base: simple(:base),
             third_value: simple(:third)) do
          third_value = third.is_a?(Slice) ? nil : third
          Utility.get_class(function).new(
            Utility.unfenced_value(base),
            nil,
            third_value,
          )
        end

        rule(ternary_class: simple(:function),
             power: simple(:power)) do
          Utility.get_class(function).new(
            nil,
            Utility.unfenced_value(power),
          )
        end

        rule(ternary_class: simple(:function),
             expr: simple(:expr)) do
          [
            Utility.get_class(function).new,
            expr,
          ]
        end

        rule(ternary_class: simple(:function),
             expr: sequence(:expr)) do
          expr.insert(0, Utility.get_class(function).new)
        end

        rule(ternary: simple(:ternary),
             expr: simple(:expr)) do
          [ternary, expr]
        end

        rule(ternary_class: simple(:function),
             power: simple(:power),
             third_value: simple(:third)) do
          third_value = third.is_a?(Slice) ? nil : third
          Utility.get_class(function).new(
            nil,
            Utility.unfenced_value(power),
            third_value,
          )
        end

        rule(ternary_class: simple(:function),
             base_value: simple(:base),
             power_value: simple(:power),
             third_value: simple(:third)) do
          third_value = third.is_a?(Slice) ? nil : third
          Utility.get_class(function).new(
            Utility.unfenced_value(base),
            Utility.unfenced_value(power),
            third_value,
          )
        end

        rule(ternary_class: simple(:function),
             base_value: simple(:base),
             power_value: simple(:power),
             third_value: sequence(:third)) do
          third_value = third.is_a?(Slice) ? nil : third
          Utility.get_class(function).new(
            Utility.unfenced_value(base),
            Utility.unfenced_value(power),
            Utility.filter_values(third_value),
          )
        end

        rule(unary_class: simple(:function),
             intermediate_exp: simple(:int_exp)) do
          first_value = if Utility::UNARY_CLASSES.include?(function)
                          int_exp
                        else
                          Utility.unfenced_value(int_exp)
                        end
          Utility.get_class(function).new(first_value)
        end

        rule(unary_class: simple(:function),
             symbol: simple(:symbol)) do
          symbol_object = Utility.asciimath_symbol_object(symbol)
          Utility.get_class(function).new(symbol_object)
        end

        rule(unary_class: simple(:function),
             number: simple(:new_number)) do
          number = Math::Number.new(new_number)
          Utility.get_class(function).new(number)
        end

        rule(unary_class: simple(:function),
             unary: simple(:unary)) do
          first_value = if Utility::UNARY_CLASSES.include?(function)
                          unary
                        else
                          Utility.unfenced_value(unary)
                        end
          Utility.get_class(function).new(first_value)
        end

        rule(unary_class: simple(:function),
             binary_class: simple(:binary_class)) do
          [
            Utility.get_class(function).new,
            Utility.get_class(binary_class).new,
          ]
        end

        rule(unary_class: simple(:function),
             ternary_class: simple(:ternary_class)) do
          [
            Utility.get_class(function).new,
            Utility.get_class(ternary_class).new,
          ]
        end

        rule(ternary: simple(:ternary),
             expr: sequence(:expr)) do
          expr.insert(0, ternary)
        end

        rule(ternary: simple(:ternary),
             left_right: simple(:left_right)) do
          [ternary, left_right]
        end

        rule(unary_class: simple(:function),
             text: simple(:text)) do
          Utility.get_class(function).new(
            Math::Function::Text.new(text),
          )
        end

        rule(unary_class: simple(:function),
             unitsml: simple(:unitsml)) do
          Utility.get_class(function).new(
            Unitsml.new(unitsml.to_s).to_formula,
          )
        end

        rule(number: simple(:number),
             comma: simple(:comma)) do
          [
            Math::Number.new(number),
            Utility.asciimath_symbol_object(comma),
          ]
        end

        rule(table: simple(:table),
             expr: sequence(:expr)) do
          Math::Formula.new([table] + expr.flatten.compact)
        end

        rule(table: simple(:table),
             left_right: simple(:left_right)) do
          Math::Formula.new([table, left_right])
        end

        rule(table: simple(:table),
             expr: simple(:expr)) do
          formula_array = [table]
          formula_array << expr unless expr.to_s.strip.empty?
          Math::Formula.new(formula_array)
        end

        rule(table: simple(:table),
             base: simple(:base)) do
          Math::Function::Base.new(table, base)
        end

        rule(table: simple(:table),
             power: simple(:power)) do
          Math::Function::Power.new(table, power)
        end

        rule(table: simple(:table),
             power_value: simple(:power),
             base_value: simple(:base)) do
          Math::Function::PowerBase.new(table, power, base)
        end

        rule(table: simple(:table),
             power: simple(:power),
             expr: sequence(:expr)) do
          Math::Formula.new(
            [
              Math::Function::Power.new(table, power),
            ] + expr.flatten.compact,
          )
        end

        rule(table: simple(:table),
             power: simple(:power),
             expr: simple(:expr)) do
          Math::Formula.new(
            [
              Math::Function::Power.new(table, power),
              expr,
            ],
          )
        end

        rule(table: simple(:table),
             base: simple(:base),
             expr: sequence(:expr)) do
          Math::Formula.new(
            [
              Math::Function::Base.new(table, base),
            ] + expr.flatten.compact,
          )
        end

        rule(table: simple(:table),
             base: simple(:base),
             expr: simple(:expr)) do
          Math::Formula.new(
            [
              Math::Function::Base.new(table, base),
              expr,
            ],
          )
        end

        rule(table: simple(:table),
             rparen: simple(:rparen),
             expr: sequence(:expr)) do
          [
            Math::Function::Fenced.new(
              Math::Symbols::Paren::OpenParen.new,
              [table],
              Utility.asciimath_symbol_object(rparen),
            ),
          ] + expr.flatten.compact
        end

        rule(left: simple(:left),
             left_right_value: simple(:left_right),
             right: simple(:right)) do
          Math::Formula.new(
            [
              Math::Function::Left.new(left),
              left_right,
              Math::Function::Right.new(right),
            ],
          )
        end

        rule(left: simple(:left),
             left_right_value: sequence(:left_right),
             right: simple(:right)) do
          Math::Formula.new(
            [
              Math::Function::Left.new(left),
              Math::Formula.new(left_right),
              Math::Function::Right.new(right),
            ],
          )
        end

        rule(dividend: simple(:dividend),
             mod: simple(:mod),
             divisor: simple(:divisor)) do
          Math::Function::Mod.new(
            dividend,
            divisor,
          )
        end

        rule(lparen: simple(:lparen),
             expr: simple(:expr),
             rparen: simple(:rparen)) do
          form_value = if expr.is_a?(Slice)
                         expr.to_s.empty? ? nil : [expr]
                       else
                         [expr]
                       end
          Math::Function::Fenced.new(
            Utility.asciimath_symbol_object(lparen),
            form_value&.flatten&.compact,
            Utility.asciimath_symbol_object(rparen),
          )
        end

        rule(lparen: simple(:lparen),
             expr: sequence(:expr),
             rparen: simple(:rparen)) do
          Math::Function::Fenced.new(
            Utility.asciimath_symbol_object(lparen),
            expr.flatten.compact,
            Utility.asciimath_symbol_object(rparen),
          )
        end

        rule(lparen: simple(:lparen),
             rgb_color: sequence(:color),
             rparen: simple(:rparen)) do
          Math::Formula.new(color)
        end

        rule(lparen: simple(:lparen),
             rgb_color: simple(:color),
             rparen: simple(:rparen)) do
          Math::Formula.new(color)
        end

        rule(color: sequence(:color),
             color_value: sequence(:color_value)) do
          Utility.asciimath_symbol_object(color)
        end

        rule(color: simple(:color),
             color_value: simple(:value),
             expr: simple(:expr)) do
          color_object = Math::Function::Color.new(
            color,
            Utility.unfenced_value(value),
          )
          [color_object, expr]
        end

        rule(color: simple(:color),
             color_value: simple(:value),
             expr: sequence(:expr)) do
          color_object = Math::Function::Color.new(
            color,
            Utility.unfenced_value(value),
          )
          expr.insert(0, color_object)
        end

        rule(color: simple(:color),
             color_value: simple(:color_value)) do
          first_value = if color.is_a?(Math::Function::Text)
                          Utility.asciimath_symbol_object(color.parameter_one)
                        else
                          color
                        end
          Math::Function::Color.new(
            first_value,
            Utility.unfenced_value(color_value),
          )
        end

        rule(table_left: simple(:table_left),
             table_row: simple(:table_row),
             table_right: simple(:table_right)) do
          Math::Function::Table.new(
            [
              table_row,
            ],
            Utility.asciimath_symbol_object(table_left),
            Utility.asciimath_symbol_object(table_right),
          )
        end

        rule(table: simple(:table),
             power_value: simple(:power),
             base_value: simple(:base),
             expr: simple(:expr)) do
          Math::Formula.new(
            [
              Math::Function::PowerBase.new(table, power, base),
              expr,
            ],
          )
        end

        rule(table: simple(:table),
             power_value: simple(:power),
             base_value: simple(:base),
             expr: sequence(:expr)) do
          Math::Formula.new(
            [
              Math::Function::PowerBase.new(table, power, base),
            ] + expr.flatten.compact,
          )
        end

        rule(table_left: simple(:table_left),
             table_row: simple(:table_row),
             expr: simple(:expr),
             table_right: simple(:table_right)) do
          new_arr = [table_row]
          new_arr << expr unless expr.to_s.strip.empty?
          Math::Function::Table.new(
            new_arr,
            Utility.asciimath_symbol_object(table_left),
            Utility.asciimath_symbol_object(table_right),
          )
        end

        rule(norm: simple(:function),
             table_left: simple(:table_left),
             table_row: simple(:table_row),
             expr: simple(:expr),
             table_right: simple(:table_right)) do
          table = Math::Function::Table.new(
            [table_row, expr],
            Utility.asciimath_symbol_object(table_left),
            Utility.asciimath_symbol_object(table_right),
          )
          Math::Function::Norm.new(table)
        end

        rule(table_left: simple(:table_left),
             table_row: simple(:table_row),
             expr: sequence(:expr),
             table_right: simple(:table_right)) do
          Math::Function::Table.new(
            expr.flatten.compact.insert(0, table_row),
            Utility.asciimath_symbol_object(table_left),
            Utility.asciimath_symbol_object(table_right),
          )
        end

        rule(left: simple(:left),
             table_row: simple(:table_row),
             expr: sequence(:expr),
             right: simple(:right)) do
          Math::Function::Table.new(
            expr.flatten.compact.insert(0, table_row),
            Utility.asciimath_symbol_object(left),
            Utility.asciimath_symbol_object(right),
          )
        end

        # ustd(...), uexp(...) and ucov(...) (plurimath#493); the tree shape
        # is docs/uncertainty-asciimath-tree.md.
        rule(uncertainty: subtree(:uncertainty)) do
          UncertaintyTree.node(uncertainty)
        end

        # `sqrt ustd(1,2)`, `sin ustd(1,2)`: the unary rule splices its
        # unnamed operand next to `unary_class`, so the uncertainty tree is a
        # sibling key. Built like `sqrt x` (`unary_class` + `symbol`).
        rule(unary_class: simple(:function),
             uncertainty: subtree(:uncertainty)) do
          Utility.get_class(function).new(UncertaintyTree.node(uncertainty))
        end

        # Rules grouped by the key set of their pattern hash: a Parslet
        # pattern that is a Hash matches only a node whose keys are exactly
        # the pattern's keys (Parslet::Pattern#element_match_hash requires
        # equal sizes), so lookup by the node's sorted keys yields every rule
        # that could match, in the same priority order as the linear scan.
        # Each group holds the [pattern, block] pairs of Rules.rules that
        # share a key set; nil when a rule's pattern is not a Hash (no such
        # rule exists) and the linear scan in Parslet::Transform must be
        # used. Built once and shared, like the rules themselves.
        def self.rule_index
          @rule_index ||= begin
            index = {}
            ok = rules.all? do |pattern, block|
              shape = pattern.instance_variable_get(:@pattern)
              next false unless shape.is_a?(Hash)

              key = shape.keys.sort.freeze
              (index[key] ||= []) << [pattern, block]
            end
            ok ? index.transform_values(&:freeze).freeze : nil
          end
        end

        # Parslet::Transform#apply, without recursion: it transforms every
        # child left to right, then the node itself, exactly as Parslet does,
        # but keeps its own stack. A long AsciiMath sum is a tree about two
        # levels deep per term, which overflows a small (1 MiB, as on Windows)
        # stack when each level is a Ruby call.
        #
        # A frame is [node, keys, out, index, parent_key]: keys is node.keys
        # for a Hash and nil for an Array (indexed directly), out is the
        # rebuilt node, and parent_key is where the rebuilt node is stored in
        # its parent's out.
        def apply(obj, context = nil)
          return transform_elt(obj, context) unless obj.is_a?(Hash) || obj.is_a?(Array)

          stack = [apply_frame(obj, nil)]
          loop do
            frame = stack.last
            keys = frame[1]
            index = frame[3]
            if index < (keys ? keys.size : frame[0].size)
              frame[3] = index + 1
              key = keys ? keys[index] : index
              value = frame[0][key]
              if value.is_a?(Hash) || value.is_a?(Array)
                stack.push(apply_frame(value, key))
              else
                frame[2][key] = transform_elt(value, context)
              end
            else
              stack.pop
              result = transform_elt(frame[2], context)
              return result if stack.empty?

              stack.last[2][frame[4]] = result
            end
          end
        end

        def apply_frame(node, key)
          if node.is_a?(Hash)
            [node, node.keys, {}, 0, key]
          else
            [node, nil, [], 0, key]
          end
        end

        private :apply_frame

        # A hash that comes back from Parslet::Transform#transform_elt matched no
        # rule. One that still holds an uncertainty tree or node would reach
        # the Formula as a raw Hash and fail only on output, so it is
        # rejected here instead. This hook runs after child traversal, once per
        # node, as #apply calls it.
        #
        # Only a Hash can match a rule (every pattern is a Hash), so a
        # non-Hash node is returned as is, and a Hash is matched against the
        # rules of its key set from #rule_index.
        def transform_elt(obj, context)
          table = self.class.rule_index
          result =
            if table && @rules.empty?
              obj.is_a?(Hash) ? transform_hash(obj, context, table) : obj
            else
              super
            end
          UncertaintyTree.stranded!(result) if result.is_a?(Hash)
          result
        end

        # The result of the highest-priority rule whose pattern matches
        # +hash+, or +hash+ itself when no rule does.
        def transform_hash(hash, context, table)
          candidates = table[hash.keys.sort]
          return hash unless candidates

          candidates.each do |pattern, block|
            bindings = pattern.match(hash, context)
            return call_on_match(bindings, block) if bindings
          end
          hash
        end

        # Builds Math::Function::Uncertainty from the fields of an
        # `uncertainty:` tree. Every leaf is the text exactly as written; the
        # node's constructor does all validation of numbers and categories.
        module UncertaintyTree
          CATEGORIES = {
            "ustd" => :standard,
            "uexp" => :expanded,
            "ucov" => :coverage_interval,
          }.freeze

          FIELDS = {
            standard: %i[value magnitude concise_digits unit distribution].freeze,
            expanded: %i[value magnitude coverage_factor coverage_probability
                         unit].freeze,
            coverage_interval: %i[value lower upper coverage_probability
                                  interval_kind unit].freeze,
          }.freeze

          NUMBER_FIELDS = %i[magnitude coverage_factor coverage_probability
                             lower upper].freeze
          SCALED_FIELDS = %i[magnitude lower upper].freeze
          MAX_SCALED_DECIMAL_LENGTH = 1_000_000

          # `probabilistically-symmetric` would read as a subtraction in
          # AsciiMath, so it is spelled `symmetric` there.
          INTERVAL_KINDS = {
            "shortest" => :shortest,
            "symmetric" => :probabilistically_symmetric,
          }.freeze

          module_function

          def node(tree)
            fields = leaves(tree)
            category = CATEGORIES[fields.delete(:uncertainty_class)]
            invalid!("unknown uncertainty class in #{tree.inspect}") unless category
            exponent = fields.delete(:shared_exponent)
            unknown = fields.keys - FIELDS[category]
            invalid!("unexpected #{unknown.join(', ')} in #{tree.inspect}") unless unknown.empty?

            # Concise digits describe the unscaled value's last decimal place.
            # Derive their magnitude before moving either decimal point.
            attributes = options(fields)
            value = number(fields[:value])
            if exponent
              invalid!("invalid shared exponent #{exponent.inspect}") unless exponent.match?(/\A[+-]?[0-9]+\z/)
              power = Integer(exponent, 10)
              value = scale_number(value, power)
              SCALED_FIELDS.each do |field|
                attributes[field] = scale_number(attributes[field], power)
              end
            end
            Math::Function::Uncertainty.new(
              value,
              category: category,
              **attributes,
            )
          end

          # Keep the model's plain-decimal contract. A shared exponent changes
          # text positions only; coverage factors/probabilities never pass here.
          def scale_number(node, power)
            return node if node.nil? || power.zero?

            match = node.value.match(/\A(-?)([0-9]+)(?:\.([0-9]+))?\z/)
            invalid!("invalid scaled decimal #{node.value.inspect}") unless match
            sign, whole, fraction = match.captures
            digits = whole + fraction.to_s
            point = whole.length + power
            length = if point <= 0
                       2 - point + digits.length
                     elsif point >= digits.length
                       point
                     else
                       digits.length + 1
                     end
            if length + sign.length > MAX_SCALED_DECIMAL_LENGTH
              invalid!("shared exponent expands beyond #{MAX_SCALED_DECIMAL_LENGTH} decimal characters")
            end
            text = if point <= 0
                     "0.#{'0' * -point}#{digits}"
                   elsif point >= digits.length
                     digits + "0" * (point - digits.length)
                   else
                     "#{digits[0...point]}.#{digits[point..]}"
                   end
            number(sign + text.sub(/\A0+(?=[0-9])/, ""))
          end

          def leaves(tree)
            valid = tree.is_a?(Hash) &&
              tree.values.all? { |leaf| leaf.is_a?(Parslet::Slice) || leaf.is_a?(String) }
            invalid!("expected a hash of text fields, got #{tree.inspect}") unless valid

            tree.transform_values(&:to_s)
          end

          def options(fields)
            options = NUMBER_FIELDS.to_h { |field| [field, number(fields[field])] }
            options[:interval_kind] = interval_kind(fields[:interval_kind])
            options[:unit] = fields[:unit] && Math::Function::Unitsml.new(fields[:unit])
            options[:distribution] = fields[:distribution]&.to_sym
            concise!(options, fields) if fields.key?(:concise_digits)
            options
          end

          def interval_kind(name)
            return if name.nil?

            INTERVAL_KINDS.fetch(name) { invalid!("unknown interval kind #{name.inspect}") }
          end

          # ustd(1.230(4)): the digits count in units of the value's last
          # decimal place, so 4 after 1.230 is 0.004.
          def concise!(options, fields)
            invalid!("ustd takes a magnitude or concise digits, not both") if fields.key?(:magnitude)
            digits = fields[:concise_digits]
            invalid!("concise digits #{digits.inspect} must be digits only") unless digits.match?(/\A[0-9]+\z/)

            options[:magnitude] = number(concise_magnitude(fields[:value].to_s, digits))
            options[:notation] = :concise
          end

          def concise_magnitude(value, digits)
            places = value.include?(".") ? value.split(".", 2).last.length : 0
            padded = digits.rjust(places + 1, "0")
            whole = padded[0, padded.length - places].sub(/\A0+(?=[0-9])/, "")
            places.zero? ? whole : "#{whole}.#{padded[-places..]}"
          end

          def number(text)
            text && Math::Number.new(text)
          end

          def stranded!(hash)
            return unless holds_uncertainty?(hash)

            invalid!("no AsciiMath rule takes an uncertainty in #{hash.inspect}")
          end

          def holds_uncertainty?(tree)
            case tree
            when Hash
              tree.key?(:uncertainty) || tree.each_value.any? { |v| holds_uncertainty?(v) }
            when Array
              tree.any? { |v| holds_uncertainty?(v) }
            else
              tree.is_a?(Math::Function::Uncertainty)
            end
          end

          def invalid!(detail)
            raise Errors::InvalidUncertainty.new(detail)
          end
        end
      end
    end
  end
end

if defined?(Ractor)
  Ractor.make_shareable(Plurimath::Asciimath::Mapper::Rules.rules)
  Ractor.make_shareable(Plurimath::Asciimath::Mapper::Rules.rule_index)
end
