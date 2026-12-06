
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

    token = ENV["DROPBOX_ACCESS_TOKEN"]

    if token.blank?
      redirect_to new_support_ticket_path, alert: "Dropbox token is missing."
      return
    end

    path = "/InventoryHubTickets/ticket_#{Time.current.strftime('%Y%m%d_%H%M%S')}_#{SecureRandom.hex(4)}.json"

    uri = URI("https://content.dropboxapi.com/2/files/upload")
    request = Net::HTTP::Post.new(uri)
    request["Authorization"] = "Bearer #{token}"
    request["Content-Type"] = "application/octet-stream"
    request["Dropbox-API-Arg"] = {
      path: path,
      mode: "add",
      autorename: true
    }.to_json
    request.body = JSON.pretty_generate(ticket)

    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) do |http|
      http.request(request)
    end

    if response.is_a?(Net::HTTPSuccess)
      redirect_to root_path, notice: "Support ticket submitted successfully."
    else
      Rails.logger.error("Dropbox upload failed: HTTP #{response.code}")
      redirect_to new_support_ticket_path, alert: "Ticket upload failed. Please try again."
    end
  rescue StandardError => e
    Rails.logger.error("Support ticket error: #{e.class}")
    redirect_to new_support_ticket_path, alert: "Could not submit support ticket."
  end
end
