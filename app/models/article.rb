# Public help-center articles at /help (see ArticlesController). Staff
# write them from the site; only published ones are visible to everyone
# else and listed in the sitemap. Each one is another page search engines
# can index, and the new-ticket form points clients here first, so common
# questions get answered without a ticket.
#
# body is plain text with a tiny bit of structure (see
# ArticlesHelper#article_body): blank lines split paragraphs, "## " starts
# a heading and "- " lines become a bulleted list. No HTML is ever
# rendered from it.
class Article < ApplicationRecord
  CATEGORIES = [ "Getting started", *ServicePage::ALL.map(&:name) ].freeze

  validates :title, presence: true, length: { maximum: 150 }
  validates :body, presence: true, length: { maximum: 50_000 }
  validates :summary, length: { maximum: 300 }
  validates :category, inclusion: { in: CATEGORIES }
  validates :slug, presence: true, uniqueness: true,
                   format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/, message: "can only use lowercase letters, numbers and dashes" }

  before_validation :default_slug

  scope :published, -> { where(published: true) }

  # The saved slug, so a form re-rendered after a failed slug change still
  # submits to the article's current address.
  def to_param
    slug_in_database || slug
  end

  SUGGESTION_STOPWORDS = %w[
    the and for are but not you your our with this that have has was were
    can cant can't wont won't dont don't its it's from they them when what
    how why who all any get got just now one out too very will would could
    should there their here into onto about after before again also been
    being does doing did had having off only over same some such than then
    these those through under until while each few more most other own
    please help issue problem working work isn't doesn't anymore today
  ].to_set.freeze

  # Published articles that look relevant to what someone is typing into
  # a new ticket (see ArticlesController#suggest). Plain word overlap, title
  # words counting triple - the help center is a few dozen articles at most,
  # so scoring them in Ruby is cheap and needs no search index.
  def self.suggestions_for(text, limit: 3)
    words = text.to_s.downcase.scan(/[a-z0-9][a-z0-9'-]+/).reject { |w| w.length < 3 || SUGGESTION_STOPWORDS.include?(w) }.uniq
    return none if words.empty?

    scored = published.map do |article|
      title = article.title.downcase
      body = "#{article.summary} #{article.body}".downcase
      score = words.sum { |w| (title.include?(w) ? 3 : 0) + (body.include?(w) ? 1 : 0) }
      [ article, score ]
    end
    scored.select { |_, score| score >= 2 }.sort_by { |article, score| [ -score, article.title ] }.first(limit).map(&:first)
  end

  # Used for meta descriptions and listings, so the "## " / "- " markers
  # from the body (see ArticlesHelper) are dropped rather than shown.
  def blurb
    summary.presence || body.to_s.gsub(/^\s*(## |- )/, "").squish.truncate(160)
  end

  private

  def default_slug
    self.slug = title.to_s.parameterize if slug.blank?
  end
end
