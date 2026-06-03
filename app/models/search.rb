class Search < ApplicationRecord
  validates :query, presence: true

  scope :recent, -> { order(created_at: :desc) }

  # `sources` is stored as a JSON array of { "title" => ..., "url" => ... }.
  def sources_list
    JSON.parse(sources.presence || "[]")
  rescue JSON::ParserError
    []
  end

  def sources_list=(list)
    self.sources = Array(list).to_json
  end

  # Short label used in the sidebar.
  def title
    query.to_s.truncate(60)
  end
end
