module Trainer
  # Availability forms (DESIGN.md 6.2). Rules live in Availability::Create/Update/Remove.
  class AvailabilityRangesController < BaseController
    include ScalarParams

    def new
      authorize AvailabilityRange, :create?
      @date = TimeInput.date_or_nil(scalar_param(:date)) || Time.zone.today
      @values = { date: @date.iso8601, start_time: nil, end_time: nil }
    end

    def create
      authorize AvailabilityRange, :create?
      result = Availability::Create.call(actor: current_user, date: scalar_param(:date),
        start_time: scalar_param(:start_time), end_time: scalar_param(:end_time))
      if result.success?
        redirect_to calendar_path_for(result.record), status: :see_other, notice: t("flash.availability_created")
      else
        @date = TimeInput.date_or_nil(scalar_param(:date)) || Time.zone.today
        @values = { date: scalar_param(:date), start_time: scalar_param(:start_time), end_time: scalar_param(:end_time) }
        @errors = result.errors
        render :new, status: :unprocessable_entity
      end
    end

    def edit
      load_range(:update?)
    end

    def update
      load_range(:update?)
      result = Availability::Update.call(actor: current_user, range: @range,
        start_time: scalar_param(:start_time), end_time: scalar_param(:end_time))
      if result.success?
        redirect_to calendar_path_for(@range), status: :see_other, notice: t("flash.availability_updated")
      else
        render_edit_failure(result, update: true)
      end
    end

    def destroy
      load_range(:destroy?)
      result = Availability::Remove.call(actor: current_user, range: @range)
      if result.success?
        redirect_to calendar_path_for(@range), status: :see_other, notice: t("flash.availability_removed")
      else
        render_edit_failure(result)
      end
    end

    private

    def load_range(action)
      @range = policy_scope(AvailabilityRange).find(params[:id])
      authorize @range, action
    end

    def calendar_path_for(range)
      trainer_calendar_path(date: TimeInput.local_date(range.starts_at).iso8601)
    end

    # Shows the edit page again with errors and, for a block, the affected bookings.
    def render_edit_failure(result, update: false)
      @range = result.record || @range
      @errors = result.errors
      @error_form = update ? :update : nil
      @affected_bookings = result.affected_bookings
      @values = update ? { start_time: scalar_param(:start_time), end_time: scalar_param(:end_time) } : {}
      render :edit, status: :unprocessable_entity
    end
  end
end
