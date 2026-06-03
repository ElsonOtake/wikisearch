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

### Secrets (1Password)

The Anthropic API key lives in 1Password and is injected at runtime by the
[1Password CLI](https://developer.1password.com/docs/cli/) (`op`) — no secret is
ever written to disk. The committed [`.env`](.env) file holds only 1Password
secret *references* (e.g. `op://Employee/API_KEY/ANTHROPIC`), not the key itself.

## Run

Start the app through `op run`, which resolves the references and passes the
real values into the process environment only:

```bash
env -u ANTHROPIC_API_KEY op run --env-file=.env -- bin/dev
```

Then open <http://localhost:3000>.

> **Why `env -u ANTHROPIC_API_KEY`?** `op run` will *not* override an
> environment variable that is already set. Some shells (e.g. terminals spawned
> by an IDE) inherit a stale `ANTHROPIC_API_KEY` that would shadow the 1Password
> reference and cause `401 invalid x-api-key`. `env -u` strips it so `op run`
> always injects the value from `.env`. Plain `op run --env-file=.env -- bin/dev`
> is fine in any shell that doesn't already export the variable.

To override a value locally without 1Password (e.g. a throwaway key), put it in
`.env.local` — that file is gitignored.

## Configuration

| Env var             | Default            | Purpose                          |
| ------------------- | ------------------ | -------------------------------- |
| `ANTHROPIC_API_KEY` | —                  | Required. Your Anthropic API key |
| `ANTHROPIC_MODEL`   | `claude-opus-4-8`  | Which Claude model to use        |
