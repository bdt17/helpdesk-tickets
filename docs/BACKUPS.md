# Database backups and restores

Everything lives in one Render PostgreSQL database (`DATABASE_URL` on the
`helpdesk-tickets` web service): users, tickets, comments, time entries,
leads, articles, and the Solid Queue job tables. Uploaded attachments are
**not** in the database; see "Attachments" below.

Render's docs: https://render.com/docs/postgresql-backups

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
