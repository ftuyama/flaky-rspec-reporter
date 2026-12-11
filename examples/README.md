# Example: live demo repository

Repository: **[ftuyama/flaky-spec-reporter-demo](https://github.com/ftuyama/flaky-spec-reporter-demo)**

This is the end-to-end smoke test for the `@v1` distribution. It lives in a
separate repository and uses both public entry points by tag:

- `ftuyama/flaky-rspec-reporter/actions/setup@v1`
- `ftuyama/flaky-rspec-reporter/.github/workflows/flaky-specs-reporter.yml@v1`

That makes it a realistic test of tag resolution, permissions, artifact
download and issue creation — not just a unit test with stubs.

Result: [issue #1](https://github.com/ftuyama/flaky-spec-reporter-demo/issues/1)

## What it demonstrates

- The setup action copies the formatter into the workspace.
- Two matrix shards upload separate `rspec-results-*` artifacts.
- The reporter scans completed runs across `main` and `demo`.
- The same spec fails on two branches and passes on others, so it is reported.
- A second run updates the same issue instead of creating a duplicate.

## How the flake is simulated

The `Tests` workflow runs the suite twice per branch:

| Shard | `DEMO_SIMULATE_FLAKE` | Result |
|---|---|---|
| `green` | `0` | `Checkout applies the discount once` passes |
| `flaky` | `1` | `Checkout applies the discount once` fails |

Because the workflow runs on `main` and on `demo`, the reporter sees failures on
two branches plus passing runs, which is exactly its flaky rule. The result is
deterministic, so the demo cannot go quiet by luck.

## `tests.yml`

```yaml
name: Tests

on:
  push:
    branches: [main, demo]
  workflow_dispatch:

permissions:
  contents: read
  actions: read

jobs:
  test:
    runs-on: ubuntu-latest
    strategy:
      fail-fast: false
      matrix:
        shard: [green, flaky]

    steps:
      - uses: actions/checkout@v7

      - uses: ruby/setup-ruby@v1
        with:
          ruby-version: '3.4'
          bundler-cache: true

      - run: mkdir -p artifacts

      - name: Set up flaky reporter
        id: flaky
        uses: ftuyama/flaky-rspec-reporter/actions/setup@v1

      - name: Run RSpec with Flaky Reporter
        env:
          DEMO_SIMULATE_FLAKE: ${{ matrix.shard == 'flaky' && '1' || '0' }}
        run: |
          bundle exec rspec \
            --require "${{ steps.flaky.outputs.formatter-path }}" \
            --format RSpec::Flaky::Formatter \
            --out artifacts/rspec-${{ matrix.shard }}.json
        continue-on-error: true

      - uses: actions/upload-artifact@v7
        with:
          name: rspec-results-${{ matrix.shard }}
          path: artifacts/
```

## `flaky-report.yml`

```yaml
name: Flaky Specs Reporter

on:
  workflow_dispatch:
  schedule:
    - cron: '0 3 * * *'

permissions:
  actions: read
  contents: read
  issues: write

jobs:
  report:
    uses: ftuyama/flaky-rspec-reporter/.github/workflows/flaky-specs-reporter.yml@v1
    with:
      workflow_file: tests.yml
      runs_count: 20
      issue_title: Flaky Specs Report
      artifact_prefix: rspec-results
```

## Expected report

After two completed runs (one on `main`, one on `demo`):

```markdown
- Number of runs processed: 2
- Result files processed: 4

| File:Line                  | Flaky Rate (%) | Failures / Total | Spec Description                    |
|----------------------------|----------------|------------------|-------------------------------------|
| `./spec/checkout_spec.rb:4` | 50.0           | 2/4              | Checkout applies the discount once  |
```
