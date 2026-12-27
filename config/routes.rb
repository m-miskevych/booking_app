Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Registration is not a Devise module. Devise Invitable's new/create/destroy
  # routes are never exposed; only the two acceptance routes exist (DESIGN.md 6.2).
  devise_for :users,
    skip: [ :registrations, :invitations ],
    controllers: { sessions: "users/sessions", passwords: "users/passwords" }

  devise_scope :user do
    get "users/invitation/accept", to: "users/invitations#edit", as: :accept_user_invitation
    put "users/invitation", to: "users/invitations#update", as: :user_invitation
  end

  resources :trainers, only: [ :new, :create ], controller: "trainer_registrations"

  namespace :trainer do
    resource :calendar, only: :show
    resources :availability_ranges, only: [ :new, :create, :edit, :update, :destroy ] do
      resources :removals, only: :create, controller: "availability_removals"
    end
    resources :bookings, only: [ :new, :create, :show ] do
      resource :late_cancellation, only: :destroy
    end
    resources :cancellations, only: :index
    resources :clients, only: [ :index, :new, :create, :show, :edit, :update ] do
      resource :invitation, only: :create, controller: "client_invitations"
      resource :activation, only: :update, controller: "client_activations"
    end
  end

  namespace :client do
    resource :calendar, only: :show
    resources :bookings, only: [ :new, :create, :show ]
    resource :profile, only: :show
  end

  # Cancelling is shared by both roles; the booking comes from the actor's policy scope (6.2).
  patch "bookings/:id/cancellation", to: "booking_cancellations#update", as: :booking_cancellation

  # Logged in: role calendar; otherwise login.
  root "home#show"
end
