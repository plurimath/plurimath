# frozen_string_literal: true

module Plurimath
  class Latex
    # LaTeX-specific helpers extracted from Plurimath::Utility (code-quality
    # refactor). Subclasses Utility so bareword `Utility.<generic>` calls inside
    # LaTeX files keep resolving here and inherit the generic helpers.
    class Utility < Plurimath::Utility
      # Stage font commands the shared table has no entry for (the KaTeX
      # corpus vocabulary); an unknown name still falls back to a generic
      # FontStyle, so this only picks the closest style for each.
      FONT_STYLES = Plurimath::Utility::FONT_STYLES.merge(
        it: Math::Function::FontStyle::Italic,
        sl: Math::Function::FontStyle::Italic,
        sc: Math::Function::FontStyle::Script,
        texttt: Math::Function::FontStyle::Monospace,
        textsf: Math::Function::FontStyle::SansSerif,
        textnormal: Math::Function::FontStyle::Normal,
        textmd: Math::Function::FontStyle::Normal,
        textup: Math::Function::FontStyle::Normal,
        textsl: Math::Function::FontStyle::Italic,
        textsc: Math::Function::FontStyle::Script,
        mathscr: Math::Function::FontStyle::Script,
        mathnormal: Math::Function::FontStyle::Italic,
        boldsymbol: Math::Function::FontStyle::BoldItalic,
        mathsfit: Math::Function::FontStyle::SansSerifItalic,
        bm: Math::Function::FontStyle::BoldItalic,
        emph: Math::Function::FontStyle::Italic,
      ).freeze

      # Stage symbol spellings the symbol table has no class for; the value
      # is the spelling that resolves (\lvert and \rvert are |, and ~ is
      # the space the LaTeX active character reads as). \angl, \phase and
      # \not carry their glyph: the stage captures the spelling.
      SYMBOL_ALIASES = {
        "lvert" => "|",
        "rvert" => "|",
        "angl" => "∠",
        "phase" => "∡",
        "not" => "̸",
        "hdashline" => "hline",
        "~" => "&#xa0;",
      }.freeze

      class << self
        def symbols_class(string, lang:, table: false)
          if lang == :latex && !table
            string = SYMBOL_ALIASES.fetch(string.to_s.strip, string)
          end
          super
        end

        def organize_table(array, column_align: nil, options: nil)
          table = []
          table_data = []
          table_row = []
          organize_options(array, column_align) if options
          string_columns = column_align&.map { |column| column.is_a?(Math::Symbols::Paren) ? "|" : column.value }
          array.each do |data|
            if data&.separate_table
              table_row << Math::Function::Td.new(filter_table_data(table_data).compact)
              table_data = []
              if data.linebreak?
                organize_tds(table_row.flatten, string_columns.dup, options)
                table << Math::Function::Tr.new(table_row)
                table_row = []
              end
              next
            end
            table_data << data
          end
          # A trailing linebreak has already flushed its row and nothing follows
          # it, so there is no final cell to add. An empty input has flushed
          # nothing, and still yields its one placeholder cell.
          flushed_by_trailing_linebreak =
            table_data.empty? && table_row.empty? && !table.empty?
          unless flushed_by_trailing_linebreak
            table_row << Math::Function::Td.new(table_data.compact)
          end
          unless table_row.nil? || table_row.empty?
            organize_tds(table_row.flatten, string_columns.dup, options)
            table << Math::Function::Tr.new(table_row)
          end
          unless column_align.nil? || column_align.empty?
            table_separator(string_columns, table,
                            symbol: "|")
          end
          table
        end

        def organize_options(table_data, column_align)
          return column_align if column_align.length <= 1

          align = [column_align&.shift]
          table_data.insert(0, *column_align)
          align
        end

        def table_options(table_data)
          rowline = ""
          table_data.each do |tr|
            rowline += hline_row?(tr) ? "solid " : "none "
          end
          options = { rowline: rowline.strip } if rowline.include?("solid")
          options || {}
        end

        def organize_tds(tr_array, column_align, options)
          return tr_array if column_align.nil? || column_align.empty?

          column_align.reject! { |string| string == "|" }
          column_align = column_align * tr_array.length if options
          tr_array.map.with_index do |td, ind|
            columnalign = Plurimath::Utility::ALIGNMENT_LETTERS[column_align[ind]&.to_sym]
            td.parameter_two = { columnalign: columnalign } if columnalign
          end
        end

        def filter_table_data(table_data)
          table_data.each_with_index do |object, ind|
            if object.is_a?(Math::Symbols::Minus)
              table_data[ind] = Math::Formula.new(
                [object, table_data.delete_at(ind.next)],
              )
            end
          end
          table_data
        end

        def table_td(object)
          new_object = case object
                       when Math::Function::Td
                         object
                       else
                         Math::Function::Td.new([object].compact)
                       end
          Array(new_object)
        end

        def left_right_objects(paren, function)
          paren = if paren.to_s.match?(/\\\{|\\\}/)
                    paren.to_s.gsub("\\", "")
                  else
                    Latex::Constants::LEFT_RIGHT_PARENTHESIS[paren.to_sym]
                  end
          get_class(function).new(paren)
        end

        private

        # True when the row's first cell holds an Hline marker (a horizontal
        # rule), reached through the tr -> first cell -> first content nesting.
        def hline_row?(row)
          first_cell = row&.parameter_one&.first
          first_content = first_cell&.parameter_one&.first
          first_content.is_a?(Math::Symbols::Hline)
        end
      end
    end
  end
end
