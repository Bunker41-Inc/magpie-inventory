# Rebuilds the demo site every night (ADR-035). Does nothing anywhere else.
class DemoResetJob < ApplicationJob
  queue_as :default

  def perform
    return unless Demo.enabled?
    Demo::Reset.call
  end
end
