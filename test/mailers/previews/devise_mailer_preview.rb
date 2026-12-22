# Development only: the password reset email, at /rails/mailers.
class DeviseMailerPreview < ActionMailer::Preview
  def reset_password_instructions
    Devise::Mailer.reset_password_instructions(User.first!, "preview-token")
  end
end
