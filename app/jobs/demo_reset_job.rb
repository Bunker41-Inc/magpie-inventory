# Rebuilds the demo every night: the whole demo site (ADR-035), or the demo account on the real site (ADR-046).
# Does nothing anywhere else.
class DemoResetJob < ApplicationJob
  queue_as :default

  def perform
    if Demo.enabled?
      Demo::Reset.call
    elsif Demo::Account.enabled?
      Demo::Account.reset!
    end
  end
end
