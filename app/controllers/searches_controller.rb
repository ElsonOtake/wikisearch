class SearchesController < ApplicationController
  before_action :load_sidebar

  def index
    @search = Search.new
  end

  def show
    @search = Search.find(params[:id])
    render :index
  end

  def create
    query = params.dig(:search, :query).to_s.strip

    if query.blank?
      @search = Search.new
      flash.now[:alert] = "Please enter something to search for."
      return render :index, status: :unprocessable_entity
    end

    result = ClaudeWikipediaService.new.answer(query)

    @search = Search.create!(
      query: query,
      result: result[:answer],
      sources_list: result[:sources]
    )

    redirect_to search_path(@search)
  rescue => e
    Rails.logger.error("[SearchesController] search failed: #{e.class}: #{e.message}")
    @search = Search.new(query: query)
    flash.now[:alert] = "Sorry, the search could not be completed. Please try again."
    render :index, status: :internal_server_error
  end

  private

  def load_sidebar
    @previous_searches = Search.recent.limit(50)
  end
end
