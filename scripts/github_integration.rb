# frozen_string_literal: true

require 'octokit'
require 'zip'
require 'net/http'
require 'uri'

# Github Integration to fetch artifacts and manage issue
class GithubIntegration
  MAX_RETRY_ATTEMPTS = 2
  MAX_REDIRECTS = 3
  MAX_RATE_LIMIT_WAIT = 60
  OPEN_TIMEOUT = 10
  READ_TIMEOUT = 30

  RETRYABLE_ERRORS = [
    Octokit::ServerError,
    Octokit::TooManyRequests,
    Faraday::ConnectionFailed,
    Faraday::TimeoutError
  ].freeze

  attr_reader :repo, :token, :client, :issue_title

  ARTIFACTS_TRANSFORMATIONS = {
    id: :id,
    name: :name,
    size_in_bytes: :size,
    archive_download_url: [:archive_download_url],
    created_at: :created_at
  }.freeze

  def initialize(repo:, token:, issue_title: 'Flaky Specs Report')
    @repo = repo
    @token = token
    @issue_title = issue_title
    @client = Octokit::Client.new(access_token: token)
  end

  # Get last N workflow runs for a given workflow file and branch
  def last_workflow_runs(workflow_file:, count: 10)
    with_api_retries do
      resp = client.workflow_runs(@repo, workflow_file, status: 'completed')
      resp[:workflow_runs].first(count)
    end
  end

  # List artifacts for a workflow run
  def artifacts_for_run(run_id)
    with_api_retries do
      client.workflow_run_artifacts(@repo, run_id)[:artifacts]
    end
  end

  def download_artifact(artifact)
    download_url = get_artifact_download_url(artifact[:id])
    return [] if download_url.nil?

    puts("Downloading #{artifact[:name]} ##{artifact[:id]}") # rubocop:disable Rails/Output
    extract_json_from_zip(http_get(URI(download_url)))
  end

  def extract_json_from_zip(zip_bytes)
    json = []
    Zip::File.open_buffer(zip_bytes) do |zip|
      zip.each do |entry|
        json << entry.get_input_stream.read if entry.name.end_with?('.json')
      end
    end
    json
  end

  def create_or_update_github_issue(body)
    existing = open_issues.find { |i| i[:title] == issue_title }

    if existing
      client.update_issue(@repo, existing[:number], body: body)
    else
      client.create_issue(@repo, issue_title, body)
    end
  end

  private

  # The issues endpoint returns 30 per page by default; without pagination a
  # busy repository gets a duplicate report issue on every run.
  def open_issues
    previous = client.auto_paginate
    client.auto_paginate = true
    client.issues(@repo, state: 'open')
  ensure
    client.auto_paginate = previous
  end

  # Get the signed download URL from the artifact 302 redirect (via Octokit).
  def get_artifact_download_url(artifact_id)
    with_api_retries do
      client.artifact_download_url(@repo, artifact_id)
    end
  rescue StandardError => e
    warn("Skipping artifact #{artifact_id}: #{e.message}")
    nil
  end

  # Artifact download URLs are pre-signed and may redirect to object storage.
  def http_get(uri, redirects: 0)
    raise("Too many redirects downloading #{uri}") if redirects > MAX_REDIRECTS

    response = Net::HTTP.start(
      uri.host, uri.port,
      use_ssl: uri.scheme == 'https',
      open_timeout: OPEN_TIMEOUT,
      read_timeout: READ_TIMEOUT
    ) do |http|
      http.request(Net::HTTP::Get.new(uri))
    end

    case response
    when Net::HTTPSuccess then response.body
    when Net::HTTPRedirection then http_get(URI(response['location']), redirects: redirects + 1)
    else raise("Failed to download artifact: HTTP #{response.code}")
    end
  end

  def with_api_retries(attempt: 0, &block)
    yield
  rescue *RETRYABLE_ERRORS => e
    raise e if attempt >= MAX_RETRY_ATTEMPTS

    sleep(retry_delay(e, attempt))
    with_api_retries(attempt: attempt + 1, &block)
  end

  def retry_delay(error, attempt)
    if error.is_a?(Octokit::TooManyRequests)
      resets_in = error.context&.resets_in.to_i
      [[resets_in, 1].max, MAX_RATE_LIMIT_WAIT].min
    else
      attempt + 1
    end
  end
end
