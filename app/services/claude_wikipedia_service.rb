require "anthropic"

# Answers a user's question by letting Claude iteratively search Wikipedia.
#
# This is the modern, Messages-API + tool-use equivalent of the legacy
# "Iterative Wikipedia Search" cookbook: instead of XML stop-sequences on the
# old completions API, Claude calls a real `search_wikipedia` tool, we execute
# the search against the MediaWiki API (WikipediaService), feed the results
# back, and loop until Claude produces a final answer.
#
# Usage:
#   result = ClaudeWikipediaService.new.answer("What is the capital of Brazil?")
#   result[:answer]   # => "Brasília is the capital of Brazil..."
#   result[:sources]  # => [{ "title" => ..., "url" => ... }, ...]
class ClaudeWikipediaService
  # Per the Anthropic guidance, default to the most capable model. Override
  # with ANTHROPIC_MODEL (e.g. "claude-haiku-4-5") to trade cost for speed.
  MODEL = ENV.fetch("ANTHROPIC_MODEL", "claude-opus-4-8").freeze
  MAX_TOOL_ROUNDS = 5
  MAX_TOKENS = 1_500

  SYSTEM_PROMPT = <<~PROMPT.freeze
    You are a research assistant that answers questions using Wikipedia.

    You have a `search_wikipedia` tool. Use it to look up the facts you need
    before answering — do not rely on memory for anything that could be
    outdated or that you are unsure about. You may search multiple times,
    using short keyword queries that each target one part of the question.

    Once you have enough information, write a clear, well-structured answer in
    your own words. Ground every claim in the search results. If Wikipedia does
    not contain the answer, say so plainly rather than guessing.
  PROMPT

  TOOLS = [
    {
      name: "search_wikipedia",
      description: "Search English Wikipedia and return the most relevant pages, " \
                   "each with its title, URL and an intro extract. Use short keyword queries.",
      input_schema: {
        type: "object",
        properties: {
          query: {
            type: "string",
            description: "Keyword search query, e.g. 'capital of Brazil'"
          }
        },
        required: ["query"]
      }
    }
  ].freeze

  def initialize(client: nil)
    # Reads ANTHROPIC_API_KEY from the environment by default.
    @client = client || Anthropic::Client.new
  end

  def answer(question)
    messages = [{ role: "user", content: question }]
    sources = {} # url => { title, url }, de-duplicated across rounds

    MAX_TOOL_ROUNDS.times do
      response = create_message(messages)
      messages << { role: "assistant", content: serialize_content(response.content) }

      tool_uses = response.content.select { |block| block.type == :tool_use }

      if tool_uses.empty?
        return {
          answer: extract_text(response.content),
          sources: sources.values
        }
      end

      tool_results = tool_uses.map do |tool_use|
        pages = run_tool(tool_use)
        pages.each { |page| sources[page["url"]] ||= page.slice("title", "url") }
        {
          type: "tool_result",
          tool_use_id: tool_use.id,
          content: format_results(pages)
        }
      end

      messages << { role: "user", content: tool_results }
    end

    # Ran out of tool rounds — ask Claude for a final answer with no more tools.
    final = create_message(messages, tools: [])
    { answer: extract_text(final.content), sources: sources.values }
  end

  private

  def create_message(messages, tools: TOOLS)
    @client.messages.create(
      model: MODEL,
      max_tokens: MAX_TOKENS,
      # Prompt caching pattern: the system prompt is stable across requests, so
      # mark it cacheable. (Short prompts fall below the cache minimum and are
      # simply served uncached — the breakpoint is harmless either way.)
      system_: [
        { type: "text", text: SYSTEM_PROMPT, cache_control: { type: "ephemeral" } }
      ],
      messages: messages,
      tools: tools
    )
  end

  def run_tool(tool_use)
    return [] unless tool_use.name == "search_wikipedia"

    query = symbolize(tool_use.input)[:query].to_s
    return [] if query.blank?

    WikipediaService.search(query, limit: 3)
  end

  # Convert response content blocks back into plain hashes so they can be
  # echoed into the next request's message history.
  def serialize_content(blocks)
    blocks.map do |block|
      case block.type
      when :text
        { type: "text", text: block.text }
      when :tool_use
        { type: "tool_use", id: block.id, name: block.name, input: block.input }
      end
    end.compact
  end

  def extract_text(blocks)
    blocks.select { |block| block.type == :text }.map(&:text).join("\n").strip
  end

  def format_results(pages)
    return "No Wikipedia results found for that query." if pages.empty?

    pages.map do |page|
      "Title: #{page['title']}\nURL: #{page['url']}\nExtract: #{page['extract']}"
    end.join("\n\n---\n\n")
  end

  def symbolize(input)
    input.respond_to?(:to_h) ? input.to_h.symbolize_keys : input
  end
end
