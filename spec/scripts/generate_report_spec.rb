# frozen_string_literal: true

require 'rails_helper'

require Rails.root.join('scripts/generate_report')

RSpec.describe FlakySpecReporter::GenerateReport do
  describe '#run' do
    let(:output) { StringIO.new }
    let(:env) do
      {
        'GITHUB_TOKEN' => 'tok',
        'GITHUB_REPO_NAME' => 'org/repo',
        'GITHUB_WORKFLOW_FILE' => 'ci.yml',
        'WORKFLOW_RUNS_COUNT' => '5'
      }
    end
    let(:github) { instance_double(GithubIntegration) }
    let(:report_builder_instance) { instance_double(ReportBuilder, build: "REPORT\n") }
    let(:reporter) { described_class.new(env:, output:) }

    before do
      allow(GithubIntegration).to receive(:new).with(
        repo: 'org/repo', token: 'tok', issue_title: 'Flaky Specs Report'
      ).and_return(github)
      allow(github).to receive(:last_workflow_runs).with(workflow_file: 'ci.yml', count: 5).and_return(
        [{ head_branch: 'main', id: 99 }]
      )
      allow(github).to receive(:artifacts_for_run).with(99).and_return(
        [{ id: 1, name: 'rspec-results-1', archive_download_url: 'https://api.github.com/x' }]
      )
      allow(github).to receive(:download_artifact).and_return(['{"examples":[]}'])
      allow(github).to receive(:create_or_update_github_issue)
      allow(ReportBuilder).to receive(:new).and_return(report_builder_instance)
    end

    it 'generates a flaky spec report and updates the GitHub issue' do
      reporter.run

      expect(ReportBuilder).to have_received(:new).with(
        [{ branch: 'main', run_id: 99, json: '{"examples":[]}' }]
      )
      expect(output.string).to include('Flaky report:')
      expect(output.string).to include('REPORT')
      expect(github).to have_received(:create_or_update_github_issue).with("REPORT\n")
    end

    it 'ignores artifacts that do not start with rspec-results' do
      allow(github).to receive(:artifacts_for_run).with(99).and_return(
        [{ id: 1, name: 'other-artifact', archive_download_url: 'https://api.github.com/y' }]
      )

      reporter.run

      expect(ReportBuilder).to have_received(:new).with([])
      expect(github).not_to have_received(:download_artifact)
    end

    it 'uses the configurable issue title and artifact prefix' do
      custom_env = env.merge('FLAKY_ISSUE_TITLE' => 'Custom Report', 'FLAKY_ARTIFACT_PREFIX' => 'junit-')
      allow(GithubIntegration).to receive(:new).with(
        repo: 'org/repo', token: 'tok', issue_title: 'Custom Report'
      ).and_return(github)
      allow(github).to receive(:artifacts_for_run).with(99).and_return(
        [{ id: 1, name: 'junit-run-1', archive_download_url: 'https://api.github.com/z' }]
      )

      described_class.new(env: custom_env, output:).run

      expect(github).to have_received(:download_artifact)
    end

    it 'skips runs without a head branch' do
      allow(github).to receive(:last_workflow_runs).with(workflow_file: 'ci.yml', count: 5).and_return(
        [{ id: 99 }]
      )

      reporter.run

      expect(ReportBuilder).to have_received(:new).with([])
      expect(github).not_to have_received(:artifacts_for_run)
    end

    it 'skips cancelled runs' do
      allow(github).to receive(:last_workflow_runs).with(workflow_file: 'ci.yml', count: 5).and_return(
        [{ head_branch: 'main', id: 99, conclusion: 'cancelled' }]
      )

      reporter.run

      expect(ReportBuilder).to have_received(:new).with([])
      expect(github).not_to have_received(:artifacts_for_run)
    end

    it 'falls back to GITHUB_REPOSITORY when GITHUB_REPO_NAME is absent' do
      fallback_env = env.except('GITHUB_REPO_NAME').merge('GITHUB_REPOSITORY' => 'fallback/repo')
      allow(GithubIntegration).to receive(:new).with(
        repo: 'fallback/repo', token: 'tok', issue_title: 'Flaky Specs Report'
      ).and_return(github)

      described_class.new(env: fallback_env, output:).run

      expect(GithubIntegration).to have_received(:new).with(
        repo: 'fallback/repo', token: 'tok', issue_title: 'Flaky Specs Report'
      )
    end
  end

  describe '#initialize' do
    it 'raises a clear error when GITHUB_WORKFLOW_FILE is missing' do
      env = { 'GITHUB_REPO_NAME' => 'org/repo' }

      expect { described_class.new(env:) }.to raise_error(
        ArgumentError, /GITHUB_WORKFLOW_FILE/
      )
    end

    it 'raises a clear error when the repository is missing' do
      env = { 'GITHUB_WORKFLOW_FILE' => 'ci.yml' }

      expect { described_class.new(env:) }.to raise_error(
        ArgumentError, /GITHUB_REPO_NAME/
      )
    end
  end
end
