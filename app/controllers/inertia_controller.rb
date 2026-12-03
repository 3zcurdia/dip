class InertiaController < ApplicationController
  # Share data with all Inertia responses
  # see https://inertia-rails.dev/guide/shared-data

  # The unread badge every page shows. It is a lambda so the count is taken
  # when the response is rendered: on the alerts page the displayed alerts
  # have already been marked read by then, so that response carries zero.
  inertia_share unread_alerts_count: -> { Alert.unread.count }
end
