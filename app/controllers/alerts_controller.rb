class AlertsController < ApplicationController
  # Contract: the alert history, newest first, with the product each alert
  # belongs to. Viewing the list marks the displayed alerts read, so the
  # unread badge is already cleared in this response. There is no failure
  # path: an empty history renders the empty state.
  def index
    Alert.mark_viewed!(Alert.unread.pluck(:id))
    @alerts = Alert.ordered.includes(:product)
  end
end
