require "test_helper"

class ClientsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @client = users(:client)
    @client.update!(contact_name: "Dana Reyes", company_name: "Reyes Dental", phone: "(602) 555-0147 x12", staff_notes: "Approves spending over $200")
  end

  def update(**attrs)
    patch client_url(@client), params: { user: attrs }
  end

  test "clients and employees can't see any of it" do
    [ :client, :employee ].each do |who|
      sign_in users(who)
      [ clients_url, client_url(@client) ].each do |url|
        get url
        assert_response :redirect
      end
      update(staff_notes: "hacked")
      assert_equal "Approves spending over $200", @client.reload.staff_notes
      ticket = Ticket.create!(title: "Mine", user: users(who))
      get ticket_url(ticket)
      assert_no_match "Approves spending", response.body
      sign_out :user
    end
  end

  test "search finds a client by name, company, email or phone however it's typed" do
    sign_in users(:agent)
    [ "dana", "reyes dental", "client-fixture", "602-555-0147", "6025550147", "555 0147" ].each do |query|
      get clients_url(q: query)
      assert_select "a", { text: "Dana Reyes", count: 1 }, "no match for #{query}"
    end
    get clients_url(q: "nobody%")
    assert_select "a", text: "Dana Reyes", count: 0
    assert_match "No clients match", response.body
  end

  test "the page shows tickets, time and a tap-to-call number" do
    ticket = Ticket.create!(title: "Printer jam", user: @client)
    Ticket.create!(title: "Someone else's", user: users(:employee))
    ticket.time_entries.create!(user: users(:agent), minutes: 90, worked_on: Date.current)
    ticket.time_entries.create!(user: users(:agent), minutes: 30, worked_on: 2.months.ago)
    sign_in users(:agent)
    get client_url(@client)
    assert_response :success
    assert_match "Printer jam", response.body
    assert_no_match "Someone else", response.body
    assert_select ".stat-tile__value", text: "1h 30m"
    assert_select ".stat-tile__sub", text: "2h in total"
    assert_select "a[href='tel:6025550147,12']"

    get ticket_url(ticket)
    assert_select "a[href=?]", client_path(@client), text: "Dana Reyes"
    get tickets_url(client_id: @client.id)
    assert_match "Printer jam", response.body
    assert_no_match "Someone else", response.body
  end

  test "saving details, blanking them, and refusing too much" do
    sign_in users(:agent)
    update(contact_name: "  Dana   Smith ", phone: "", role: "admin", email: "x@example.com")
    @client.reload
    assert_equal [ "Dana Smith", nil, "client", "client-fixture@example.com" ], [ @client.contact_name, @client.phone, @client.role, @client.email ]
    update(phone: "5" * 41)
    assert_response :unprocessable_entity
    assert_nil @client.reload.phone
  end

  test "notes are encrypted in the database" do
    raw = User.connection.select_value("SELECT staff_notes FROM users WHERE id = #{@client.id}")
    assert_no_match "spending", raw
  end

  test "opening a ticket from the page fills in their email" do
    sign_in users(:agent)
    get new_ticket_url(client_id: @client.id)
    assert_select "input[name=client_email][value=?]", @client.email
    sign_out :user
    sign_in users(:employee)
    get new_ticket_url(client_id: @client.id)
    assert_no_match @client.email, response.body
  end

  test "staff accounts have no client page" do
    sign_in users(:agent)
    get client_url(users(:admin))
    assert_response :not_found
  end
end
