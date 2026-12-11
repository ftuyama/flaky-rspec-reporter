<div align="center">

<img src="docs/favicon.svg" alt="" width="72" height="72" />

<h1>Flaky RSpec Reporter</h1>

<p>
  <strong>The end of “just re-run the build”.</strong><br />
  Finds the specs that fail on some branches and pass on others — and keeps one report issue up to date, so your team knows exactly what to fix.
</p>

<p>
  <a href="#-get-started-in-2-minutes"><b>▸ Get started</b></a> ·
  <a href="https://github.com/ftuyama/flaky-spec-reporter-demo">Live demo</a> ·
  <a href="#-why-teams-pick-it">Why teams use it</a> ·
  <a href="INSTALL.md">All options</a> ·
  <a href="https://ftuyama.github.io/flaky-rspec-reporter/">Website</a>
</p>

<p>
  <a href="https://github.com/ftuyama/flaky-rspec-reporter/actions/workflows/tests.yml"><img src="https://github.com/ftuyama/flaky-rspec-reporter/actions/workflows/tests.yml/badge.svg" alt="Tests" /></a>
  <img src="https://img.shields.io/badge/Ruby-3.4-CC342D?logo=ruby&logoColor=white" alt="Ruby 3.4" />
  <img src="https://img.shields.io/badge/GitHub%20Actions-ready-2088FF?logo=githubactions&logoColor=white" alt="GitHub Actions ready" />
  <img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License" />
  <img src="https://img.shields.io/badge/price-%240%20forever-2ea44f" alt="Free forever" />
</p>

<p>
  <img src="docs/report-issue.png" alt="A GitHub issue listing a flaky spec with its flaky rate and failure count" width="820" />
  <br />
  <sub><i>One issue. Every flaky spec. Updated on every run.</i></sub>
</p>

<p>
  <sub>No files committed to your repo · No SaaS · No dashboard to ignore · MIT licensed</sub>
</p>

</div>

---

## 🚨 Your CI is lying to you

You already know the ritual: the build goes red, someone clicks **Re-run failed jobs**, it goes green, everyone shrugs and moves on. Nothing gets fixed, and the next person hits the same wall.

Flaky specs don't announce themselves. They hide:

- 🎲 Fail on `main`, pass on your PR — so nobody knows if the bug is real.
- 🔁 Fail once, then pass forever — no trace left behind to investigate.
- 🙈 Fail on one branch only — reported as a real regression, wasting an afternoon.
- 🧟 Get “fixed” by a `sleep 5`, a `retry: 3`, or a deleted assertion — technical debt with a green badge.

Every one of those is a **retry you paid for** and a **bug you shipped anyway**.

## ✅ What this does instead

Flaky RSpec Reporter reads your GitHub Actions history and does the detective work for you:

1. **Collects** — one JSON file per test run, written by a tiny RSpec formatter.
2. **Compares** — downloads those artifacts from your last runs and groups failures **by branch**.
3. **Reports** — a spec is called flaky **only if it failed on two different branches**. Then it lands in one issue, with its flaky rate, failure count and description.

Failures on a single branch? **Ignored** — that's a regression, not a ghost. No noise, no false alarms.

| The old way | With Flaky RSpec Reporter |
|---|---|
| Re-run the build and hope | Know the flaky rate of every suspect spec |
| “It failed on my machine” arguments | File, line and description, right there |
| Flaky failures mixed with real ones | Two-branch rule, so real regressions stay visible |
| A TODO in someone's head | An issue with a status, an owner and a history |

## 💎 Why teams pick it

| Why it matters | What you get |
|---|---|
| **Quiet by design** | The two-branch rule kills the noise. Your report issue stays short enough to actually read. |
| **Zero config** | One input: `workflow_file`. Everything else has a sane default. |
| **Nothing in your repo** | No gem to add, no config file, no vendored code. The action copies what it needs and leaves. |
| **Works where you already work** | The report is a GitHub issue — assignable, labelable, closeable, searchable. No new dashboard to ignore. |
| **Matrix and shards ready** | Artifact names are prefixed per shard, so parallel suites are handled natively. |
| **Your schedule, your rules** | Nightly, hourly or on demand. Scan 20 runs or 200. Rename the issue to whatever your team reads. |
| **Boring on purpose** | Plain Ruby, MIT licensed, no SaaS, no token to buy, no data leaving your repository. |

## 🚀 Get started in 2 minutes

**1. Record every spec run.** Add the setup step and point RSpec at the formatter:

```yaml
- uses: ftuyama/flaky-rspec-reporter/actions/setup@v1
  id: flaky

- name: Run RSpec
  run: |
    bundle exec rspec \
      --require "${{ steps.flaky.outputs.formatter-path }}" \
      --format RSpec::Flaky::Formatter \
      --out artifacts/rspec.json
  continue-on-error: true

- uses: actions/upload-artifact@v7
  with:
    name: rspec-results
    path: artifacts/
```

> `continue-on-error: true` keeps the flaky failure from breaking your build. Surfacing it is the reporter's job.

**2. Add the report job.** One job, one parameter:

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

**That's the whole installation.** First run creates the issue, every run after updates it in place.

> Tuning the scan window, issue title, artifact prefix, retention, local runs or manual install? Everything lives in **[INSTALL.md](INSTALL.md)**.

## 📦 What lands in your issue

- Number of runs processed, generation date and the first run in the window.
- A table of every flaky spec: **file:line**, **flaky rate (%)**, **failures / total runs**, and the **spec description**.
- Only the specs that earned it — two branches or nothing.

Artifacts are kept for your upload step's retention period (GitHub's default is 90 days), which is the natural limit of the lookback window.

## 🔬 See it live

[**flaky-spec-reporter-demo**](https://github.com/ftuyama/flaky-spec-reporter-demo) is a minimal public repository that uses both `@v1` entry points end to end: the setup action and the reusable workflow.

Its `Tests` workflow runs a two-shard matrix on `main` and `demo` — one shard passes, the other fails — so the reporter sees the same spec fail on two branches and pass on others. It then creates one issue and keeps updating it in place:

[**The generated report issue →**](https://github.com/ftuyama/flaky-spec-reporter-demo/issues/1)

```text
Number of runs processed: 2
Result files processed: 4

| ./spec/checkout_spec.rb:4 | 50.0 | 2/4 | Checkout applies the discount once |
```

The full setup is in [`examples/`](examples/README.md).

<div align="center">

<h2>Stop paying for the same red build twice</h2>

<p>
  <strong>Free. MIT licensed. Five minutes to install.</strong><br />
  No files added to your repo, no service to sign up for, no subscription to forget.
</p>

<p>
  <a href="INSTALL.md"><b>▸ Install it now</b></a> ·
  <a href="https://github.com/ftuyama/flaky-rspec-reporter">Star the repo</a> ·
  <a href="https://ftuyama.github.io/flaky-rspec-reporter/">See the website</a>
</p>

</div>

## 🛠 Development

```bash
bundle install
bundle exec rspec spec/scripts
```

The specs under `spec/models` intentionally include flaky examples used to demo the reporter.

### Releasing

The installation snippets point at `@v1`, so a tag must exist before publishing a
change to the action. After merging, tag the release and move the major alias:

```bash
git tag -a v1.1.0 -m "v1.1.0"
git tag -fa v1 -m "v1"
git push origin v1.1.0
git push origin v1 --force
```

## 📄 License

MIT — free to use, fork, and ship. No strings attached.
