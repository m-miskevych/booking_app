module Trainer
  # POST /trainer/availability_ranges/:availability_range_id/removals: removes part of a range.
  class AvailabilityRemovalsController < BaseController
    include ScalarParams

    def create
      range = policy_scope(AvailabilityRange).find(params[:availability_range_id])
      authorize range, :update?
      result = Availability::Remove.call(actor: current_user, range: range,
        start_time: scalar_param(:start_time).to_s, end_time: scalar_param(:end_time).to_s)
      if result.success?
        redirect_to trainer_calendar_path(date: TimeInput.local_date(range.starts_at).iso8601),
          status: :see_other, notice: t("flash.availability_removed")
      else
        @range = result.record || range
        @errors = result.errors
        @error_form = :removal
        @affected_bookings = result.affected_bookings
        @removal_values = { start_time: scalar_param(:start_time), end_time: scalar_param(:end_time) }
        @values = {}
        render "trainer/availability_ranges/edit", status: :unprocessable_entity
      end
    end
  end
end
