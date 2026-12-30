Rails.application.routes.draw do
  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  root "products#index"

  resources :products, only: [ :index, :show, :new, :create, :edit, :update, :destroy ] do
    member do
      patch :pause
      patch :resume
    end
  end
  resource :imports, only: [ :new, :create ]
  resources :alerts, only: [ :index ]
  post "/mcp" => "mcp#create"
  get "/mcp" => "mcp#method_not_allowed"
  delete "/mcp" => "mcp#method_not_allowed"

  namespace :admin do
    mount SolidErrors::Engine, at: "/solid_errors"
  end
end
