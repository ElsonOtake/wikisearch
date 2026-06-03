require "net/http"
require "json"

# Thin wrapper around the public MediaWiki API. This is what actually
# "searches Wikipedia" — Claude decides *what* to search for and calls this
# through tool use (see ClaudeWikipediaService).
class WikipediaService
  API_ENDPOINT = "https://en.wikipedia.org/w/api.php".freeze
  # Wikipedia asks every client to send a descriptive User-Agent.
  USER_AGENT = "WikipediaClaudeSearch/1.0 (https://example.com; hello@example.com)".freeze
  EXTRACT_CHAR_LIMIT = 3_000

  # Returns up to `limit` matching pages, each with its title, canonical URL
  # and a plain-text intro extract for Claude to read.
  #
  # [{ "title" => "Ruby (programming language)",
  #    "url" => "https://en.wikipedia.org/wiki/Ruby_(programming_language)",
  #    "extract" => "Ruby is an interpreted..." }, ...]
  def self.search(query, limit: 3)
    titles = search_titles(query, limit:)
    return [] if titles.empty?

    extracts = fetch_extracts(titles)
    titles.map do |title|
      {
        "title" => title,
        "url" => page_url(title),
        "extract" => extracts[title].to_s
      }
    end
  end

  def self.search_titles(query, limit:)
    data = get(
      action: "query",
      list: "search",
      srsearch: query,
      srlimit: limit,
      format: "json"
    )
    data.dig("query", "search")&.map { |hit| hit["title"] } || []
  end

  # One batched request fetches the intro extracts for every matched title.
  def self.fetch_extracts(titles)
    data = get(
      action: "query",
      prop: "extracts",
      exintro: 1,
      explaintext: 1,
      redirects: 1,
      titles: titles.join("|"),
      format: "json"
    )

    pages = data.dig("query", "pages") || {}
    normalized = build_normalization_map(data)

    extracts = {}
    pages.each_value do |page|
      extracts[page["title"]] = page["extract"].to_s.truncate(EXTRACT_CHAR_LIMIT)
    end

    # Map the originally-requested titles back to their (possibly redirected) extract.
    titles.index_with do |title|
      resolved = normalized[title] || title
      extracts[resolved] || extracts[title] || ""
    end
  end

  # Wikipedia may normalize/redirect a requested title to a canonical one.
  def self.build_normalization_map(data)
    map = {}
    Array(data.dig("query", "normalized")).each { |n| map[n["from"]] = n["to"] }
    Array(data.dig("query", "redirects")).each { |r| map[r["from"]] = r["to"] }
    map
  end

  def self.page_url(title)
    "https://en.wikipedia.org/wiki/#{ERB::Util.url_encode(title.tr(' ', '_'))}"
  end

  def self.get(params)
    uri = URI(API_ENDPOINT)
    uri.query = URI.encode_www_form(params)

    request = Net::HTTP::Get.new(uri)
    request["User-Agent"] = USER_AGENT

    response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 10) do |http|
      http.request(request)
    end

    JSON.parse(response.body)
  rescue StandardError => e
    Rails.logger.warn("[WikipediaService] request failed: #{e.class}: #{e.message}")
    {}
  end
end
