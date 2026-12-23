# frozen_string_literal: true

module Plurimath
  module Formatter
    autoload :OptionSchema, "#{__dir__}/formatter/option_schema"
    autoload :SupportedLocales, "#{__dir__}/formatter/supported_locales"
    autoload :Numbers, "#{__dir__}/formatter/numbers"
    autoload :Standard, "#{__dir__}/formatter/standard"
  end
end
