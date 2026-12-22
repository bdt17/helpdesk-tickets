require "test_helper"

class ArticleTest < ActiveSupport::TestCase
  setup do
    @wifi = Article.create!(title: "Slow or dropping Wi-Fi", body: "Restart the router and move closer.", category: "Network & Wi-Fi Support", published: true)
    @phishing = Article.create!(title: "How to spot a phishing email", body: "Check the sender address.", category: "Accounts, Access & Security", published: true)
    @draft_wifi = Article.create!(title: "Wi-Fi draft", body: "router router", category: "Getting started")
  end

  test "suggestions match what someone types, title words first" do
    assert_equal [ @wifi ], Article.suggestions_for("My Wi-Fi keeps dropping since this morning").to_a
  end

  test "suggestions never include drafts" do
    assert_not_includes Article.suggestions_for("wi-fi router draft").to_a, @draft_wifi
  end

  test "no suggestions for stopwords only, or unrelated text" do
    assert_empty Article.suggestions_for("please help it is not working")
    assert_empty Article.suggestions_for("printer jammed on the second floor")
  end

  test "blurb drops formatting markers" do
    article = Article.new(body: "Intro\n\n## Steps\n- One")
    assert_equal "Intro Steps One", article.blurb
  end
end
