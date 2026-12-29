# "Back up now" on Reports. The job does the work; the result shows there.
class BackupsController < ApplicationController
  before_action :authenticate_user!
  before_action :require_admin!

  def create
    if (problem = BackupStore.setup_problems.first)
      redirect_to reports_index_path(anchor: "backups"), alert: "Backups aren't set up yet: #{problem}."
    elsif BackupRun.in_progress.exists?
      redirect_to reports_index_path(anchor: "backups"), notice: "A backup is already running."
    else
      NightlyBackupJob.perform_later
      redirect_to reports_index_path(anchor: "backups"), notice: "Backup started. Refresh this page in a minute to see the result."
    end
  end
end
