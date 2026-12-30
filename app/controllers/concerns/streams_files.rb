# Sends stored files without holding them in memory (ActiveStorage::Streaming), to people who are signed in.
#
# Rails runs every action of a streaming controller in a second thread. Devise answers "sign in first" with a throw,
# and a throw can't leave the thread it's in, so a signed-out request got an error page instead of the sign-in page.
# Signing in is checked here first, in the request's own thread; ApplicationController's check then finds it done.
module StreamsFiles
  extend ActiveSupport::Concern
  include ActiveStorage::Streaming

  def process(...)
    authenticate_user!
    super
  end
end
