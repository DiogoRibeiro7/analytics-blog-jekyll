# frozen_string_literal: true

require_relative "test_helper"
require "nokogiri"
require "uri"

# Google accepts an omitted item on the last breadcrumb, not a title as its
# URL. Nonfinal structured items must refer to actual navigation destinations.
class BreadcrumbStructuredDataTest < Minitest::Test
  LIST = '.breadcrumbs__list[itemtype="https://schema.org/BreadcrumbList"]'
  ITEM = '[itemprop="itemListElement"]'
  ROOT = "https://example.org/docs"

  def test_post_with_category_archive
    trail = breadcrumb(archive: true)
    items = trail.css(ITEM)

    assert_equal %w[1 2 3 4], positions(items)
    assert_equal ["Home", "Blog", "statistics", "Example post"], names(items)
    assert_urls items, ["#{ROOT}/", "#{ROOT}/blog/", "#{ROOT}/categories/#statistics"]
    assert_current items.last
  end

  def test_post_without_category_archive
    trail = breadcrumb(archive: false)
    items = trail.css(ITEM)

    assert_equal %w[1 2 3], positions(items)
    assert_equal ["Home", "Blog", "Example post"], names(items)
    assert_urls items, ["#{ROOT}/", "#{ROOT}/blog/"]
    assert_current items.last

    # Keep the unlinked category visible but outside the structured list.
    label = trail.css("li").find { |node| node.at_css("span")&.text&.strip == "statistics" }
    refute_nil label
    assert_nil label["itemprop"]
    assert_empty label.css("[itemprop]")
    assert_nil label.at_css("a")
  end

  def test_unknown_collection_does_not_skip_a_position
    trail = fixture(archive: false).html("research/note/index.html").at_css(LIST)
    refute_nil trail
    items = trail.css(ITEM)

    assert_equal %w[1 2], positions(items)
    assert_equal ["Home", "Research note"], names(items)
    assert_urls items, ["#{ROOT}/"]
    assert_current items.last, title: "Research note"
  end

  private

  def breadcrumb(archive:)
    trail = fixture(archive: archive).html("example/index.html").at_css(LIST)
    refute_nil trail
    trail
  end

  def fixture(archive:)
    TestSite.build(baseurl: "/docs", category_archive: { "path" => "/categories/" },
                   collections: { "research" => { "output" => true, "permalink" => "/research/:name/" } }) do |source|
      source.theme("_includes/components/breadcrumbs.html", "_data/i18n")
      source.layout("breadcrumb", "{% include components/breadcrumbs.html %}{{ content }}")
      front = {
        "layout" => "breadcrumb", "title" => "Example post",
        "categories" => ["statistics"], "permalink" => "/example/"
      }
      source.post("2024-01-01-example", "Body.", front)
      source.document("research", "note", "Body.", { "layout" => "breadcrumb", "title" => "Research note" })
      if archive
        source.page("categories/index.html", "Categories.", { "title" => "Categories", "permalink" => "/categories/" })
      end
    end
  end

  def positions(items)
    items.map { |item| item.at_css('meta[itemprop="position"]')["content"] }
  end

  def names(items)
    items.map { |item| item.at_css('[itemprop="name"]').text.strip }
  end

  def assert_urls(items, expected)
    urls = items.to_a[0...-1].map do |item|
      link = item.at_css('a[itemprop="item"]')
      refute_nil link, "Every nonfinal breadcrumb needs a URL"
      url = URI.parse(link["href"])
      assert_includes %w[http https], url.scheme
      refute_empty url.host.to_s
      link["href"]
    end
    assert_equal expected, urls
  end

  def assert_current(item, title: "Example post")
    assert_equal "page", item["aria-current"]
    assert_equal title, item.at_css('.breadcrumbs__current[itemprop="name"]').text.strip
    assert_empty item.css('[itemprop="item"]'), "Do not interpret the current title as a URL"
  end
end
