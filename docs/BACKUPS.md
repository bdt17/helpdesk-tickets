# Database backups and restores

Everything lives in one Render PostgreSQL database (`DATABASE_URL` on the
`helpdesk-tickets` web service): users, tickets, comments, time entries,
leads, articles, and the Solid Queue job tables. Uploaded attachments are
**not** in the database; see "Attachments" below.

Render's docs: https://render.com/docs/postgresql-backups

## Nightly backups to Cloudflare

Every night at 2am Arizona time (or **Back up now** on Reports) the helpdesk
sends a locked copy of the whole database and any new attachments to a
private Cloudflare R2 bucket, then downloads the database copy and checks it
opens. Kept 30 days. Admins are emailed if one fails.

Off until these are set on the `helpdesk-tickets` service in Render:

| Name | Value |
|---|---|
| `R2_BUCKET` | A private bucket used only for this, e.g. `helpdesk-backups` |
| `R2_ENDPOINT` | `https://….r2.cloudflarestorage.com`, nothing after it |
| `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY` | An R2 token with Object Read & Write on that bucket |
| `BACKUP_KEY` | 32+ random characters: `openssl rand -hex 24` |

**Keep a copy of `BACKUP_KEY` outside Render.** Nothing opens the backups
without it. It is also all you need: private notes and staff two-factor
survive a move to a new server. Backup codes don't, so staff sign in with
their authenticator app and make new ones.

After changing `BACKUP_KEY`, keep the old one for 30 days, for older backups.

**Restore** into a new, empty database (Shell, on a service with the
settings above and `DATABASE_URL` pointing at it):

```
bin/rake backup:list
bin/rake backup:restore                        # the newest
bin/rake "backup:restore[backups/NAME.hdbackup]"   # or a particular one
```

It refuses to touch a database that already has data unless you add
`FORCE=1` and type YES.

The sections below cover Render's own copies.

## 1. Check what protection you have (do this once)

1. https://dashboard.render.com → open the **PostgreSQL** database the
   helpdesk uses (the one whose Internal URL matches `DATABASE_URL` on the
   web service, under **Environment**).
2. Look at its plan/instance type on the **Info** page.
   - **Free**: no backups and no recovery, and Render free databases expire
     30 days after creation. If it's Free, upgrade before anything else
     (Settings → Instance type). Until then, take manual backups (section 3).
   - **Paid** (Basic/Hobby or higher): point-in-time recovery is included.
     Render keeps a 3-day window on Hobby-level workspaces and 7 days on
     Pro and above. Render also takes logical backups you can download.
3. Open the database's **Recovery** page and confirm it lists available
   restore points / backups.

## 2. Restore after a mistake (paid plans)

Point-in-time recovery restores into a **new** database. The broken one is
left untouched, so trying a restore is safe.

1. Database → **Recovery** → choose a time just before the problem (it
   can't be within the last 10 minutes) → restore.
2. When the new database is ready, copy its **Internal Database URL**.
3. Web service `helpdesk-tickets` → **Environment** → set `DATABASE_URL`
   to the new URL → save. Render restarts the app against it.
4. Sign in and check the data. Keep the old database until you're sure,
   then delete it so you're not paying for both.

## 3. Manual backup to your own computer (any plan)

Run on your machine (needs the PostgreSQL client tools, e.g.
`sudo apt install postgresql-client`). Use the database's **External
Database URL** from Render (Info page → Connections). Paste it where shown;
don't commit it or put it in a file in this repo.

```
pg_dump --format=custom --no-owner --file="helpdesk-$(date +%F).dump" "PASTE_EXTERNAL_DATABASE_URL"
```

Keep the `.dump` file somewhere safe and private (it contains client
emails and ticket contents). Good habit: one before any big change, and
monthly.

Restore a manual backup into an **empty** database (for example a new
Render database):

```
pg_restore --no-owner --clean --if-exists --dbname="PASTE_TARGET_DATABASE_URL" helpdesk-2026-12-21.dump
```

Then point `DATABASE_URL` at it as in section 2, step 3.

## Attachments

Ticket attachments are files, not database rows. They only survive deploys
when the web service has a persistent disk and `ACTIVE_STORAGE_ROOT` points
at it (Reports → System health shows whether it does). Render disks have
automatic daily snapshots you can restore from the service's **Disks** page.
