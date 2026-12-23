# Guesses whether a homepage contact-form message is bot spam. A match is
# only filed under the Spam tab on /leads (no email, not forwarded), never
# thrown away, so a wrong guess can be put back.
class LeadSpamCheck
  MIN_SECONDS = 3
  # Bots that have hit this form put "google" as the company.
  SPAM_COMPANY = /\A\s*google\s*\z/i
  SPAM_MESSAGE = %r{\$\s?\d{1,3}(,\d{3}){2,}\s+(per|in a|a|every)\s+(day|week|month)|\btelegra\.ph/}i

  # Signed time the form was shown, so filling it in can be timed.
  def self.form_token
    verifier.generate(Time.current.to_i)
  end

  def self.verifier
    Rails.application.message_verifier(:lead_form)
  end
  private_class_method :verifier

  def self.spam?(lead, form_token)
    lead.company.to_s.match?(SPAM_COMPANY) || lead.message.to_s.match?(SPAM_MESSAGE) || !filled_in_by_hand?(form_token)
  end

  # False when sent within seconds, or without ever loading the form.
  def self.filled_in_by_hand?(form_token)
    shown_at = verifier.verified(form_token.to_s)
    shown_at.present? && Time.current.to_i - shown_at >= MIN_SECONDS
  end
  private_class_method :filled_in_by_hand?
end
