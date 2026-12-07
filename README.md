<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/brand/banner/fitcher-banner-dark.png">
  <img alt="Fitcher: ask your data in plain language, get SQL, tables and charts back" src="docs/brand/banner/fitcher-banner-light.png" width="100%">
</picture>

<p align="center">
  <a href="https://github.com/nguyenminh1301/fitcher/releases"><img alt="Release" src="https://img.shields.io/github/v/release/nguyenminh1301/fitcher?sort=semver"></a>
  <a href="https://github.com/nguyenminh1301/fitcher/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/nguyenminh1301/fitcher/ci.yml?branch=develop&label=CI"></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-blue.svg"></a>
  <img alt="Platforms" src="https://img.shields.io/badge/docker-linux%2Famd64%20%7C%20linux%2Farm64-2496ED">
</p>

<p align="center">
  <a href="#quick-start">Quick start</a> ·
  <a href="#features">Features</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#documentation">Documentation</a> ·
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

Fitcher answers questions about your own data. Connect a database or upload a spreadsheet, ask in English or Vietnamese, for example "Which drink brought in the most money last month?", and it replies with a chart, a table, a short summary and the read-only SQL it ran to get every number.

It runs on your machine, works with the AI provider you choose (or a model on your own computer), sends no telemetry, and is open source under the MIT License.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/media/fitcher-ask-dark.gif">
  <img alt="A question typed into fitcher: which drink brought in the most money last month. fitcher checks the question step by step, answers with a ranked bar chart topped by Iced Caramel Latte at 3,771.04, and shows the read-only SQL behind it" src="docs/media/fitcher-ask-light.gif" width="100%">
</picture>

## Contents

- [Quick start](#quick-start)
- [Features](#features)
- [How it works](#how-it-works)
- [Connecting your data](#connecting-your-data)
- [Quality](#quality)
- [Documentation](#documentation)
- [Contributing](#contributing)
- [Status and support](#status-and-support)
- [Data and licences](#data-and-licences)

## Quick start

**Requirements:** [Docker](https://docs.docker.com/get-docker/) and about 4 GB of free memory, on Linux, macOS or Windows (x86-64 or ARM64).

Install the `fitcher` command, then start the app:

```bash
# Linux and macOS
curl -fsSL https://raw.githubusercontent.com/nguyenminh1301/fitcher/main/scripts/launcher/install.sh | sh
```

```powershell
# Windows (PowerShell)
irm https://raw.githubusercontent.com/nguyenminh1301/fitcher/main/scripts/launcher/install.ps1 | iex
```

```bash
fitcher start
```

Open [localhost:3000](http://localhost:3000) and follow the setup: connect a model provider with its key, or a model server on this computer, then connect your data. Everything is kept in one Docker volume, `fitcher-data`.

| Command | What it does |
| --- | --- |
| `fitcher start` | Starts fitcher, downloading it on the first run |
| `fitcher open` | Opens it in the browser |
| `fitcher status` | Shows whether it runs, its address and its data volume |
| `fitcher logs` | Follows the logs |
| `fitcher backup` | Saves the data to `fitcher-backup-<time>.tar.gz` |
| `fitcher upgrade` | Downloads the latest image and restarts on the same data |
| `fitcher stop` | Stops it; your data is kept |
| `fitcher remove` | Removes the container; add `--delete-data` to delete the data too |

The command is a small script that only wraps Docker; read it in [scripts/launcher](scripts/launcher). `FITCHER_PORT` changes the port.

<details>
<summary>Prefer plain Docker?</summary>

```bash
docker run -d --name fitcher -p 127.0.0.1:3000:3000 -v fitcher-data:/data ghcr.io/nguyenminh1301/fitcher
```

On Linux, add `--add-host=host.docker.internal:host-gateway` to reach a model server or database on the same computer.

</details>

<details>
<summary>Try it without a model key</summary>

The sample-data demo runs the web app with made-up data and no backend:

```bash
docker run -p 127.0.0.1:3000:3000 ghcr.io/nguyenminh1301/fitcher-demo
```

The same demo deploys to Vercel's free plan; [docs/install.md](docs/install.md#public-demo-on-vercel) gives the settings. Its key and password fields are locked, so nobody types a key into a public page.

</details>

[docs/install.md](docs/install.md) covers settings, local models, memory use and reaching fitcher from other machines. [docs/operations.md](docs/operations.md) covers backup, restore, upgrades and limits.

## Features

| | |
| --- | --- |
| **Ask in plain language** | Rankings, trends, comparisons between periods and filtered totals, with relative periods such as "last quarter" read in the source's fiscal calendar and your time zone. |
| **Hold a conversation** | Follow-ups reuse the previous query, "show it as a line chart" redraws without querying again, and "what does this term mean" is answered from what fitcher knows about the source. |
| **Get asked back** | An unclear question gets a clarifying question with options to pick, including "All data" when a period is missing. |
| **Read only what you chose** | Each source answers only from the tables you chose, and every query runs as a database user that can read only those tables. |
| **Connect in one click** | PostgreSQL, MySQL, MariaDB, SQL Server, or a CSV, Excel or Parquet upload. fitcher profiles the tables and drafts what it needs to know; drafted items answer at once and show as unreviewed until you approve them. |
| **Choose your models** | OpenAI, Anthropic, Gemini, DeepSeek, OpenRouter, Groq, Mistral, Ollama or any OpenAI-compatible endpoint, with a fallback chain of models for each task, free models only or the best ones. |
| **Check the work** | Every answer shows its SQL and steps, and the console opens the trace, cost and access decisions of any run. |
| **Stay safe** | Every question is screened for prompt injection before it reaches an AI model. By default the verdict is recorded on the Query log and the question goes through; blocking is switched on once the screener is accurate enough in both languages. |

The chat comes with a console of six areas: Overview, Sources, Documents, Quality, Activity and Settings. Both speak English and Vietnamese, follow light and dark themes, and work on desktop and phone.

## How it works

![How the pieces fit together](docs/architecture/system.svg)

fitcher is one Docker container. The web app is the only open port; behind it the API runs the agent, and an embedded ClickHouse server holds your copied data, the search index and the run logs (or `CLICKHOUSE_URL` points to a ClickHouse server of your own). Settings, sources and the encrypted provider keys live in a small SQLite file next to them in `/data`. The agent sends each language task to the models you connected through an LLM gateway inside the API, which tries each task's models in order. Search uses a local multilingual embedding model by default, so it needs no key.

fitcher is a personal app: there are no accounts, and the API answers only the machine it runs on unless an owner password is set and the browser signs in with it.

### How a question is answered

![How a question is answered](docs/architecture/question-flow.svg)

A question goes through a safety check first. The agent then works out what is being asked, matches the words to the source's metrics, checks that the question is clear and about this data, writes one read-only query, validates and runs it, and picks a chart. If the query fails, the agent fixes it and tries again up to three times; if it still fails, you see the last SQL and the error. Each step shows on screen as it happens, and the numbers in the answer always come from the database, never from the AI model.

### What the agent can read

![What the agent can read](docs/architecture/access-control.svg)

Making a source ready gives its chosen tables to one read-only database user, which every query runs as, so the database itself stops a query from reading anything else. A question about other data is refused before any SQL is written, and every query and refusal goes to the audit log on the Query log page. The knowledge search only keeps the AI's context small and relevant; the database user's grants are what enforce it. The [security guide](docs/security.md) has the threat model and a hardening checklist.

### Built with

| Component | Technology |
| --- | --- |
| Web app | Next.js, ECharts, TanStack Table |
| API and agent | FastAPI with streamed responses, LangGraph, sqlglot |
| AI models | Any provider you connect, called in process through the LiteLLM SDK; a local multilingual embedding model with fastembed, or a provider's embedding model |
| Data, search and run logs | ClickHouse, embedded or your own; search combines meaning-based and keyword scoring |
| App state | SQLite, with provider keys encrypted by the instance's own key |
| Packaging | One image supervised by s6-overlay |

## Connecting your data

![Bringing in a new data source](docs/architecture/onboarding.svg)

1. Connect a PostgreSQL, MySQL or MariaDB database, or a SQL Server database (copied, never read live), or upload a CSV, Excel or Parquet file, on the Sources page or in the setup's Data step. The [Sources section of the jobs guide](jobs/README.md#connecting-a-source-in-the-interface) gives the read-only database user to create.
2. Choose the tables, and whether to read each one live or copy it on a schedule. Smaller tables are proposed live, larger ones as copies.
3. Make the source ready to answer. fitcher profiles the tables, drafts the source's terms, metrics and example questions with an AI model (the setup says it is a paid call when it is), and builds the search index. The first question can be asked straight away.

Everything after that is optional. On the Quality pages you can approve or edit each drafted item, run the source's test questions, and turn disliked or failed answers into new examples. Manuals, policies and glossaries can be added on the Documents page once documents are turned on.

Behind the interface, what fitcher knows about a source is a Domain Pack: a set of YAML files checked against a JSON Schema. [packs/](packs/README.md#onboarding-a-company) describes the files and [jobs/](jobs/README.md) the commands that build them by hand.

## Quality

Each source can carry test questions with known answers: comparisons between two periods, top N rankings, filters, monthly trends, and questions that should be clarified, refused or declined as off-topic. The evaluation scores each step separately (the type of question, what was extracted, what was found in the search index and whether the result matches) and compares result sets rather than SQL text. The Evaluation page shows the share of correct results, and the Models page shows it next to each model; it guides the choice of models and never blocks using one.

Last measured on 2026-11-10 with the development datasets:

| Pack | Industry | Correct results | Report |
| --- | --- | --- | --- |
| `ecommerce_twin` | E-commerce | 42 of 45 (93%) | [report](docs/eval/spec-building-fixes-report.md) |
| `iowa_liquor` | Spirits wholesale | 30 of 35 (86%) | [report](docs/eval/spec-building-fixes-report.md) |

![Every run is traced](docs/architecture/tracing.svg)

Every run is logged in ClickHouse for 90 days: each step, SQL attempt, model call with its estimated cost, and access decision. The Activity area reads them on its Runs, Query log and Costs pages, and [docs/tracing.md](docs/tracing.md) shows how to read one trace.

## Documentation

| Guide | What it covers |
| --- | --- |
| [Install](docs/install.md) | First start, settings, local models, data sources, reaching fitcher from other machines, the public demo |
| [Operations](docs/operations.md) | Backup, restore, upgrades, an external ClickHouse, limits and load measurements |
| [Security](docs/security.md) | Threat model and hardening checklist |
| [Tracing](docs/tracing.md) | Reading a run's steps, SQL attempts, model calls and costs |
| [API](docs/api.md) | Asking a question and following the stream from your own code |
| [Domain Packs](packs/README.md) and [Jobs](jobs/README.md) | What fitcher knows about a source and the commands that build it |
| [Decisions](docs/DECISIONS.md) and [Master plan](docs/MASTER_PLAN.md) | The binding architecture and how the product got here |

## Contributing

Contributions are welcome. Branch from `develop` and open a pull request back to it. [CONTRIBUTING.md](CONTRIBUTING.md) describes the development setup, the checks, and the branch and commit message format.

## Status and support

fitcher 1.0.0 is the first stable release. [CHANGELOG.md](CHANGELOG.md) lists every change since.

- Found a bug or want a feature? [Open an issue](https://github.com/nguyenminh1301/fitcher/issues).
- Found a vulnerability? Follow [SECURITY.md](SECURITY.md) and do not post it publicly.

## Data and licences

fitcher is released under the [MIT License](LICENSE). The licence covers this repository's code and documentation, not the datasets or models it works with.

Datasets are never committed; downloads stay in the Git-ignored `data/` folder. FreeEcommerceTwin14M is licensed CC BY-NC 4.0 for non-commercial use. Iowa Liquor Sales 2025 is published by the Iowa Department of Revenue under CC BY 4.0. The café data in the animation above is made up.
