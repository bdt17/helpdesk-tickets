# Turns email to support@ into tickets (see EmailToTicket):
# - From a client whose subject names one of their tickets ("#42", as in
#   every ticket email we send) -> a comment on that ticket.
# - Any other email from a client -> a new ticket, with its attachments.
# - From staff -> refused with a note to use the helpdesk, because email
#   is easy to forge and staff comments reach clients.
# - From an unknown address -> a polite reply pointing at sign-up.
# Auto-replies, bounces and mailing lists are dropped silently so two
# robots can't email each other forever.
class TicketsMailbox < ApplicationMailbox
  TICKET_REFERENCE = /(?<!swap )(?<!swap)#(\d{1,9})\b/i
  REPLY_PREFIXES = /\A\s*((re|fwd?|aw|sv)\s*(\[\d+\])?\s*:\s*)+/i
  # Where a reply stops being new text and starts quoting older mail.
  QUOTE_HEADERS = [
    /^-*\s*Reply above this line.*$/i,
    # May wrap onto a second line, but never past a blank one, so a message
    # that itself starts "On Monday..." isn't mistaken for the quote header.
    /^On\b[^\n]{0,300}(\n[^\n]{0,300})?\bwrote:[ \t]*$/,
    /^-+\s*Original Message\s*-+\s*$/i,
    /^_{20,}\s*$/,
    /^From:\s.+$\n^(Sent|Date):\s/i
  ].freeze
  SIGNATURE_LOGO_MAX = 20.kilobytes

  before_processing :drop_automated_mail

  def process
    sender = User.find_by(email: sender_email)

    if sender.nil?
      bounce_with InboundMailer.unknown_sender(sender_email, subject_line)
    elsif !sender.active?
      bounced!
    elsif sender.staff?
      bounce_with InboundMailer.staff_sender(sender, subject_line)
    elsif (ticket = referenced_ticket(sender))
      add_reply(ticket, sender)
    else
      open_ticket(sender)
    end
  end

  private

  def sender_email
    @sender_email ||= mail.from_addrs.first.to_s.strip.downcase
  end

  def subject_line
    mail.subject.to_s.sub(REPLY_PREFIXES, "").strip
  end

  def referenced_ticket(sender)
    id = mail.subject.to_s[TICKET_REFERENCE, 1] or return
    ticket = Ticket.find_by(id: id)
    ticket if ticket && TicketPolicy.new(sender, ticket).show?
  end

  def add_reply(ticket, sender)
    body = reply_text
    return bounced! if body.blank? && attachables.empty?

    comment = ticket.comments.create!(user: sender, body: body.presence || "(sent #{attachables.size} attachment#{'s' unless attachables.one?} by email)")
    room = Ticket::MAX_ATTACHMENTS - ticket.attachments.count
    ticket.attachments.attach(attachables.first(room)) if room.positive? && attachables.any?
    TicketNotifier.comment_posted(comment, sender)
  end

  def open_ticket(sender)
    # Quoted text is kept here: in a forwarded email it's the whole point.
    body = without_signature(plain_body).strip.truncate(20_000)
    ticket = sender.tickets.build(
      title: subject_line.presence&.truncate(150) || body.lines.first.to_s.strip.truncate(80).presence || "Email from #{sender.email}",
      description: body
    )
    ticket.attachments.attach(attachables.first(Ticket::MAX_ATTACHMENTS)) if attachables.any?

    if ticket.save
      TicketNotifier.ticket_created(ticket, sender)
    else
      bounce_with InboundMailer.not_created(sender, subject_line, ticket.errors.full_messages)
    end
  end

  # The new text of the message, without quoted history or a "-- " signature.
  def reply_text
    @reply_text ||= begin
      text = plain_body
      cut = QUOTE_HEADERS.filter_map { |pattern| text.index(pattern) }.min
      text = text[0...cut] if cut
      without_signature(text).lines.reject { |line| line.start_with?(">") }.join.gsub(/\n{3,}/, "\n\n").strip.truncate(20_000)
    end
  end

  def without_signature(text)
    text.split(/^-- ?$/).first.to_s
  end

  def plain_body
    text = if mail.multipart?
      if mail.text_part then decode(mail.text_part)
      elsif mail.html_part then html_to_text(decode(mail.html_part))
      else ""
      end
    elsif mail.mime_type == "text/html"
      html_to_text(decode(mail))
    else
      decode(mail)
    end
    text.gsub(/\r\n?/, "\n")
  end

  def decode(part)
    # Mail has already converted text to UTF-8 from the part's charset.
    part.decoded.to_s.encode("UTF-8", invalid: :replace, undef: :replace, replace: "").scrub("")
  end

  def html_to_text(html)
    html = html.gsub(%r{<br\s*/?>}i, "\n").gsub(%r{</(p|div|li|tr|h\d)>}i, "\n")
    Nokogiri::HTML(html).text
  end

  # Files the ticket accepts (same rules as the web form). Inline images
  # are kept - pasted screenshots arrive that way - except tiny ones,
  # which are signature logos.
  def attachables
    @attachables ||= mail.attachments.filter_map do |file|
      content_type = file.mime_type.to_s.downcase
      next unless Ticket::ALLOWED_ATTACHMENT_TYPES.include?(content_type)

      data = file.decoded
      next if data.bytesize > Ticket::MAX_ATTACHMENT_SIZE
      next if file.inline? && data.bytesize < SIGNATURE_LOGO_MAX

      { io: StringIO.new(data), filename: file.filename.presence || "attachment", content_type: content_type }
    end
  end

  def drop_automated_mail
    bounced! if automated?
  end

  def automated?
    auto_submitted = mail["Auto-Submitted"].to_s.strip.downcase
    (auto_submitted.present? && auto_submitted != "no") ||
      mail["Precedence"].to_s.match?(/bulk|junk|list|auto_reply/i) ||
      mail["X-Autoreply"].present? || mail["X-Autorespond"].present? || mail["List-Id"].present? ||
      sender_email.blank? || sender_email == EmailToTicket.address.to_s.downcase ||
      sender_email.match?(/\A(mailer-daemon|postmaster|no-?reply|do-?not-?reply)@/i)
  end
end
