# frozen_string_literal: true

require 'rails_helper'

require Rails.root.join('scripts/report_builder')

RSpec.describe ReportBuilder do
  include ActiveSupport::Testing::TimeHelpers

  describe '#build' do
    let(:flaky_spec_on_single_branch) do
      json = {
        'run_start_time' => '2025-01-01 12:00:00 UTC',
        'examples' => [
          example_hash('spec/a_spec.rb', 10, 'fails', 'failed')
        ]
      }.to_json

      [
        { branch: 'main', json: },
        { branch: 'main', json: }
      ]
    end

    let(:broken_spec_on_two_branches) do
      failed = example_hash('spec/broken_spec.rb', 3, 'always broken', 'failed')
      json = { 'run_start_time' => '2025-01-01 12:00:00 UTC', 'examples' => [failed] }.to_json

      [
        { branch: 'main', json: },
        { branch: 'feature', json: }
      ]
    end

    let(:flaky_spec_on_two_branches) do
      ex = example_hash('spec/flaky_spec.rb', 5, 'unstable example', 'failed')
      passed = example_hash('spec/flaky_spec.rb', 5, 'unstable example', 'passed')
      [
        {
          branch: 'main',
          run_id: 1,
          json: { 'run_start_time' => '2025-01-02 12:00:00 UTC', 'examples' => [ex, passed] }.to_json
        },
        {
          branch: 'feature',
          run_id: 2,
          json: { 'run_start_time' => '2025-01-03 12:00:00 UTC', 'examples' => [ex] }.to_json
        }
      ]
    end

    let(:flaky_spec_with_pending) do
      fail_ex = example_hash('spec/x_spec.rb', 1, 'x', 'failed')
      pending_ex = example_hash('spec/x_spec.rb', 1, 'x', 'pending')
      passed_ex = example_hash('spec/x_spec.rb', 1, 'x', 'passed')
      json = {
        'run_start_time' => '2025-01-01 00:00:00 UTC',
        'examples' => [fail_ex, pending_ex, passed_ex]
      }.to_json

      [
        { branch: 'a', json: },
        { branch: 'b', json: }
      ]
    end

    around do |example|
      travel_to(Time.utc(2025, 6, 15, 10, 0, 0)) { example.run }
    end

    it 'returns no-flaky message when run_data is empty' do
      expect(described_class.new([]).build).to eq('No flaky specs detected across runs.')
    end

    it 'skips invalid JSON and warns' do
      result = nil
      expect do
        result = described_class.new([{ branch: 'main', json: 'not json {' }]).build
      end.to output(/Failed to parse JSON/).to_stderr

      expect(result).to eq('No flaky specs detected across runs.')
    end

    it 'skips runs without an examples array and warns' do
      result = nil
      expect do
        result = described_class.new([{ branch: 'main', json: '{"run_start_time":"2025-01-01"}' }]).build
      end.to output(/Skipping run without an examples array/).to_stderr

      expect(result).to eq('No flaky specs detected across runs.')
    end

    it 'skips JSON that is not an object' do
      expect do
        described_class.new([{ branch: 'main', json: 'null' }]).build
      end.to output(/Skipping run without an examples array/).to_stderr
    end

    it 'omits spec that only failed on a single branch' do
      report = described_class.new(flaky_spec_on_single_branch).build

      expect(report).to eq('No flaky specs detected across runs.')
    end

    it 'omits a spec that never passed, even when it failed on two branches' do
      report = described_class.new(broken_spec_on_two_branches).build

      expect(report).to eq('No flaky specs detected across runs.')
    end

    it 'includes spec that failed on two different branches' do
      report = described_class.new(flaky_spec_on_two_branches).build

      expect(report).to include(
        '# Flaky RSpec Report',
        'Number of runs processed: 2',
        'Result files processed: 2',
        'Generated at: 2025-06-15 10:00 UTC',
        'First run date: 2025-01-02 12:00 UTC',
        '`spec/flaky_spec.rb:5`',
        '66.67',
        '2/3',
        'unstable example'
      )
    end

    it 'still detects a spec whose line changed between branches' do
      passed = example_hash('spec/moved_spec.rb', 12, 'moved example', 'passed')
      failed = example_hash('spec/moved_spec.rb', 18, 'moved example', 'failed')
      run_data = [
        { branch: 'main', json: { 'run_start_time' => '2025-01-02 12:00:00 UTC', 'examples' => [passed, failed] }.to_json },
        { branch: 'feature', json: { 'run_start_time' => '2025-01-03 12:00:00 UTC', 'examples' => [failed] }.to_json }
      ]

      report = described_class.new(run_data).build

      expect(report).to include('`spec/moved_spec.rb:12`', 'moved example')
    end

    it 'treats pending like passed for failure counting' do
      report = described_class.new(flaky_spec_with_pending).build

      expect(report).to include(
        '# Flaky RSpec Report',
        'Number of runs processed: 2',
        'Generated at: 2025-06-15 10:00 UTC',
        'First run date: 2025-01-01 00:00 UTC',
        '33.33',
        '2/6',        'x'
      )
    end

    it 'counts workflow runs separately from matrix result files' do
      ex = example_hash('spec/flaky_spec.rb', 5, 'unstable', 'failed')
      passed = example_hash('spec/flaky_spec.rb', 5, 'unstable', 'passed')
      run_data = [
        { branch: 'main', run_id: 10, json: { 'examples' => [ex] }.to_json },
        { branch: 'main', run_id: 11, json: { 'examples' => [passed] }.to_json },
        { branch: 'feature', run_id: 12, json: { 'examples' => [ex] }.to_json }
      ]

      report = described_class.new(run_data).build

      expect(report).to include('Number of runs processed: 3', 'Result files processed: 3')
    end

    it 'escapes table separators and newlines in descriptions' do
      ex = example_hash('spec/pipe_spec.rb', 2, "fails | sometimes\nand breaks tables", 'failed')
      passed = example_hash('spec/pipe_spec.rb', 2, "fails | sometimes\nand breaks tables", 'passed')
      run_data = [
        { branch: 'main', json: { 'examples' => [passed, ex] }.to_json },
        { branch: 'feature', json: { 'examples' => [ex] }.to_json }
      ]

      report = described_class.new(run_data).build

      expect(report).to include('fails \| sometimes and breaks tables')
      expect(report).not_to include("fails | sometimes\n")
    end

    it 'reports an unknown first run date instead of raising' do
      ex = example_hash('spec/flaky_spec.rb', 1, 'unstable', 'failed')
      passed = example_hash('spec/flaky_spec.rb', 1, 'unstable', 'passed')
      run_data = [
        { branch: 'main', json: { 'examples' => [ex] }.to_json },
        { branch: 'feature', json: { 'examples' => [passed, ex] }.to_json }
      ]

      expect { described_class.new(run_data).build }.not_to raise_error
      expect(described_class.new(run_data).build).to include('First run date: unknown')
    end
  end

  def example_hash(file_path, line_number, description, status)
    {
      'file_path' => file_path,
      'line_number' => line_number,
      'full_description' => description,
      'status' => status
    }
  end
end
