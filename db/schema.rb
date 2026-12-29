# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_29_030000) do
  create_table "action_mailbox_inbound_emails", force: :cascade do |t|
    t.integer "status", default: 0, null: false
    t.string "message_id", null: false
    t.string "message_checksum", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["message_id", "message_checksum"], name: "index_action_mailbox_inbound_emails_uniqueness", unique: true
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.bigint "record_id", null: false
    t.string "record_type", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.string "content_type"
    t.datetime "created_at", null: false
    t.string "filename", null: false
    t.string "key", null: false
    t.text "metadata"
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "announcements", force: :cascade do |t|
    t.text "message", null: false
    t.string "level", default: "info", null: false
    t.boolean "active", default: true, null: false
    t.datetime "expires_at"
    t.integer "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active", "expires_at"], name: "index_announcements_on_active_and_expires_at"
    t.index ["created_by_id"], name: "index_announcements_on_created_by_id"
  end

  create_table "articles", force: :cascade do |t|
    t.text "body", null: false
    t.string "category"
    t.datetime "created_at", null: false
    t.boolean "published", default: false, null: false
    t.string "slug"
    t.string "summary"
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_articles_on_slug", unique: true
  end

  create_table "backup_runs", force: :cascade do |t|
    t.string "key"
    t.bigint "bytes"
    t.integer "rows"
    t.integer "files"
    t.integer "missing_files"
    t.datetime "finished_at"
    t.text "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "comments", force: :cascade do |t|
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.boolean "internal", default: false, null: false
    t.integer "ticket_id", null: false
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.index ["ticket_id"], name: "index_comments_on_ticket_id"
    t.index ["user_id"], name: "index_comments_on_user_id"
  end

  create_table "leads", force: :cascade do |t|
    t.string "company"
    t.datetime "created_at", null: false
    t.string "email", null: false
    t.text "message"
    t.string "name", null: false
    t.string "phone"
    t.string "status", default: "new", null: false
    t.integer "swap_lead_id"
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_leads_on_created_at"
    t.index ["status"], name: "index_leads_on_status"
  end

  create_table "organizations", force: :cascade do |t|
    t.string "billing_interval"
    t.datetime "cancel_at"
    t.text "cancellation_comment"
    t.string "cancellation_reason"
    t.datetime "created_at", null: false
    t.integer "extra_ticket_credits", default: 0, null: false
    t.string "last_payment_failure_event_id"
    t.date "monthly_report_sent_on"
    t.string "name", null: false
    t.datetime "payment_failed_at"
    t.string "plan"
    t.datetime "retention_offer_used_at"
    t.string "stripe_customer_id"
    t.string "stripe_subscription_id"
    t.string "subscription_status"
    t.datetime "updated_at", null: false
    t.index ["stripe_customer_id"], name: "index_organizations_on_stripe_customer_id", unique: true
    t.index ["stripe_subscription_id"], name: "index_organizations_on_stripe_subscription_id", unique: true
  end

  create_table "recurring_tickets", force: :cascade do |t|
    t.string "title", null: false
    t.text "description"
    t.string "category"
    t.string "priority", default: "medium", null: false
    t.string "frequency", default: "monthly", null: false
    t.date "next_on", null: false
    t.date "anchor_on", null: false
    t.boolean "active", default: true, null: false
    t.integer "client_id"
    t.integer "assignee_id"
    t.integer "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active", "next_on"], name: "index_recurring_tickets_on_active_and_next_on"
    t.index ["assignee_id"], name: "index_recurring_tickets_on_assignee_id"
    t.index ["client_id"], name: "index_recurring_tickets_on_client_id"
    t.index ["created_by_id"], name: "index_recurring_tickets_on_created_by_id"
  end

  create_table "saved_replies", force: :cascade do |t|
    t.string "title", null: false
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "site_watches", force: :cascade do |t|
    t.string "name", null: false
    t.integer "failures", default: 0, null: false
    t.string "problem"
    t.string "detail"
    t.string "alerted_problem"
    t.datetime "down_since"
    t.datetime "checked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_site_watches_on_name", unique: true
  end

  create_table "solid_cable_messages", force: :cascade do |t|
    t.binary "channel", limit: 1024, null: false
    t.integer "channel_hash", limit: 8, null: false
    t.datetime "created_at", null: false
    t.binary "payload", limit: 536870912, null: false
    t.index ["channel"], name: "index_solid_cable_messages_on_channel"
    t.index ["channel_hash"], name: "index_solid_cable_messages_on_channel_hash"
    t.index ["created_at"], name: "index_solid_cable_messages_on_created_at"
  end

  create_table "solid_cache_entries", force: :cascade do |t|
    t.integer "byte_size", limit: 4, null: false
    t.datetime "created_at", null: false
    t.binary "key", limit: 1024, null: false
    t.integer "key_hash", limit: 8, null: false
    t.binary "value", limit: 536870912, null: false
    t.index ["byte_size"], name: "index_solid_cache_entries_on_byte_size"
    t.index ["key_hash", "byte_size"], name: "index_solid_cache_entries_on_key_hash_and_byte_size"
    t.index ["key_hash"], name: "index_solid_cache_entries_on_key_hash", unique: true
  end

  create_table "solid_queue_blocked_executions", force: :cascade do |t|
    t.string "concurrency_key", null: false
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.bigint "job_id", null: false
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.index ["concurrency_key", "priority", "job_id"], name: "index_solid_queue_blocked_executions_for_release"
    t.index ["expires_at", "concurrency_key"], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index ["job_id"], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.index ["job_id"], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index ["process_id", "job_id"], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "error"
    t.bigint "job_id", null: false
    t.index ["job_id"], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs", force: :cascade do |t|
    t.string "active_job_id"
    t.text "arguments"
    t.string "class_name", null: false
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "finished_at"
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.datetime "scheduled_at"
    t.datetime "updated_at", null: false
    t.index ["active_job_id"], name: "index_solid_queue_jobs_on_active_job_id"
    t.index ["class_name"], name: "index_solid_queue_jobs_on_class_name"
    t.index ["finished_at"], name: "index_solid_queue_jobs_on_finished_at"
    t.index ["queue_name", "finished_at"], name: "index_solid_queue_jobs_for_filtering"
    t.index ["scheduled_at", "finished_at"], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "queue_name", null: false
    t.index ["queue_name"], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "hostname"
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.text "metadata"
    t.string "name", null: false
    t.integer "pid", null: false
    t.bigint "supervisor_id"
    t.index ["last_heartbeat_at"], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index ["name", "supervisor_id"], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index ["supervisor_id"], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.index ["job_id"], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index ["priority", "job_id"], name: "index_solid_queue_poll_all"
    t.index ["queue_name", "priority", "job_id"], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.datetime "run_at", null: false
    t.string "task_key", null: false
    t.index ["job_id"], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index ["task_key", "run_at"], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks", force: :cascade do |t|
    t.text "arguments"
    t.string "class_name"
    t.string "command", limit: 2048
    t.datetime "created_at", null: false
    t.text "description"
    t.string "key", null: false
    t.integer "priority", default: 0
    t.string "queue_name"
    t.string "schedule", null: false
    t.boolean "static", default: true, null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index ["static"], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.datetime "scheduled_at", null: false
    t.index ["job_id"], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index ["scheduled_at", "priority", "job_id"], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.string "key", null: false
    t.datetime "updated_at", null: false
    t.integer "value", default: 1, null: false
    t.index ["expires_at"], name: "index_solid_queue_semaphores_on_expires_at"
    t.index ["key", "value"], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index ["key"], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "ticket_credit_purchases", force: :cascade do |t|
    t.integer "amount_cents", null: false
    t.datetime "created_at", null: false
    t.integer "organization_id", null: false
    t.integer "quantity", null: false
    t.string "stripe_checkout_session_id", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id"], name: "index_ticket_credit_purchases_on_organization_id"
    t.index ["stripe_checkout_session_id"], name: "index_ticket_credit_purchases_on_stripe_checkout_session_id", unique: true
  end

  create_table "tickets", force: :cascade do |t|
    t.integer "assignee_id"
    t.datetime "awaiting_reply_since"
    t.string "category"
    t.string "category_source", default: "manual", null: false
    t.datetime "created_at", null: false
    t.text "description"
    t.datetime "due_at"
    t.datetime "escalated_at"
    t.integer "opened_by_id"
    t.string "priority", default: "medium", null: false
    t.datetime "quote_requested_at"
    t.datetime "quote_sent_at"
    t.integer "recurring_ticket_id"
    t.datetime "reply_nudged_at"
    t.datetime "resolved_at"
    t.text "satisfaction_comment"
    t.integer "satisfaction_rating"
    t.string "status", default: "open", null: false
    t.string "swap_ticket_number"
    t.string "title"
    t.datetime "updated_at", null: false
    t.integer "user_id"
    t.datetime "waiting_reminded_at"
    t.datetime "waiting_since"
    t.index ["assignee_id"], name: "index_tickets_on_assignee_id"
    t.index ["awaiting_reply_since"], name: "index_tickets_on_awaiting_reply_since"
    t.index ["due_at"], name: "index_tickets_on_due_at"
    t.index ["opened_by_id"], name: "index_tickets_on_opened_by_id"
    t.index ["recurring_ticket_id"], name: "index_tickets_on_recurring_ticket_id"
    t.index ["swap_ticket_number"], name: "index_tickets_on_swap_ticket_number"
    t.index ["user_id"], name: "index_tickets_on_user_id"
    t.index ["waiting_since"], name: "index_tickets_on_waiting_since"
  end

  create_table "time_entries", force: :cascade do |t|
    t.boolean "billable", default: false, null: false
    t.datetime "created_at", null: false
    t.integer "minutes", null: false
    t.string "note"
    t.integer "ticket_id", null: false
    t.datetime "updated_at", null: false
    t.integer "user_id", null: false
    t.date "worked_on", null: false
    t.index ["ticket_id"], name: "index_time_entries_on_ticket_id"
    t.index ["user_id"], name: "index_time_entries_on_user_id"
    t.index ["worked_on"], name: "index_time_entries_on_worked_on"
  end

  create_table "users", force: :cascade do |t|
    t.string "company_name"
    t.string "contact_name"
    t.datetime "created_at", null: false
    t.string "email"
    t.string "encrypted_password"
    t.integer "failed_attempts", default: 0, null: false
    t.boolean "invitation_pending", default: false, null: false
    t.datetime "locked_at"
    t.string "org_role"
    t.integer "organization_id"
    t.text "otp_backup_code_digests"
    t.datetime "otp_enabled_at"
    t.integer "otp_last_used_step"
    t.string "otp_secret"
    t.string "phone"
    t.datetime "remember_created_at"
    t.datetime "reset_password_sent_at"
    t.string "reset_password_token"
    t.string "role", default: "employee", null: false
    t.text "staff_notes"
    t.integer "status", default: 1, null: false
    t.string "unlock_token"
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["encrypted_password"], name: "index_users_on_encrypted_password"
    t.index ["organization_id"], name: "index_users_on_organization_id"
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token"
    t.index ["unlock_token"], name: "index_users_on_unlock_token", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "announcements", "users", column: "created_by_id"
  add_foreign_key "comments", "tickets"
  add_foreign_key "comments", "users"
  add_foreign_key "recurring_tickets", "users", column: "assignee_id"
  add_foreign_key "recurring_tickets", "users", column: "client_id"
  add_foreign_key "recurring_tickets", "users", column: "created_by_id"
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "ticket_credit_purchases", "organizations"
  add_foreign_key "tickets", "recurring_tickets"
  add_foreign_key "tickets", "users"
  add_foreign_key "tickets", "users", column: "assignee_id"
  add_foreign_key "tickets", "users", column: "opened_by_id"
  add_foreign_key "time_entries", "tickets"
  add_foreign_key "time_entries", "users"
  add_foreign_key "users", "organizations"
end
