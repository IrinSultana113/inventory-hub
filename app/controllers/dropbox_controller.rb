
require "net/http"
require "json"
require "uri"

class DropboxController < ApplicationController
  def callback
    code = params[:code]

    if code.blank?
      render plain: "Dropbox authorization code is missing.", status: :bad_request
      return
    end

    uri = URI("https://api.dropbox.com/oauth2/token")

    response = Net::HTTP.post_form(uri, {
      code: code,
      grant_type: "authorization_code",
      client_id: ENV["DROPBOX_APP_KEY"],
      client_secret: ENV["DROPBOX_APP_SECRET"],
      redirect_uri: "http://localhost:3000/dropbox/callback"
    })

    data = JSON.parse(response.body)

    unless response.is_a?(Net::HTTPSuccess)
      Rails.logger.error(
        "Dropbox token exchange failed: HTTP #{response.code}, " \
        "error=#{data["error"]}, " \
        "description=#{data["error_description"]}"
      )

      render plain: "Dropbox authorization failed. Check Rails server log.",
             status: :unprocessable_entity
      return
    end

    if data["refresh_token"].blank?
      Rails.logger.error("Dropbox returned no refresh token.")

      render plain: "Dropbox did not return a refresh token.",
             status: :unprocessable_entity
      return
    end

    render plain: "Dropbox Refresh Token received successfully. Save it in your .env file as DROPBOX_REFRESH_TOKEN. Do not share it."
  rescue StandardError => e
    Rails.logger.error("Dropbox callback error: #{e.class}")
    render plain: "Could not complete Dropbox authorization.",
           status: :internal_server_error
  end
end
