# frozen_string_literal: true

module Plurimath
  module Formatter
    module Numbers
      # Converts integer digits to the target base and applies integer grouping.
      class Integer < Base
        HANGING_MODES = %i[isolate fold].freeze

        attr_reader :separator, :groups, :secondary_groups,
                    :minimum_grouping_digits, :hanging, :padding, :padding_digits,
                    :padding_group_digits

        def initialize(options)
          super
          @groups = self.options.group_digits
          @secondary_groups = self.options.secondary_group_digits
          @minimum_grouping_digits = self.options.minimum_grouping_digits
          @hanging = self.options.hanging || :isolate
          @separator = self.options.group
          @padding = self.options.padding
          @padding_digits = self.options.padding_digits
          @padding_group_digits = self.options.padding_group_digits
        end

        def apply(number)
          format_groups(number_to_base(number))
        end

        def format_groups(string)
          string = capitalize_hex_digits(string)
          string = pad_integer(string)
          # group_digits: 0 disables grouping, mirroring fraction grouping.
          return string unless groups.positive?
          # CLDR minimumGroupingDigits (UTS #35): a number with fewer than
          # minimum_grouping_digits + primary digits is not grouped at all.
          return string if string.length < minimum_grouping_digits + groups

          tokens = []
          size = groups

          until string.empty?
            tokens << chop_group(string, size)
            string = string[0...-tokens.last.size]
            size = secondary_groups if secondary_groups.positive?
          end

          tokens.compact!
          fold_hanging_digit(tokens)
          tokens.reverse.join(separator)
        end

        def chop_group(string, size)
          string.slice([string.size - size, 0].max, size)
        end

        def number_to_base(number)
          return number if base_default?

          number.to_i.to_s(base)
        end

        private

        def pad_integer(string)
          target_width = padding_target_width(string)
          return string unless target_width > string.length

          string.rjust(target_width, padding)
        end

        def padding_target_width(string)
          return padding_digits if padding_digits.positive?
          return string.length unless padding_group_digits.positive?

          remainder = string.length % padding_group_digits
          return string.length if remainder.zero?

          string.length + padding_group_digits - remainder
        end

        # BIPM SI Brochure §5.4.4: a lone leading (hanging) digit folds into
        # the following group — 1234 stays ungrouped, 12345 is still 12 345.
        # The default, isolate, keeps the hanging digit on its own (1 234).
        def fold_hanging_digit(tokens)
          return unless hanging == :fold
          return unless tokens.length == 2 && tokens.last.length == 1

          leading = tokens.pop
          tokens[0] = leading + tokens[0]
        end
      end
    end
  end
end
