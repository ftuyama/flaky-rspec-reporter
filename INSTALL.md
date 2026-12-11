# Installation and configuration

Detailed setup for the Flaky RSpec Reporter. For the short version, see the [README](../README.md).

## Requirements

- RSpec running in GitHub Actions.
- A token with `actions: read` and `issues: write`. In GitHub Actions, `GITHUB_TOKEN` is enough.
- Artifacts retained long enough to cover the runs you want to scan (GitHub's default is 90 days).

## 1. Test job: record every example

The `setup` action copies the formatter into your workspace; RSpec loads it with `--require`.

```yaml
- name: Set up flaky reporter
  id: flaky
  uses: ftuyama/flaky-rspec-reporter/actions/setup@v1

- name: Run RSpec
  run: |
    bundle exec rspec \
      --require "${{ steps.flaky.outputs.formatter-path }}" \
      --format RSpec::Flaky::Formatter \
      --out artifacts/flaky-rspec-${{ matrix.run }}.json
  continue-on-error: true

- name: Upload results
  uses: actions/upload-artifact@v4
  with:
    name: rspec-results-${{ matrix.run }}
    path: artifacts/
```

Notes:

- **Artifact name.** It must start with `rspec-results` (configurable with `artifact_prefix` in the report job). If you run a matrix, keep the name unique per shard.
- **`--out` path.** Any path works; only the uploaded artifact matters.
- **`continue-on-error`.** Keep it so a flaky failure does not fail the build; the reporter is what surfaces it.
- **Where to copy.** The action defaults to `vendor/flaky-rspec-reporter/`. Change it with `with: path: tmp/flaky-reporter`.
- **Local development.** You can also add `require_relative '../lib/rspec/flaky/formatter'` in `spec/spec_helper.rb` if you vendored the file manually.

### Setup action inputs

| Input | Default | Description |
|---|---|---|
| `path` | `vendor/flaky-rspec-reporter` | Directory (relative to the workspace) where `formatter.rb` is copied. |

### Setup action output

| Output | Description |
|---|---|
| `formatter-path` | Absolute path to `formatter.rb`; pass it to `rspec --require`. |

## 2. Report job: call the reusable workflow

```yaml
name: Flaky Specs Reporter

on:
  schedule:
    - cron: '0 2 * * *'
  workflow_dispatch:

permissions:
  actions: read
  contents: read
  issues: write

jobs:
  report:
    uses: ftuyama/flaky-rspec-reporter/.github/workflows/flaky-specs-reporter.yml@v1
    with:
      workflow_file: tests.yml
```

`workflow_file` is the only required input: the **filename** of the workflow that uploads the `rspec-results-*` artifacts.

### Permissions

`GITHUB_TOKEN` is passed to the called workflow automatically, but it can only be **downgraded**. The caller must grant:

```yaml
permissions:
  actions: read    # list runs and download artifacts
  contents: read   # checkout the reporter
  issues: write    # create/update the report issue
```

Without `issues: write`, the job fails with a 403 when it tries to write the issue. Without `actions: read`, it cannot list runs or download artifacts.

### Inputs

| Input | Required | Default | Description |
|---|---|---|---|
| `workflow_file` | yes | — | Filename of the workflow that runs RSpec (e.g. `tests.yml`). |
| `runs_count` | no | `20` | How many completed runs to scan, most recent first. |
| `issue_title` | no | `Flaky Specs Report` | Title of the issue that is created/updated. |
| `artifact_prefix` | no | `rspec-results` | Prefix of the artifact names that contain the formatter JSON. |

Full example:

```yaml
jobs:
  report:
    uses: ftuyama/flaky-rspec-reporter/.github/workflows/flaky-specs-reporter.yml@v1
    with:
      workflow_file: tests.yml
      runs_count: 50
      issue_title: Nightly Flaky Tests
      artifact_prefix: rspec-results
```

### Schedule

`schedule` only runs in the repository that hosts the reusable workflow. In your repo, the `schedule` block in the caller workflow is what triggers the report. Remove it if you only want manual runs.

## How the report is built

1. Each test run writes one JSON file with every example: status, file, line and description.
2. The report job lists the last `runs_count` completed runs of `workflow_file`, downloads every artifact whose name starts with `artifact_prefix`, and groups failures by branch.
3. A spec is reported only if it failed in runs from at least **two distinct branches**.
4. The issue is created on the first run and updated in place afterwards.

If no runs or artifacts are found, the job finishes successfully with an empty report.

## Manual run

In your repo: **Actions** → **Flaky Specs Reporter** → **Run workflow**.

From a terminal, with a token that has `actions: read` and `issues: write`:

```bash
BUNDLE_GEMFILE=Gemfile.reporter bundle install
GITHUB_TOKEN=ghp_xxx \
GITHUB_WORKFLOW_FILE=tests.yml \
BUNDLE_GEMFILE=Gemfile.reporter bundle exec ruby scripts/run.rb
```

`GITHUB_REPO_NAME` defaults to `GITHUB_REPOSITORY` when running inside Actions.

## Manual (copy) install

If reusable workflows are not available in your setup, vendor the files:

- `lib/rspec/flaky/formatter.rb`
- `scripts/generate_report.rb`
- `scripts/report_builder.rb`
- `scripts/github_integration.rb`
- `scripts/run.rb`
- `Gemfile.reporter`

Then run the reporter from a job that has `actions: read` and `issues: write`:

```bash
BUNDLE_GEMFILE=Gemfile.reporter bundle install
GITHUB_TOKEN=... GITHUB_REPO_NAME=owner/repo GITHUB_WORKFLOW_FILE=tests.yml \
  BUNDLE_GEMFILE=Gemfile.reporter bundle exec ruby scripts/run.rb
```

Supported environment variables:

| Variable | Required | Default | Description |
|---|---|---|---|
| `GITHUB_TOKEN` | yes | — | Token used for the API calls. |
| `GITHUB_WORKFLOW_FILE` | yes | — | Workflow filename to scan. |
| `GITHUB_REPO_NAME` | no | `GITHUB_REPOSITORY` | `owner/repo` to report on. |
| `WORKFLOW_RUNS_COUNT` | no | `20` | Number of completed runs to scan. |
| `FLAKY_ISSUE_TITLE` | no | `Flaky Specs Report` | Issue title. |
| `FLAKY_ARTIFACT_PREFIX` | no | `rspec-results` | Artifact name prefix. |

## Versioning

Pin the major tag (`@v1`) for automatic minor updates, or a commit SHA for full reproducibility:

```yaml
uses: ftuyama/flaky-rspec-reporter/.github/workflows/flaky-specs-reporter.yml@<full-sha>
```

The reusable workflow checks out its own source at the exact ref you called (`job.workflow_sha`), so the scripts always match the workflow version.

## Troubleshooting

- **`Resource not accessible by integration` / 403`** — the caller is missing `issues: write` or `actions: read`.
- **`No flaky specs detected across runs` with a known flaky spec** — check that the artifact names start with `artifact_prefix`, that `workflow_file` points to the workflow that uploads them, and that the runs are `completed`.
- **Only one branch in the report** — a spec must fail on two different branches. Failures on a single branch are treated as a regression.
- **No artifacts downloaded** — expired artifacts are not available. Check the `retention-days` of your upload step, lower `runs_count`, or increase retention.
