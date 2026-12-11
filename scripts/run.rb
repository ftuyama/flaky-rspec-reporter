# frozen_string_literal: true

# Entry point for CI (e.g. flaky-specs-reporter workflow). Loads the reporter and runs it once.
require_relative 'generate_report'

begin
  FlakySpecReporter::GenerateReport.new.run
rescue ArgumentError => e
  warn("flaky-rspec-reporter: #{e.message}")
  exit 1
end
