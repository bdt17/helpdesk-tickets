class ApplicationMailbox < ActionMailbox::Base
  # Everything sent to the support address is a ticket or a ticket reply.
  routing all: :tickets
end
