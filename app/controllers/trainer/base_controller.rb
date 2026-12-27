module Trainer
  # Role area /trainer: authentication first, then the role check (403) (DESIGN.md 6.1).
  class BaseController < ApplicationController
    before_action :authenticate_user!
    before_action -> { authorize :trainer_area, :access? }
  end
end
