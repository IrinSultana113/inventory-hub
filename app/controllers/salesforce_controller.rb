
require "net/http"
require "json"
require "uri"

class SalesforceController < ApplicationController

  before_action :set_authorized_user, only: %i[new create]

  def new
    unless @user.salesforce_connected_at.present? &&
         @user.salesforce_access_token.present?
      redirect_to salesforce_connect_user_path(@user),
                alert: "Please connect Salesforce first."
      return
    end

    @account = {}
    @contact = {}
  end


  def create
    unless @user.salesforce_access_token.present? &&
         @user.salesforce_instance_url.present?
      redirect_to user_path(@user),
                alert: "Please connect Salesforce first."
      return
    end

    account_data = {
      Name: params[:account_name],
      Phone: params[:phone],
      Website: params[:website]
    }.compact

    account_response = salesforce_request(
      "sobjects/Account",
      account_data
    )

    Rails.logger.error("Salesforce Account Error: HTTP #{account_response.code} - #{account_response.body}")

    unless account_response.is_a?(Net::HTTPSuccess)
      redirect_to new_user_salesforce_path(@user),
                alert: "Could not create Salesforce Account."
      return
    end

    account_id = JSON.parse(account_response.body)["id"]

    contact_data = {
      FirstName: params[:contact_first_name],
      LastName: params[:contact_last_name],
      Email: params[:contact_email],
      Title: params[:contact_title],
      AccountId: account_id
    }.compact

    contact_response = salesforce_request(
      "sobjects/Contact",
      contact_data
    )

    unless contact_response.is_a?(Net::HTTPSuccess)
      redirect_to new_user_salesforce_path(@user),
                alert: "Account created, but Contact creation failed."
      return
    end

    redirect_to user_path(@user),
              notice: "Account and linked Contact created successfully in Salesforce!"
  rescue JSON::ParserError, Net::OpenTimeout, Net::ReadTimeout, SocketError
    redirect_to new_user_salesforce_path(@user),
              alert: "Salesforce API request failed. Please try again."
  end

  
  def callback
    if params[:error].present?
      clear_salesforce_session
      redirect_to root_path, alert: "Salesforce authorization was denied."
      return
    end

    expected_state = session[:salesforce_oauth_state]
    received_state = params[:state]

    unless expected_state.present? &&
         received_state.present? &&
         expected_state.bytesize == received_state.bytesize &&
         ActiveSupport::SecurityUtils.secure_compare(expected_state, received_state)
      clear_salesforce_session
      redirect_to root_path, alert: "Invalid Salesforce authorization request."
      return
    end

    user = User.find_by(id: session[:salesforce_user_id])
    code_verifier = session[:salesforce_code_verifier]
    code = params[:code]

    clear_salesforce_session

    unless user && code.present? && code_verifier.present?
      redirect_to root_path, alert: "Salesforce connection failed."
      return
    end

    uri = URI("https://login.salesforce.com/services/oauth2/token")

    response = Net::HTTP.post_form(uri, {
      grant_type: "authorization_code",
      code: code,
      client_id: ENV.fetch("SALESFORCE_CLIENT_ID"),
      client_secret: ENV.fetch("SALESFORCE_CLIENT_SECRET"),
      redirect_uri: ENV.fetch("SALESFORCE_REDIRECT_URI"),
      code_verifier: code_verifier
    })

    token_data = JSON.parse(response.body)

    unless response.is_a?(Net::HTTPSuccess) &&
         token_data["access_token"].present? &&
         token_data["instance_url"].present?
      redirect_to user_path(user), alert: "Could not connect to Salesforce."
      return
    end

    user.update!(
      salesforce_access_token: token_data["access_token"],
      salesforce_refresh_token: token_data["refresh_token"],
      salesforce_instance_url: token_data["instance_url"],
      salesforce_connected_at: Time.current
    )

    redirect_to user_path(user), notice: "Salesforce connected successfully!"
  rescue JSON::ParserError, Net::OpenTimeout, Net::ReadTimeout, SocketError, KeyError
    redirect_to root_path, alert: "Salesforce connection failed. Please try again."
  end

  private

  def clear_salesforce_session
    session.delete(:salesforce_oauth_state)
    session.delete(:salesforce_user_id)
    session.delete(:salesforce_code_verifier)
  end

  def salesforce_request(endpoint, data)
    response = perform_salesforce_request(endpoint, data)

    if response.code == "401"
      return response unless refresh_salesforce_access_token

      response = perform_salesforce_request(endpoint, data)
    end

    response
  end

  def perform_salesforce_request(endpoint, data)
    uri = URI("#{@user.salesforce_instance_url}/services/data/v65.0/#{endpoint}")

    request = Net::HTTP::Post.new(uri)
    request["Authorization"] = "Bearer #{@user.salesforce_access_token}"
    request["Content-Type"] = "application/json"
    request.body = data.to_json

    Net::HTTP.start(
      uri.hostname,
      uri.port,
      use_ssl: uri.scheme == "https"
    ) do |http|
      http.request(request)
    end
  end

  def refresh_salesforce_access_token
    return false if @user.salesforce_refresh_token.blank?

    uri = URI("https://login.salesforce.com/services/oauth2/token")

    response = Net::HTTP.post_form(uri, {
      grant_type: "refresh_token",
      client_id: ENV.fetch("SALESFORCE_CLIENT_ID"),
      client_secret: ENV.fetch("SALESFORCE_CLIENT_SECRET"),
      refresh_token: @user.salesforce_refresh_token
    })

    return false unless response.is_a?(Net::HTTPSuccess)

    token_data = JSON.parse(response.body)

    return false if token_data["access_token"].blank?

    @user.update!(
      salesforce_access_token: token_data["access_token"],
      salesforce_refresh_token: token_data["refresh_token"].presence || @user.salesforce_refresh_token,
      salesforce_instance_url: token_data["instance_url"].presence || @user.salesforce_instance_url
    )

    true
  end

  def set_authorized_user
    @user = User.find(params[:id])

    unless user_signed_in? && (current_user == @user || current_user.admin?)
      redirect_to root_path, alert: "You are not authorized."
    end
  end
end
