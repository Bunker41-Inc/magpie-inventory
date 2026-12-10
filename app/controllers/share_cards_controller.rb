# The pictures a link to a public page shows in a chat, a post or an email (ADR-084), drawn as a page at
# 1200 × 630 with the app's own styles and screenshots for script/share_cards.rb to capture. Development and test only.
class ShareCardsController < ActionController::Base
  layout false

  def show
    @card = Marketing.share_card(params[:key]) or raise ActionController::RoutingError, "No share card #{params[:key]}"
  end
end
