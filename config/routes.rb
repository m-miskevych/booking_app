Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Registration is not a Devise module; invitation routes are added in step 4
  # (DESIGN.md 6.2): Devise Invitable's create/new/destroy routes are never exposed.
  devise_for :users,
    skip: [ :registrations, :invitations ],
    controllers: { sessions: "users/sessions", passwords: "users/passwords" }

  resources :trainers, only: [ :new, :create ], controller: "trainer_registrations"

  namespace :trainer do
    resource :calendar, only: :show
  end

  namespace :client do
    resource :calendar, only: :show
  end

  # Logged in: role calendar; otherwise login.
  root "home#show"
end
