#!/usr/bin/env ruby
# frozen_string_literal: true

# Reports the Plurimath model → OpenMath CD map coverage and drift:
# entries and mapped classes, unmapped functions/symbols, and (when the
# installed openmath gem exposes Openmath::CD::Catalog) drift against the
# pinned official CDs.
#
#   ruby scripts/check_openmath_cd_map.rb [--json] [--symbols]
require "bundler/setup"
$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
require "plurimath"
require "json"

report = Plurimath::Openmath::CdMap.report

if ARGV.include?("--json")
  puts JSON.pretty_generate(report)
else
  puts "CD map entries: #{report['entries']}, mapped classes: #{report['mapped_classes']}, " \
       "operations: #{report['operations']}"
  puts "Unmapped catalogued classes: #{report['unmapped']['total']} " \
       "(#{report['unmapped']['functions'].size} functions, " \
       "#{report['unmapped']['symbols']['count']} symbols)"
  puts "Unmapped functions:"
  report["unmapped"]["functions"].each { |name| puts "  #{name}" }
  if ARGV.include?("--symbols")
    puts "Unmapped symbols:"
    report["unmapped"]["symbols"]["classes"].each { |name| puts "  #{name}" }
  end
  if report["official_cd_drift"].nil?
    puts "Official CD drift: unavailable (openmath gem without Openmath::CD::Catalog)"
  elsif report["official_cd_drift"].empty?
    puts "Official CD drift: none"
  else
    puts "Official CD drift:"
    report["official_cd_drift"].each do |entry|
      puts "  #{entry['entry']} (#{entry['reason']})"
    end
  end
end
