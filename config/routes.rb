Rails.application.routes.draw do
  devise_for :users, skip: [ :registrations ], controllers: { sessions: "sessions", passwords: "passwords" }
  # Routed through RegistrationsController, which hardcodes new accounts to
  # the client role. Sign-up and account-edit share the "/signup" path
  # (POST vs PATCH) so both resolve to Devise's single `user_registration`
  # route name, the same way Devise's own default routes put create and
  # update on one path distinguished only by HTTP verb. No self-service
  # destroy yet - deferred until account deletion has a real answer for an
  # active Stripe subscription.
  devise_scope :user do
    get "signup", to: "registrations#new", as: :new_user_registration
    post "signup", to: "registrations#create", as: :user_registration
    patch "signup", to: "registrations#update"
    get "account", to: "registrations#edit", as: :edit_user_registration
  end

  get "two_factor/verify", to: "two_factor_sessions#new", as: :new_two_factor_session
  post "two_factor/verify", to: "two_factor_sessions#create", as: :two_factor_session
  resource :two_factor_setup, only: [ :show, :create ], path: "account/two_factor"
  post "account/two_factor/backup_codes", to: "two_factor_setups#backup_codes", as: :two_factor_backup_codes

  root "home#index"
  get "/health", to: ->(_env) { [ 200, { "Content-Type" => "text/plain" }, [ "OK" ] ] }
  get "/health/status", to: "health#status", as: :health_status
  get "/home", to: "home#index", as: :home_index
  get "/services", to: "services#index", as: :services
  get "/services/:slug", to: "services#show", as: :service
  get "/sitemap.xml", to: "sitemaps#show", defaults: { format: :xml }, as: :sitemap
  # Before `resources :articles` so "suggest" isn't read as an article id.
  # POST so ticket text stays out of URLs and access logs.
  post "/help/suggest", to: "articles#suggest", as: :suggest_articles
  resources :articles, path: "help"
  get "/dashboard", to: "dashboard#index", as: :dashboard

  resources :tickets do
    patch :bulk_update, on: :collection
    resources :comments, only: [ :create ]
    resources :time_entries, only: [ :create, :destroy ]
    resources :attachments, only: [ :show ], controller: "ticket_attachments"
    patch "satisfaction", to: "tickets#rate", as: :satisfaction
    post "quote_request", to: "quote_requests#create", as: :quote_request
    delete "quote_request", to: "quote_requests#destroy"
  end
  get "/reports/billable", to: "billable_time#index", as: :billable_time
  resources :leads, only: [ :index, :create, :update ] do
    patch :bulk_update, on: :collection
  end
  resources :clients, only: [ :index, :show, :update ]
  resources :recurring_tickets, path: "repeating-tickets", except: [ :show, :new ]
  resources :saved_replies, path: "saved-replies", except: [ :show, :new ]
  resources :announcements, only: [ :index, :create, :update, :destroy ]
  get "/agents", to: "agents#index", as: :agents
  namespace :admin do
    resources :users, only: [ :index, :create, :update, :destroy ]
  end
  get "/reports", to: "reports#index", as: :reports_index
  post "/reports/backups", to: "backups#create", as: :backups
  post "/reports/test_email", to: "test_emails#create", as: :test_email

  get "/billing", to: "billing#show", as: :billing
  post "/billing/checkout/:plan", to: "billing#checkout", as: :billing_checkout
  get "/billing/success", to: "billing#success", as: :billing_success
  post "/billing/portal", to: "billing#portal", as: :billing_portal
  post "/billing/extra_tickets", to: "billing#extra_tickets", as: :billing_extra_tickets
  get "/billing/cancel", to: "cancellations#new", as: :billing_cancel
  post "/billing/cancel", to: "cancellations#create"
  post "/billing/retention_offer", to: "cancellations#accept_offer", as: :billing_retention_offer
  post "/billing/resume", to: "cancellations#resume", as: :billing_resume

  get "/team", to: "team#index", as: :team
  post "/team", to: "team#create", as: :team_invite
  delete "/team/:id", to: "team#destroy", as: :team_member

  namespace :api do
    get "ai/status", to: "ai#status", as: :ai_status
  end

  namespace :webhooks do
    post "stripe", to: "stripe#create"
    post "resend", to: "resend#create"
  end
end
