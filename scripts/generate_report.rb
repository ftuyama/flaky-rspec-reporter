# frozen_string_literal: true

require_relative 'github_integration'
require_relative 'report_builder'

module FlakySpecReporter
  # Fetches workflow artifacts, builds a flaky-spec Markdown report, and updates the GitHub issue.
  class GenerateReport
    DEFAULT_RUNS_COUNT = 20
    DEFAULT_ARTIFACT_PREFIX = 'rspec-results'
    DEFAULT_ISSUE_TITLE = 'Flaky Specs Report'

    def initialize(env: ENV, github_class: GithubIntegration, report_builder_class: ReportBuilder, output: $stdout)
      @repo = env['GITHUB_REPO_NAME'] || env['GITHUB_REPOSITORY']
      @workflow_file = env['GITHUB_WORKFLOW_FILE'].to_s
      validate_required_env!

      @github = github_class.new(
        repo: @repo,
        token: env['GITHUB_TOKEN'],
        issue_title: env_or(env, 'FLAKY_ISSUE_TITLE', DEFAULT_ISSUE_TITLE)
      )
      @report_builder_class = report_builder_class
      @output = output
      @runs_count = env_or(env, 'WORKFLOW_RUNS_COUNT', DEFAULT_RUNS_COUNT.to_s).to_i
      @artifact_prefix = env_or(env, 'FLAKY_ARTIFACT_PREFIX', DEFAULT_ARTIFACT_PREFIX)
    end

    def run # rubocop:disable Metrics/AbcSize
      runs = github.last_workflow_runs(workflow_file:, count: runs_count)

      all_run_data = []
      runs.each do |run|
        branch = run[:head_branch] || run['head_branch']
        next if branch.to_s.empty? || skipped_conclusion?(run)

        run_id = run[:id] || run['id']
        github.artifacts_for_run(run_id).each do |artifact|
          next unless artifact[:name].start_with?(artifact_prefix)

          github.download_artifact(artifact).each do |json_str|
            all_run_data << { branch: branch, run_id: run_id, json: json_str }
          end
        end
      end

      report = report_builder_class.new(all_run_data).build

      output.puts("Flaky report:\n------\n\n#{report}")
      github.create_or_update_github_issue(report)
    end

    private

    attr_reader :github, :report_builder_class, :output, :workflow_file, :runs_count, :artifact_prefix, :repo

    def validate_required_env!
      missing = []
      missing << 'GITHUB_WORKFLOW_FILE' if @workflow_file.empty?
      missing << 'GITHUB_REPO_NAME (or GITHUB_REPOSITORY)' if @repo.to_s.empty?
      return if missing.empty?

      raise ArgumentError, "Missing required environment variable(s): #{missing.join(', ')}"
    end

    def env_or(env, key, default)
      value = env[key].to_s
      value.empty? ? default : value
    end

    # Tag pushes have no head branch, and cancelled/timed-out runs only upload
    # some matrices' artifacts — both would skew the branch comparison.
    def skipped_conclusion?(run)
      conclusion = run[:conclusion] || run['conclusion']
      %w[cancelled timed_out stale].include?(conclusion)
    end
  end
end
