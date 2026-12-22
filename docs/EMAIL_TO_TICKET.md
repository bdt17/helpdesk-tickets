# Email-to-ticket

Clients email **support@thomasinformationtechnology.com** and it becomes a
ticket. When they reply to any ticket email ("#42" in the subject), the
reply is added to that ticket as a comment. Code: `app/mailboxes/tickets_mailbox.rb`.

| Email from | What happens |
|---|---|
| A client account, subject names one of their tickets | Comment on that ticket (quoted history and signature removed) |
| A client account, anything else | New ticket: subject = title, body = details, images/PDFs/text files attached |
| A staff account | Refused, with a note to reply in the helpdesk (email is easy to forge) |
| An unknown address | Polite reply with a sign-up link; no ticket |
| Auto-replies, bounces, mailing lists, disabled accounts | Dropped silently |

## How mail gets in

```
client -> support@thomasinformationtechnology.com
       -> ImprovMX (the domain's MX) forwards it
       -> Postmark inbound address (…@inbound.postmarkapp.com)
       -> Postmark posts it to the helpdesk
```

## Setup (about 15 minutes)

1. **Make a password** for the helpdesk endpoint. In a terminal:
   `openssl rand -hex 32`. Don't paste it anywhere except steps 2 and 3.
2. **Render** -> helpdesk-tickets -> Environment, add:
   - `ACTION_MAILBOX_INGRESS` = `postmark`
   - `RAILS_INBOUND_EMAIL_PASSWORD` = the password from step 1

   Save; Render redeploys.
3. **Postmark** (https://account.postmarkapp.com): open your server (or
   create one), then **Default Inbound Stream** -> **Setup Instructions /
   Settings**:
   - Webhook URL:
     `https://actionmailbox:PASSWORD@thomasinformationtechnology.com/rails/action_mailbox/postmark/inbound_emails`
     (PASSWORD = step 1)
   - Tick **Include raw email content in JSON payload**. Required.
   - Copy the **inbound address** shown (`…@inbound.postmarkapp.com`).
4. **ImprovMX** (https://app.improvmx.com) -> thomasinformationtechnology.com:
   set the `support` alias to forward to the Postmark inbound address.
   To keep a copy in your own inbox too, list both addresses separated by
   a comma.
5. **Test**: from a client account's email address, send a message to
   support@. A ticket should appear within a minute. Reply to the
   "We received your ticket" email and the reply shows up as a comment.

Mailgun or SendGrid work too: set `ACTION_MAILBOX_INGRESS` to `mailgun` or
`sendgrid` and follow the Rails Action Mailbox guide for that provider's
webhook URL (Mailgun also needs `MAILGUN_INGRESS_SIGNING_KEY`).

## Turning it off

Delete `ACTION_MAILBOX_INGRESS` in Render, and point the ImprovMX alias back
at your own inbox.

## Limits

- Senders are matched by the email's From address, which can be forged. A
  forged email can only add a ticket or comment as that client; it can't
  read anything, because replies go to the real address. Staff email is
  refused for this reason.
- Raw emails are kept for 30 days, then deleted automatically.
- Attachments follow the web form's rules (5 files, 10 MB each, images,
  PDF, plain text). Without a persistent disk (`ACTIVE_STORAGE_ROOT`),
  attachments are lost on the next deploy, the same as web uploads.
