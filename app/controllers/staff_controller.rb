# Base for Magpie staff pages that aren't about one organization, such as the
# error reports (solid_errors, ADR-037). Staff with two-factor sign-in only,
# like support access (Support.eligible?); everyone else gets a 404.
class StaffController < ApplicationController
  before_action -> { raise ActiveRecord::RecordNotFound unless Support.eligible?(current_user) }
end
