class AlertsController < InertiaController
  # Contract: the alert history, newest first, with the product each alert
  # belongs to. Viewing the list marks the displayed alerts read, so the
  # unread badge is already cleared in this response and no client call is
  # needed to dismiss it. There is no failure path: an empty history renders
  # the empty state.
  def index
    Alert.mark_viewed!(Alert.unread.pluck(:id))

    render inertia: "alerts/index", props: {
      alerts: Alert.ordered.includes(:product).map do |alert|
        {
          id: alert.id,
          price_cents: alert.price_cents,
          currency: alert.currency,
          target_cents: alert.target_cents,
          read_at: alert.read_at,
          created_at: alert.created_at,
          product: {
            id: alert.product.id,
            title: alert.product.title,
            image_url: alert.product.image_url,
            source_url: alert.product.source_url
          }
        }
      end
    }
  end
end
