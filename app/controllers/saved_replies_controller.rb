# Staff-only library of canned answers, inserted into ticket comments from
# the ticket page. Any staff member can add, edit or delete them.
class SavedRepliesController < ApplicationController
  before_action :authenticate_user!
  before_action :require_staff!
  before_action :set_saved_reply, only: [ :edit, :update, :destroy ]

  def index
    @saved_replies = SavedReply.order(:title)
    @saved_reply = SavedReply.new
  end

  def create
    @saved_reply = SavedReply.new(saved_reply_params)
    if @saved_reply.save
      redirect_to saved_replies_path, notice: "Saved reply added."
    else
      @saved_replies = SavedReply.order(:title)
      render :index, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @saved_reply.update(saved_reply_params)
      redirect_to saved_replies_path, notice: "Saved reply updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @saved_reply.destroy!
    redirect_to saved_replies_path, notice: "Saved reply deleted."
  end

  private

  def set_saved_reply
    @saved_reply = SavedReply.find(params[:id])
  end

  def saved_reply_params
    params.require(:saved_reply).permit(:title, :body)
  end
end
