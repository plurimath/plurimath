# frozen_string_literal: true

# The number authorities: how a publishing authority typesets numbers, as
# data in the formatter's own option vocabulary (plurimath#657). An
# authority is opt-in (NumberFormatter#authority) and never changes the
# default output; rhoella's CLDR number config stays the locale layer the
# authority is merged over. Ruby literals, not YAML: the data must load
# under Opal (plurimath-js), and the other runtimes generate their tables
# from this file — the same pattern as SupportedLocales.
module Plurimath
  module Formatter
    module Numbers
      module Authorities
        DATA = {
          "metanorma" => {
            authority: "METANORMA",
            sources: [
              { std: "Metanorma number formatting",
                note: "the de-facto standard (metanorma.org author docs; semantic-elements #numbers)" },
            ],
            options: { e: "E", times: "×" },
          },
          "iso-80000-1" => {
            authority: "ISO",
            sources: [
              { std: "ISO/IEC Directives Part 2", clause: "9.1", edition: "2021" },
              { std: "ISO 80000-1", edition: "2022" },
            ],
            options: {
              decimal: ",", group: " ", group_digits: 3, hanging: :isolate,
              fraction_group: " ", fraction_group_digits: 3,
            },
            # The English profile (plurimath#669): the same ISO 80000-1 layout
            # with the point decimal sign — opt-in, not language-derived,
            # because English documents may still need the comma profile.
            formats: { "en" => { decimal: "." } },
          },
          "iso-2533" => {
            authority: "ISO",
            inherits: "iso-80000-1",
            sources: [{ std: "ISO 2533", note: "Standard Atmosphere (ISO/TC 20/SC 6)" }],
            formats: {
              "iso-5" => { notation: :e, digit_count: 5, e: " ", exponent_sign: :plus },
              "iso-6" => { extends: "iso-5", digit_count: 6 },
              "nodecimal" => { precision: 0 },
            },
          },
          "itu" => {
            authority: "ITU",
            sources: [{ std: "ITU Editing Guidelines", clause: "9.4.3" }],
            options: { group: "'", group_digits: 3, hanging: :isolate },
          },
          "si-brochure" => {
            authority: "BIPM",
            sources: [{ std: "BIPM SI Brochure", edition: "9th", clause: "5.4.4" }],
            languages: { "en" => { decimal: "." }, "fr" => { decimal: "," } },
            options: {
              group: " ", group_digits: 3, hanging: :fold,
              fraction_group: " ", fraction_group_digits: 3,
            },
          },
          "plain" => {
            authority: "METANORMA",
            options: { group: "" },
          },
        }.freeze

        class << self
          def ids
            DATA.keys
          end

          # The authority record; unknown ids fail loudly with the known set.
          def fetch(id)
            spec = DATA[id.to_s]
            unless spec
              raise Plurimath::ConfigurationError.new(
                :unknown_number_authority, value: id.to_s, supported: ids,
              )
            end

            Authority.new(id.to_s, spec)
          end
        end
      end

      # One resolved authority: its option chain (inherits ⊕ languages ⊕ own)
      # and its named formats (extends chains resolved).
      class Authority
        attr_reader :id, :authority, :sources

        def initialize(id, spec)
          @id = id
          @authority = spec[:authority]
          @sources = spec.fetch(:sources, [])
          @options = spec.fetch(:options, {})
          @languages = spec.fetch(:languages, {})
          @formats = spec.fetch(:formats, {})
          @inherits = spec[:inherits]
        end

        def options_for(locale)
          (parent && parent.options_for(locale) || {})
            .merge(language_options(locale))
            .merge(@options)
        end

        def format(name)
          name = name.to_s.tr("_", "-")
          raw = @formats[name]
          unless raw
            raise Plurimath::ConfigurationError.new(
              :unknown_number_format, value: name, option: @id, supported: @formats.keys,
            )
          end

          parent_name = raw[:extends]
          (parent_name ? format(parent_name) : {}).merge(raw.except(:extends))
        end

        def format_names
          @formats.keys
        end

        private

        def parent
          @parent ||= @inherits && Authorities.fetch(@inherits)
        end

        def language_options(locale)
          text = locale.to_s
          @languages[text] || @languages[text.split("-").first] || {}
        end
      end
    end
  end
end
