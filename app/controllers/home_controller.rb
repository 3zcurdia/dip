class HomeController < InertiaController
  def index
    render inertia: {
      app_name: "Dip",
      rails_version: Rails.version
    }
  end
end
