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
       -> Resend receiving address (support@<id>.resend.app)
       -> Resend notifies the helpdesk, which downloads the email
```

Resend already sends the helpdesk's email. Receiving is on its free plan,
and each email received counts toward the same quota as email sent (free:
3,000 a month, 100 a day).

## Setup (about 15 minutes)

Paste the two secrets below only into Render.

1. **Receiving address.** https://resend.com/emails -> **Receiving** tab ->
   three-dots menu -> **Receiving address**. Copy the domain
   (`<id>.resend.app`); any name in front of it works, so use
   `support@<id>.resend.app`.
2. **API key.** Resend -> **API Keys** -> create one named "Helpdesk
   inbound" with **Full access** (a sending-only key is not expected to be
   able to read received email).
3. **Webhook.** Resend -> **Webhooks** -> add
   `https://support.thomasinformationtechnology.com/webhooks/resend` with the event
   **email.received**. Copy its signing secret (`whsec_...`).
4. **Render** -> helpdesk-tickets -> Environment, add and save:
   - `ACTION_MAILBOX_INGRESS` = `resend`
   - `RESEND_INBOUND_API_KEY` = the key from step 2
   - `RESEND_WEBHOOK_SECRET` = the secret from step 3
5. **ImprovMX** (https://app.improvmx.com) -> thomasinformationtechnology.com:
   once Render has redeployed, add the address from step 1 to the `support`
   alias. Keep your own inbox there too, separated by a comma, so you still
   get a copy of everything.
6. **Test** from a client account's email address (staff addresses are
   refused): email support@. A ticket should appear within a minute or two.
   Reply to the "We received your ticket" email and the reply shows up as a
   comment.

If nothing arrives, check in order: ImprovMX logs, Resend's Receiving tab,
the webhook's delivery log in Resend (401 = wrong signing secret, 404 =
`ACTION_MAILBOX_INGRESS` isn't `resend`), then Render's logs for
`ResendInboundJob`.

Postmark, Mailgun and SendGrid also work: set `ACTION_MAILBOX_INGRESS` to
that name and follow the Rails Action Mailbox guide.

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
