# Action Mailer logs the full message (including reset and invitation links with raw
# tokens) at debug level. Keep the delivery line but never the body, in all
# environments (DESIGN.md 5.7, R6).
ActiveSupport.on_load(:action_mailer) do
  ActionMailer::LogSubscriber.prepend(Module.new do
    def deliver(event)
      info do
        if (exception = event.payload[:exception_object])
          "Failed delivery of mail #{event.payload[:message_id]} error_class=#{exception.class}"
        elsif event.payload[:perform_deliveries]
          "Delivered mail #{event.payload[:message_id]} (#{event.duration.round(1)}ms)"
        else
          "Skipped delivery of mail #{event.payload[:message_id]} as `perform_deliveries` is false"
        end
      end
    end
  end)
end
