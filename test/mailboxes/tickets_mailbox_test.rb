require "test_helper"

class TicketsMailboxTest < ActionMailbox::TestCase
  include ActionMailer::TestHelper
  include ActiveJob::TestHelper

  SUPPORT = "support@thomasinformationtechnology.com"

  setup { ENV["BILLING_ENABLED"] = "false" }
  teardown { ENV["BILLING_ENABLED"] = "true" }

  def client = users(:client)

  test "a client's email opens a ticket and confirms it" do
    assert_difference -> { client.tickets.count }, 1 do
      assert_enqueued_email_with TicketMailer, :received, args: ->(args) { args.first.is_a?(Ticket) } do
        receive_inbound_email_from_mail(from: client.email.upcase, to: SUPPORT, subject: "Printer offline",
                                        body: "The front desk printer is offline.\n\n-- \nJane, Front desk")
      end
    end
    ticket = client.tickets.order(:id).last
    assert_equal "Printer offline", ticket.title
    assert_equal "The front desk printer is offline.", ticket.description
  end

  test "a reply naming the client's ticket becomes a comment, without the quoted history" do
    ticket = Ticket.create!(user: client, title: "VPN", description: "x")
    body = <<~TEXT
      Still dropping every hour.

      On Mon, Dec 21, 2026 at 9:00 AM Thomas IT <#{SUPPORT}>
      wrote:
      > --- Reply above this line to add to ticket ##{ticket.id} ---
      > Older text
    TEXT

    assert_no_difference -> { Ticket.count } do
      receive_inbound_email_from_mail(from: client.email, to: SUPPORT, subject: "Re: New comment on ##{ticket.id} VPN", body: body)
    end
    comment = ticket.comments.order(:id).last
    assert_equal "Still dropping every hour.", comment.body
    assert_equal client, comment.user
    assert ticket.reload.awaiting_reply_since
  end

  test "a ticket number that isn't theirs opens a new ticket instead" do
    other = Ticket.create!(user: users(:admin), title: "Private", description: "x")
    assert_difference -> { client.tickets.count }, 1 do
      receive_inbound_email_from_mail(from: client.email, to: SUPPORT, subject: "Re: ##{other.id}", body: "hello")
    end
    assert_empty other.comments
  end

  test "attachments the web form accepts are kept; others are dropped" do
    mail = Mail.new do
      from "employee@thomasit.com"
      to SUPPORT
      subject "Screen error"
      text_part { body "See attached" }
    end
    mail.from = client.email
    mail.attachments["error.png"] = { mime_type: "image/png", content: "x" * 30.kilobytes }
    mail.attachments["setup.exe"] = { mime_type: "application/octet-stream", content: "MZ" }

    create_inbound_email_from_source(mail.to_s, status: :processing).route
    ticket = client.tickets.order(:id).last
    assert_equal [ "error.png" ], ticket.attachments.map { |a| a.filename.to_s }
  end

  test "HTML-only email is turned into text" do
    mail = Mail.new(from: client.email, to: SUPPORT, subject: "Wifi")
    mail.html_part = Mail::Part.new { content_type "text/html; charset=UTF-8"; body "<p>Wifi is down &amp; slow</p><p>Room 4</p>" }
    create_inbound_email_from_source(mail.to_s, status: :processing).route
    assert_equal "Wifi is down & slow\nRoom 4", client.tickets.order(:id).last.description
  end

  test "accented characters survive older email encodings" do
    source = "From: #{client.email}\r\nTo: #{SUPPORT}\r\nSubject: Menu\r\nMIME-Version: 1.0\r\n" \
             "Content-Type: text/plain; charset=ISO-8859-1\r\nContent-Transfer-Encoding: quoted-printable\r\n\r\nCaf=E9 printer down"
    create_inbound_email_from_source(source, status: :processing).route
    assert_equal "Café printer down", client.tickets.order(:id).last.description
  end

  test "a reply that itself starts with On isn't mistaken for quoted history" do
    ticket = Ticket.create!(user: client, title: "VPN", description: "x")
    receive_inbound_email_from_mail(from: client.email, to: SUPPORT, subject: "Re: ##{ticket.id}",
                                    body: "On Monday it broke again.\nPlease help.\n\nOn Tue, Dec 22, 2026 Thomas IT wrote:\n> hi")
    assert_equal "On Monday it broke again.\nPlease help.", ticket.comments.last.body
  end

  test "a forwarded email keeps the forwarded text" do
    receive_inbound_email_from_mail(from: client.email, to: SUPPORT, subject: "Fwd: Error",
                                    body: "---------- Forwarded message ---------\nFrom: Bob <bob@example.com>\nDate: Tue, Dec 22, 2026\n\nThe scanner shows E42")
    ticket = client.tickets.order(:id).last
    assert_equal "Error", ticket.title
    assert_match "The scanner shows E42", ticket.description
  end

  test "unknown senders get a sign-up reply and no ticket" do
    assert_no_difference -> { Ticket.count } do
      inbound = perform_enqueued_jobs { receive_inbound_email_from_mail(from: "stranger@example.net", to: SUPPORT, subject: "Quote?", body: "Hi") }
      assert inbound.bounced?
    end
    assert_equal [ "stranger@example.net" ], ActionMailer::Base.deliveries.last.to
    assert_match "couldn't match", ActionMailer::Base.deliveries.last.text_part.body.to_s
  end

  test "staff email is refused" do
    ticket = Ticket.create!(user: client, title: "VPN", description: "x")
    assert_no_difference -> { Comment.count } do
      perform_enqueued_jobs { receive_inbound_email_from_mail(from: users(:agent).email, to: SUPPORT, subject: "Re: ##{ticket.id}", body: "fixed") }
    end
    assert_match "reply in the helpdesk", ActionMailer::Base.deliveries.last.text_part.body.to_s
  end

  test "auto-replies and disabled accounts are dropped without a reply" do
    ActionMailer::Base.deliveries.clear
    assert_no_enqueued_emails do
      mail = Mail.new(from: client.email, to: SUPPORT, subject: "Out of office", body: "Back Monday")
      mail["Auto-Submitted"] = "auto-replied"
      create_inbound_email_from_source(mail.to_s, status: :processing).route

      client.update_columns(status: User.statuses[:disabled])
      receive_inbound_email_from_mail(from: client.email, to: SUPPORT, subject: "Hi", body: "x")
    end
    assert_equal 0, client.tickets.count
  end

  test "the reply hint shows in client emails only when email-to-ticket is on" do
    ticket = Ticket.create!(user: client, title: "VPN", description: "x")
    assert_no_match "Reply above this line", TicketMailer.received(ticket).text_part.body.to_s
    assert_no_match "reply to this email", TicketMailer.received(ticket).text_part.body.to_s
    ENV["ACTION_MAILBOX_INGRESS"] = "postmark"
    assert_match "Reply above this line to add to ticket ##{ticket.id}", TicketMailer.received(ticket).text_part.body.to_s
    assert_match "reply to this email or open your ticket", TicketMailer.received(ticket).text_part.body.to_s
    assert_match "reply to this email or open your ticket", TicketMailer.received(ticket).html_part.body.to_s
    assert_no_match "Reply above this line", TicketMailer.new_ticket(ticket, users(:agent)).text_part.body.to_s
  ensure
    ENV.delete("ACTION_MAILBOX_INGRESS")
  end
end
