require "digest"
require "base64"

class UsersController < ApplicationController
  before_action :authenticate_user!, only: :salesforce_connect
  
  def show
    @user = User.find(params[:id])

    @inventories = @user.inventories
                        .public_inventories
                        .order(created_at: :desc)
  end

 
  def salesforce_connect
    @user = User.find(params[:id])

    unless current_user == @user || current_user.admin?
      redirect_to user_path(@user), alert: "You are not authorized."
      return
    end

    state = SecureRandom.hex(32)

    # Generate PKCE verifier and challenge
    code_verifier = SecureRandom.urlsafe_base64(64, false)

    code_challenge = Base64.urlsafe_encode64(
      Digest::SHA256.digest(code_verifier),
      padding: false
    )

    session[:salesforce_oauth_state] = state
    session[:salesforce_user_id] = @user.id
    session[:salesforce_initiator_id] = current_user.id
    session[:salesforce_code_verifier] = code_verifier

    auth_url = URI("https://login.salesforce.com/services/oauth2/authorize")

    auth_url.query = URI.encode_www_form(
      response_type: "code",
      client_id: ENV.fetch("SALESFORCE_CLIENT_ID"),
      redirect_uri: ENV.fetch("SALESFORCE_REDIRECT_URI"),
      state: state,
      code_challenge: code_challenge,
      code_challenge_method: "S256"
    )

    redirect_to auth_url.to_s, allow_other_host: true
  end
end