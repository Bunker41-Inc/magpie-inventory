# Every hour, so each check-in goes at 10 in the morning where its reader is (ADR-098).
class CheckInsJob < ApplicationJob
  queue_as :default

  def perform = CheckIns::Delivery.run
end
