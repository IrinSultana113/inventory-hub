
require "net/http"
require "json"
require "uri"
require "securerandom"

class SupportTicketsController < ApplicationController
  before_action :authenticate_user!

  def new
  end

  def create
    priority = params[:priority]
    summary = params[:summary].to_s.strip

    unless %w[High Average Low].include?(priority)
      redirect_to new_support_ticket_path, alert: "Invalid priority."
      return
    end

    if summary.blank?
      redirect_to new_support_ticket_path, alert: "Summary is required."
      return
    end

    inventory = Inventory.find_by(id: params[:inventory_id])

    ticket = {
      summary: summary,
      reported_by: current_user.username,
      inventory: inventory&.title.to_s,
      link: params[:link].presence || request.referer || root_url,
      priority: priority,
      admins_emails: User.where(admin: true).pluck(:email).compact_blank
    }

    token = refresh_dropbox_access_token

    if token.blank?
      redirect_to new_support_ticket_path,
                  alert: "Could not authenticate with Dropbox."
      return
    end

    path = "/InventoryHubTickets/ticket_#{Time.current.strftime('%Y%m%d_%H%M%S')}_#{SecureRandom.hex(4)}.json"

    uri = URI("https://content.dropboxapi.com/2/files/upload")
    http_request = Net::HTTP::Post.new(uri)
    http_request["Authorization"] = "Bearer #{token}"
    http_request["Content-Type"] = "application/octet-stream"
    http_request["Dropbox-API-Arg"] = {
      path: path,
      mode: "add",
      autorename: true
    }.to_json
    http_request.body = JSON.pretty_generate(ticket)

    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) do |http|
      http.request(http_request)
    end

    if response.is_a?(Net::HTTPSuccess)
      redirect_to root_path, notice: "Support ticket submitted successfully."
    else
      Rails.logger.error("Dropbox upload failed: HTTP #{response.code}")
      redirect_to new_support_ticket_path,
                  alert: "Ticket upload failed. Please try again."
    end
  rescue StandardError => e
    Rails.logger.error("Support ticket error: #{e.class}")
    redirect_to new_support_ticket_path,
                alert: "Could not submit support ticket."
  end

  private

  def refresh_dropbox_access_token
    refresh_token = ENV["DROPBOX_REFRESH_TOKEN"]
    app_key = ENV["DROPBOX_APP_KEY"]
    app_secret = ENV["DROPBOX_APP_SECRET"]

    if refresh_token.blank? || app_key.blank? || app_secret.blank?
      Rails.logger.error("Dropbox refresh configuration is incomplete.")
      return nil
    end

    uri = URI("https://api.dropbox.com/oauth2/token")

    http_request = Net::HTTP::Post.new(uri)
    http_request.set_form_data(
      grant_type: "refresh_token",
      refresh_token: refresh_token,
      client_id: app_key,
      client_secret: app_secret
    )

    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) do |http|
      http.request(http_request)
    end

    data = JSON.parse(response.body)

    unless response.is_a?(Net::HTTPSuccess) && data["access_token"].present?
      Rails.logger.error(
        "Dropbox token refresh failed: HTTP #{response.code}, " \
        "error=#{data["error"]}"
      )
      return nil
    end

    data["access_token"]
  rescue StandardError => e
    Rails.logger.error("Dropbox token refresh error: #{e.class}")
    nil
  end
end
