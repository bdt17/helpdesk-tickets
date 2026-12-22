# Staff post site-wide banners (outages, maintenance) that every signed-in
# user sees until the announcement is ended or expires. See
# layouts/application for where they render.
class AnnouncementsController < ApplicationController
  before_action :authenticate_user!
  before_action :require_staff!
  before_action :set_announcement, only: [ :update, :destroy ]

  def index
    @announcements = Announcement.includes(:created_by).order(created_at: :desc).limit(50)
    @announcement = Announcement.new(level: "warning")
  end

  def create
    @announcement = Announcement.new(announcement_params.merge(created_by: current_user))
    if @announcement.save
      redirect_to announcements_path, notice: "Announcement posted. Every signed-in user now sees it."
    else
      @announcements = Announcement.includes(:created_by).order(created_at: :desc).limit(50)
      render :index, status: :unprocessable_entity
    end
  end

  # Only used to end an announcement early.
  def update
    @announcement.update!(active: false)
    redirect_to announcements_path, notice: "Announcement ended."
  end

  def destroy
    @announcement.destroy!
    redirect_to announcements_path, notice: "Announcement deleted."
  end

  private

  def set_announcement
    @announcement = Announcement.find(params[:id])
  end

  def announcement_params
    permitted = params.require(:announcement).permit(:message, :level, :duration)
    duration = permitted.delete(:duration)
    hours = { "2h" => 2, "8h" => 8, "24h" => 24, "72h" => 72 }[duration]
    permitted.merge(expires_at: hours&.hours&.from_now)
  end
end
