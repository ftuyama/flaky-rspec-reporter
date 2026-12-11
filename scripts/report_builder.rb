# frozen_string_literal: false

require 'json'
require 'time'

# Builds the flaky spec report (md format)
# Only includes specs that failed on at least two different branches and
# passed at least once — a spec that never passes is broken, not flaky.
class ReportBuilder
  MAX_BODY_LENGTH = 60_000

  attr_reader :run_data

  def initialize(run_data)
    # run_data: array of { branch:, run_id:, json: } (branch from workflow run, json string)
    @run_data = run_data
  end

  def build
    all_runs = parse_jsons
    flaky_specs = detect_flaky(all_runs)
    generate_markdown(flaky_specs, all_runs)
  end

  private

  def parse_jsons
    run_data.filter_map do |entry|
      parsed = JSON.parse(entry[:json])
      unless parsed.is_a?(Hash) && parsed['examples'].is_a?(Array)
        warn("Skipping run without an examples array (branch: #{entry[:branch].inspect})")
        next
      end

      parsed['branch'] = entry[:branch]
      parsed['run_id'] = entry[:run_id]
      parsed
    rescue JSON::ParserError => e
      warn("Failed to parse JSON: #{e.message}")
      nil
    end
  end

  # Flatten examples with run metadata (including branch)
  def examples_with_run_data(all_runs)
    all_runs.flat_map do |run|
      run['examples'].map do |ex|
        ex.merge(
          'run_start_time' => run['run_start_time'],
          'branch' => run['branch'],
          'run_id' => run['run_id']
        )
      end
    end
  end

  def detect_flaky(all_runs)
    # Key on the description, not the line: unrelated edits above a spec shift
    # its line number and would otherwise reset its flaky history.
    examples_with_run_data(all_runs)
      .group_by { |ex| [ex['file_path'], ex['full_description']] }
      .map { |key, runs| build_flaky_spec(key, runs) }
      .compact
      .sort_by { |h| -h[:rate] }
  end

  def build_flaky_spec((file, description), runs)
    total = runs.size
    failure_runs = runs.reject { |ex| %w[passed pending].include?(ex['status']) }
    return if failure_runs.empty?
    return unless runs.any? { |ex| ex['status'] == 'passed' }

    branches_with_failures = failure_runs.map { |ex| ex['branch'] }.compact.uniq
    return if branches_with_failures.size < 2

    failures = failure_runs.size
    {
      file_line: "#{file}:#{runs.first['line_number']}",
      description:,
      failures:,
      total:,
      rate: (failures.to_f / total * 100).round(2)
    }
  end

  def generate_markdown(flaky_specs, all_runs)
    return 'No flaky specs detected across runs.' if flaky_specs.empty?

    header = <<~MD
      # Flaky RSpec Report

      - Number of runs processed: #{run_count(all_runs)}
      - Result files processed: #{all_runs.size}
      - Generated at: #{format_utc(Time.now.utc)}
      - First run date: #{first_run(all_runs)}

      | File:Line | Flaky Rate (%) | Failures / Total | Spec Description |
      |-----------|----------------|-----------------|-----------------|
    MD

    rows = flaky_specs.map do |spec|
      "| `#{spec[:file_line]}` | #{spec[:rate]} | #{spec[:failures]}/#{spec[:total]} | " \
        "#{table_cell(spec[:description])} |"
    end

    truncate_body("#{header}#{rows.join("\n")}\n", flaky_specs.size)
  end

  # A matrix uploads one file per shard; count workflow runs, not files.
  def run_count(all_runs)
    run_ids = all_runs.filter_map { |run| run['run_id'] }.uniq
    run_ids.empty? ? all_runs.size : run_ids.size
  end

  def table_cell(value)
    value.to_s.gsub('|', '\|').gsub(/\r?\n/, ' ')
  end

  def truncate_body(body, flaky_count)
    return body if body.length <= MAX_BODY_LENGTH

    truncated = body[0, MAX_BODY_LENGTH]
    truncated = truncated[0, truncated.rindex("\n")] if truncated.rindex("\n")
    "#{truncated}\n\n_Report truncated: #{flaky_count} flaky specs found; showing the highest flaky rates first._\n"
  end

  def format_utc(time)
    time.strftime('%Y-%m-%d %H:%M UTC')
  end

  def first_run(all_runs)
    times = all_runs.filter_map do |run|
      Time.parse(run['run_start_time']).utc
    rescue ArgumentError, TypeError
      nil
    end
    return 'unknown' if times.empty?

    format_utc(times.min)
  end
end
