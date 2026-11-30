# Each form that changes stock renders a fresh idempotency key in a hidden
# field. Double-clicks, browser retries and offline replays reuse the key, and
# the ledger applies the operation once.
module Idempotency
  extend ActiveSupport::Concern

  included do
    helper_method :new_idempotency_key
  end

  private

  def new_idempotency_key = SecureRandom.uuid

  # Prefixed with the user id so one user can't replay (or probe) another's key.
  def idempotency_key_param(scope)
    raw = params[:idempotency_key].presence || request.headers["Idempotency-Key"].presence
    raise ActionController::ParameterMissing, :idempotency_key unless raw
    raise ActionController::BadRequest, "Invalid idempotency key" if raw.length > 100
    "#{scope}:u#{current_user.id}:#{raw}"
  end
end
