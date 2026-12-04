class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  helper_method :unread_alerts_count

  private

  # The unread badge every page shows in the header. The layout calls this
  # after the action has run, so on the alerts page (which marks the
  # displayed alerts read) the badge is already cleared.
  def unread_alerts_count
    @unread_alerts_count ||= Alert.unread.count
  end
end
