# WikiClaude — Wikipedia search powered by Claude

A small Ruby on Rails app that answers your questions by letting **Claude
iteratively search Wikipedia**. You type a question, Claude calls a
`search_wikipedia` tool (which hits the real MediaWiki API), reads the results,
and writes you a grounded answer with links to its sources. Every search is
stored, and previous searches are listed in the sidebar.

This is a modern, Messages-API + tool-use take on Anthropic's classic
[Iterative Wikipedia Search cookbook](https://platform.claude.com/cookbook/third-party-wikipedia-wikipedia-search-cookbook).

## How it works

```
You ─▶ SearchesController ─▶ ClaudeWikipediaService
                                   │  (agentic tool-use loop)
                                   ▼
                            Claude (Messages API)
                                   │  calls search_wikipedia(query)
                                   ▼
                            WikipediaService ─▶ MediaWiki API
```

- **`app/services/wikipedia_service.rb`** — performs the actual Wikipedia
  search via the public MediaWiki API (`net/http`, no extra gems).
- **`app/services/claude_wikipedia_service.rb`** — runs the agentic loop with
  the official `anthropic` Ruby SDK: defines the `search_wikipedia` tool, feeds
  results back to Claude, and loops until Claude produces a final answer.
- **`Search` model** — stores the query, the answer, and the JSON list of
  Wikipedia sources Claude consulted.

## Requirements

- Ruby 3.4+
- An **Anthropic API key** (from <https://console.anthropic.com>)

## Setup

```bash
bundle install
bin/rails db:prepare
```

Set your API key (a standard `sk-ant-...` key — not a Claude Code OAuth token):

```bash
export ANTHROPIC_API_KEY="sk-ant-..."
```

Optionally pick a cheaper/faster model (defaults to `claude-opus-4-8`):

```bash
export ANTHROPIC_MODEL="claude-haiku-4-5"
```

## Run

```bash
bin/dev          # or: bin/rails server
```

Then open <http://localhost:3000>.

## Configuration

| Env var             | Default            | Purpose                          |
| ------------------- | ------------------ | -------------------------------- |
| `ANTHROPIC_API_KEY` | —                  | Required. Your Anthropic API key |
| `ANTHROPIC_MODEL`   | `claude-opus-4-8`  | Which Claude model to use        |
