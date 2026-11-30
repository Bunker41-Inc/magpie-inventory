module Settings
  class BaseController < ApplicationController
    layout "settings"

    private

    def require_settings! = authorize!("settings.manage")
  end
end
