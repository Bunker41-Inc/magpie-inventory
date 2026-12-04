# What's waiting on this device to be sent, and what the server couldn't apply (ADR-049). Nothing personal is in
# the page: offline_view_controller.js draws the list from the device, online or not, so it's kept for offline use.
class OfflineChangesController < ApplicationController
  def show
    offline_screen!("changes")
  end
end
