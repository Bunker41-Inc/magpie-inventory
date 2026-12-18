Rails.application.routes.draw do
  # Mounted explicitly (config.action_cable.mount_path = nil): routes are loaded
  # at boot (see load_routes_at_boot.rb), before Action Cable's automatic mount.
  mount ActionCable.server => "/cable"

  devise_for :users, controllers: {
    sessions: "users/sessions",
    registrations: "users/registrations",
    passwords: "users/passwords",
    confirmations: "users/confirmations",
    unlocks: "users/unlocks"
  }

  get "up" => "rails/health#show", as: :rails_health_check
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Inside a tenant (/o/<slug>/) the root is that organization's dashboard.
  constraints(TenantPath::Required) { root "dashboards#show", as: :dashboard }
  root "home#show"
  # The public site (ADR-036): a page for each kind of business, and a sitemap. Only magpieinventory.com has it
  # (PUBLIC_SITE=1, PublicSite); elsewhere these aren't found.
  constraints(->(_) { PublicSite.enabled? }) do
    get "for/:industry" => "home#industry", as: :industry_page, constraints: { industry: Regexp.union(Marketing::INDUSTRIES.map(&:slug)) }
    get "features" => "home#features", as: :features
    get "compare" => "home#compare", as: :compare
    get ":competitor" => "home#alternative", as: :alternative, constraints: { competitor: Regexp.union(Marketing::COMPETITORS.map(&:slug)) }
    # The job and the country people search for (Marketing::COUNT_APP, ADR-092).
    get "inventory-count-app" => "home#count_app", as: :count_app
    get "inventory-software/canada" => "home#canada", as: :canada_page
    # A page for each city people search with (Marketing::CITIES, ADR-089).
    get "inventory-software/:city" => "home#city", as: :city_page, constraints: { city: Regexp.union(Marketing::CITIES.map(&:slug)) }
    # Inventory guides for anyone, whatever they use (ADR-085).
    get "learn" => "learn#index", as: :learn
    get "learn/:slug" => "learn#show", as: :learn_article
    get "open-source" => "home#open_source", as: :open_source
    get "open-source-inventory-software" => "home#open_source_compared", as: :open_source_compared
    # The founding sponsorship program and its inquiry form (ADR-097).
    get "sponsors" => "sponsors#show", as: :sponsors
    post "sponsors" => "sponsors#create"
    get "sponsors/thanks" => "sponsors#thanks", as: :sponsors_thanks
    get "sitemap.xml" => "home#sitemap", as: :sitemap, defaults: { format: :xml }
    # What the product is and where everything is, for AI assistants (llmstxt.org, ADR-084).
    get "llms.txt" => "home#llms", as: :llms, defaults: { format: :text }
    get "llms-full.txt" => "home#llms_full", as: :llms_full, defaults: { format: :text }
  end
  # The free beta (ADR-037); only exists with BETA=1.
  constraints(->(_) { Beta.enabled? }) { get "beta" => "home#beta", as: :beta }
  get "robots.txt" => "home#robots", defaults: { format: :text }
  # The link-preview pictures' page, for script/share_cards.rb (ADR-084).
  get "share-cards/:key" => "share_cards#show", as: :share_card if Rails.env.local?
  get "users/two_factor" => "users/two_factor#show", as: :users_two_factor
  post "users/two_factor" => "users/two_factor#create"
  resource :two_factor_settings, only: %i[new create destroy], path: "account/two_factor"
  get "offline" => "home#offline", as: :offline
  # Entry points for native tabs: open a screen in the last-used organization.
  # The demo site's one-tap sign-in (ADR-035); only exists with DEMO_SITE=1.
  constraints(->(_) { Demo.enabled? }) { post "demo/sign_in/:business/:login" => "demo_sessions#create", as: :demo_sign_in }
  get "go/:destination" => "home#go", as: :go, constraints: { destination: /home|items|counts|locations|scan|activity|search|more|waste|deliveries|use|restock/ }

  # Account-level (not tenant-scoped)
  resource :account, only: %i[show update destroy] do
    get :security
    patch :password, action: :update_password
    patch :preferences
    resource :photo, only: %i[update destroy], controller: "account_photos"
  end
  # Files are checked against the organization in the path; outside one, only
  # your own profile photo is served (AttachmentsController).
  resources :files, only: :show, param: :signed_id, controller: "attachments"
  # Signed-in devices (named "devices" so Devise's session_path helper isn't shadowed).
  resources :devices, only: :destroy, controller: "user_sessions" do
    delete :others, on: :collection, action: :destroy_others
  end
  resources :organizations, only: %i[index new create]
  # "Send feedback" (ADR-037); inside an organization it says which one.
  resource :feedback, only: %i[new create]
  get "invitations/:token" => "invitation_acceptances#show", as: :invitation_acceptance
  post "invitations/:token" => "invitation_acceptances#create"
  # Joining with an invite link someone shared (ADR-077).
  get "join/:token" => "invite_link_joins#show", as: :join
  post "join/:token" => "invite_link_joins#create"
  # Turning getting-started emails off from the link in one (ADR-098).
  get "emails/getting-started/:token" => "check_in_emails#show", as: :check_in_emails
  post "emails/getting-started/:token" => "check_in_emails#update"

  # Short scan URLs printed in QR labels: /s/<code>. Resolved only within orgs
  # the signed-in user belongs to.
  get "s/:code" => "label_links#show", as: :label_link

  get ".well-known/apple-app-site-association" => "app_associations#apple", defaults: { format: :json }
  get ".well-known/assetlinks.json" => "app_associations#android", defaults: { format: :json }

  post "webhooks/stripe" => "webhooks/stripe#create"

  # Hotwire Native path configuration
  get "configurations/:platform_v1" => "native_configurations#show", as: :native_configuration,
      constraints: { platform_v1: /(ios|android)_v1(\.json)?/ }, defaults: { format: :json }

  # JSON API (token auth). Tenant comes from the token, not the URL.
  namespace :api do
    namespace :v1 do
      resource :me, only: :show, controller: "me"
      get "summary" => "summary#show" # the iPhone app's widgets (ADR-059)
      resources :items, only: %i[index show create update] do
        put "minimums/:location_id" => "reorder_levels#upsert", as: :minimum
        delete "minimums/:location_id" => "reorder_levels#destroy"
      end
      resources :locations, only: :index
      resources :stock_levels, only: :index
      post "adjustments" => "stock_operations#adjust"
      post "transfers" => "stock_operations#transfer"
      post "scans" => "scans#create"
      resources :stock_counts, only: %i[index show] do
        post :entries, on: :member
      end
      get "sync/snapshot" => "sync#snapshot"
      get "sync/changes" => "sync#changes"
      post "sync/mutations" => "sync#mutations"
    end
  end

  # Help center (public)
  get "help" => "help#index", as: :help
  get "help/:slug" => "help#show", as: :help_article
  get "releases" => "releases#index", as: :releases # What's new (Changelog)
  constraints(->(_) { Legal.pages? }) { get "legal/:page" => "legal#show", as: :legal, constraints: { page: /terms|privacy/ } }
  get "docs/api" => "api_docs#show", as: :api_docs
  get "docs/api/openapi.:format" => "api_docs#openapi", as: :api_openapi, constraints: { format: /yaml|json/ }

  # Magpie staff: organizations that have granted support access (ADR-029).
  get "support" => "support_sessions#index", as: :support_sessions
  post "support/sessions" => "support_sessions#create", as: :start_support_session
  delete "support/sessions/:id" => "support_sessions#destroy", as: :end_support_session
  # Error reports (solid_errors, ADR-037): staff with two-factor sign-in only (StaffController).
  mount SolidErrors::Engine, at: "/support/errors"

  # Everything below only exists inside a tenant (/o/<slug>/...). See
  # TenantPath: the prefix lives in SCRIPT_NAME, so helpers include it.
  constraints TenantPath::Required do
    get "search" => "searches#show", as: :search
    get "more" => "more#show", as: :more
    # Skipping a step of Home's setup checklist (Dashboard::SetupSteps).
    post "setup_steps/:step/skip" => "setup_steps#skip", as: :skip_setup_step, constraints: { step: /places|items|invite|labels/ }

    # Minimums suggested by how fast things are used (ADR-078): checked, changed and set at once, and put back.
    resources :minimum_suggestions, only: %i[index create], path: "suggested_minimums" do
      post :put_back, on: :collection
    end

    resources :items do
      member do
        post :duplicate
        patch :archive
        patch :restore
        post :favorite
        delete :favorite, action: :unfavorite
        get :history
      end
      collection do
        get :archived
        get :duplicates
        patch :bulk
      end
      resources :barcodes, only: %i[create destroy], controller: "item_barcodes"
      resources :serials, only: %i[index new create edit update], controller: "item_units"
      resources :lots, only: %i[index new create edit update]
      resources :photos, only: %i[create destroy], controller: "item_photos"
      resources :minimums, only: %i[create update destroy], controller: "reorder_levels"
      resources :packs, only: %i[create update destroy], controller: "item_packs"
    end

    resources :locations do
      member do
        patch :archive
        patch :restore
      end
    end
    resources :categories, except: :index

    resources :adjustments, only: %i[new create]
    resources :adjustment_requests, only: %i[index show] do
      post :approve_selected, on: :collection
      member do
        post :approve
        post :reject
        post :cancel
      end
    end
    resources :transfers, only: %i[new create]
    # Crew screens (ADR-033): what was thrown out, and deliveries to check in.
    resource :waste, only: %i[show create], controller: "waste"
    resource :deliveries, only: :show
    # ADR-034: stock used on a job (with a job reference, ADR-064) or for a service (one item or a kit), and topping up a van.
    resource :usage, only: %i[show create], controller: "usage", path: "use"
    resources :kits, except: :show
    # "Make a kit?" said no to (ADR-080).
    resources :kit_suggestion_dismissals, only: :create, path: "kits/suggestions/dismissed"
    resources :item_groups, only: %i[new create show edit update], path: "products" do
      member do
        patch :stock
        post :values
      end
    end
    resource :restock, only: %i[show create], controller: "restock"
    # What's low, to buy at the shop, for businesses without purchase orders (ADR-080).
    resource :shopping_list, only: %i[show create], path: "shopping-list"
    post "transfers/suggested" => "suggested_transfers#create", as: :suggested_transfers
    get "sites" => "sites#index", as: :sites
    resources :stock_transactions, only: %i[index show], path: "activity" do
      post :reverse, on: :member
    end
    # Undo in the toast after a stock change (ADR-076).
    resource :undo, only: :create

    resource :scan, only: %i[show create]
    resource :labels, only: %i[new create]

    resources :people
    resources :checkouts, only: %i[index new create show] do
      resources :returns, only: %i[new create], controller: "checkout_returns"
    end
    get "purchase_orders/reorder" => "reorder_suggestions#index", as: :reorder_suggestions
    post "purchase_orders/reorder" => "reorder_suggestions#create"
    resources :purchase_orders do
      member do
        post :submit
        post :approve
        post :reject
        post :mark_ordered
        post :email
        patch :notes
        post :close
        post :cancel
        get :pdf
      end
      resources :receipts, only: %i[new create], controller: "purchase_order_receipts"
      # Moving what came in to its usual places (Purchasing::PutAway).
      resource :put_away, only: :create
    end
    resources :reports, only: %i[index show]
    resources :saved_reports, only: %i[create destroy]
    resources :exports, only: %i[index create show]
    get "imports/template" => "imports#template", as: :import_template
    resources :imports, only: %i[index new create show update] do
      member do
        post :start
        get :errors
      end
    end
    resource :notification_settings, only: %i[show update]
    resources :notifications, only: %i[index update] do
      post :read_all, on: :collection
    end
    resources :alerts, only: [] do
      patch :dismiss, on: :member
      patch :dismiss_all, on: :collection
      post :order, on: :collection
    end

    resources :count_templates, path: "counts/schedules", except: :show do
      post :often_off, on: :collection
    end
    resources :stock_counts, path: "counts" do
      member do
        post :start
        post :submit
        get :finished
        post :void
        get :review
        post :complete
        get :report
        get :snapshot
      end
      resources :entries, only: :create, controller: "stock_count_entries"
      resource :order, only: %i[show create], controller: "stock_count_orders"
      resources :lines, only: [], controller: "stock_count_lines" do
        post :recount, on: :collection
        post :resolve_all, on: :collection
        patch :resolve, on: :member
      end
      resource :found_codes, only: :show, controller: "stock_count_found_codes" do
        post :create_item
        post :link
        post :dismiss
      end
    end


    post "native/device_token" => "native_devices#create", as: :native_device_token
    # What a device keeps to work with no connection (ADR-048, lib/offline_store.js).
    get "offline/catalog" => "offline_catalogs#show", as: :offline_catalog, defaults: { format: :json }
    # Changes made with no connection, sent when it's back (ADR-049, lib/offline_changes.js).
    post "offline/mutations" => "offline_mutations#create", as: :offline_mutations, defaults: { format: :json }
    # What's waiting on this device to be sent, and what couldn't be (drawn on the device).
    get "offline/changes" => "offline_changes#show", as: :offline_changes

    namespace :settings do
      root "organizations#show"
      resource :organization, only: %i[show update]
      resource :logo, only: %i[update destroy]
      resources :members, only: %i[index edit update destroy]
      resources :invitations, only: %i[new create destroy]
      resources :invite_links, only: %i[create destroy] # ADR-077
      resources :roles
      resources :custom_fields, except: :show do
        patch :restore, on: :member
      end
      resources :units, except: :show
      resources :tags, only: %i[index update destroy]
      resources :vendors do
        patch :restore, on: :member
        patch :lead_time, on: :member # the learned lead time, in one tap (ADR-078)
      end
      resource :billing, only: :show, controller: "billing" do
        post :checkout
        post :portal
      end
      resource :developers, only: :show
      post "developers/tokens" => "developers#create_token", as: :developer_tokens
      delete "developers/tokens/:id" => "developers#revoke_token", as: :developer_token
      post "developers/webhooks" => "developers#create_endpoint", as: :developer_webhooks
      delete "developers/webhooks/:id" => "developers#destroy_endpoint", as: :developer_webhook
      resource :support_access, only: %i[show create destroy], controller: "support_access"
      # Security & audit (ADR-069): reports until then.
      get "audit_log" => "audit#log", as: :audit_log
      get "user_activity" => "audit#activity", as: :user_activity
      post "ownership/transfer" => "ownership#transfer", as: :transfer_ownership
      post "ownership/delete" => "ownership#schedule_deletion", as: :schedule_deletion
      delete "ownership/delete" => "ownership#cancel_deletion", as: :cancel_deletion
    end
  end
end
