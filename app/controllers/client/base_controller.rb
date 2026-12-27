module Client
  # Role area /client: authentication first, then the role check (403) (DESIGN.md 6.1).
  class BaseController < ApplicationController
    before_action :authenticate_user!
    before_action -> { authorize :client_area, :access? }
  end
end
