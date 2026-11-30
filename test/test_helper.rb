ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
Dir[Rails.root.join("test/support/**/*.rb")].each { |f| require f }

module ActiveSupport
  class TestCase
    parallelize(workers: :number_of_processors)

    include TestData
    include ActiveJob::TestHelper
    include ActionMailer::TestHelper

    setup do
      Rails.cache.clear
      Current.reset
    end
  end
end

module ActionDispatch
  class IntegrationTest
    include Devise::Test::IntegrationHelpers

    # Devise's helper logs in on the *next* request; if that request raises
    # (e.g. an expected 404) the session cookie is never written. Complete a
    # harmless request first, mirroring a real sign-in round trip.
    def sign_in(user, scope: :user)
      super
      get "/help"
    end
  end
end
