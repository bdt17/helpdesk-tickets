ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "capybara/rails"
require "selenium/webdriver"
require "minitest/mock" # minitest 6 split Object#stub/Minitest::Mock out — used to stub the Stripe SDK in tests

# Most of the suite covers the paid-plan code paths, so tests run with
# billing on; BillingSwitchTest covers the default (off).
ENV["BILLING_ENABLED"] = "true"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    def with_billing_disabled
      ENV["BILLING_ENABLED"] = "false"
      yield
    ensure
      ENV["BILLING_ENABLED"] = "true"
    end
  end
end

class ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
end
