
Rails.application.routes.draw do
  resource :preferences, only: [:update]
  #get "dashboard/index"
  #get "home/index"

  devise_for :users

  get "/dropbox/callback", to: "dropbox#callback"

  resources :support_tickets, only: %i[new create]

  resources :users, only: :show do
    get :salesforce_connect, on: :member
  end

  get "salesforce/callback", to: "salesforce#callback", as: :salesforce_callback

  get "users/:id/salesforce/new",
    to: "salesforce#new",
    as: :new_user_salesforce

  post "users/:id/salesforce",
     to: "salesforce#create",
     as: :user_salesforce

  root "home#index"

  resources :inventories do
    member do
      get :custom_id_format
      patch :update_custom_id_format
      get :access
      get :user_search
      post :generate_odoo_api_token
    end
    collection do
      delete :bulk_destroy
    end

    resources :discussion_posts, only: %i[index create]

    resources :custom_fields, only: %i[create edit update destroy] do
      collection do
        post :manage
        patch :reorder
      end
    end
     resources :items, only: %i[index show new create edit update destroy] do
      collection do
        delete :bulk_destroy
        post :manage
      end
    end
    resources :inventory_accesses, only: %i[create destroy] do
      collection do
        delete :bulk_destroy
      end
    end
  end
  namespace :admin do
    resources :users, only: [:index] do
      collection do
        post :manage
      end
    end
  end
  get "dashboard", to: "dashboard#index"
  get "up" => "rails/health#show", as: :rails_health_check

    namespace :api do
    namespace :v1 do
      resources :inventories, only: [] do
        member do
          get :aggregates
        end
      end
    end
  end
end
