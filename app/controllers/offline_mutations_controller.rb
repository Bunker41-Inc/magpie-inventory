# Changes made in the web app with no connection (moves, waste, use, stock updates; ADR-049), sent when it's back:
# the same operations, outcomes and replays as the native apps' queue (Sync::Mutations), signed in with the session
# instead of a device token. Read by lib/offline_changes.js.
class OfflineMutationsController < ApplicationController
  def create
    results = Sync::Mutations.call(organization: current_organization, membership: current_membership, api_token: nil,
                                   mutations: params.require(:mutations), sent_at: params[:sent_at])
    render json: { results: }
  end
end
