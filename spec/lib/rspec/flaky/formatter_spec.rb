# frozen_string_literal: true

require 'rails_helper'

RSpec.describe RSpec::Flaky::Formatter do
  subject(:formatter) { described_class.new(output) }

  let(:output) { StringIO.new }

  def example_double(description:, exception: nil, file: 'spec/example_spec.rb', line: 1)
    double(
      description: description,
      full_description: "A group #{description}",
      metadata: { file_path: file, line_number: line },
      exception: exception
    )
  end

  def record(example_double, status)
    formatter.example_started(double(example: example_double))
    formatter.public_send("example_#{status}", double(example: example_double))
  end

  def parsed_output
    JSON.parse(output.string)
  end

  it 'writes a versioned summary with every example' do
    passed = example_double(description: 'passes', line: 3)
    failure = RuntimeError.new('boom')
    failure.set_backtrace(%w[one two])
    failed = example_double(description: 'fails', exception: failure, line: 9)

    formatter.start(double(count: 2))
    record(passed, :passed)
    record(failed, :failed)
    formatter.stop(double)

    summary = parsed_output
    expect(summary['schema_version']).to eq(1)
    expect(summary['total_examples']).to eq(2)
    expect(summary['run_start_time']).to be_a(String)
    expect(summary['run_end_time']).to be_a(String)
    expect(summary['examples'].map { |ex| ex['status'] }).to eq(%w[passed failed])

    expect(summary['examples'].first).to include(
      'description' => 'passes',
      'full_description' => 'A group passes',
      'file_path' => 'spec/example_spec.rb',
      'line_number' => 3
    )
    expect(summary['examples'].last['exception']).to eq(
      'class' => 'RuntimeError',
      'message' => 'boom',
      'backtrace' => %w[one two]
    )
  end

  it 'records pending examples separately' do
    formatter.start(double(count: 1))
    record(example_double(description: 'is pending'), :pending)
    formatter.stop(double)

    expect(parsed_output['examples'].first).to include('status' => 'pending', 'exception' => nil)
  end

  it 'writes the summary even when no examples ran' do
    formatter.start(double(count: 0))
    formatter.stop(double)

    expect(parsed_output).to include('total_examples' => 0, 'examples' => [])
  end
end
