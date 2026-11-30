module Authorization
  # Raised whenever an actor lacks a permission. Rendered as 403 for HTML and
  # JSON, and never reveals whether the target record exists.
  class NotAuthorized < StandardError
    def initialize(message = "You don't have permission to do that")
      super
    end
  end
end
