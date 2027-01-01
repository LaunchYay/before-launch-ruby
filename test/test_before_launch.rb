# frozen_string_literal: true

require "minitest/autorun"
require "stringio"
require "tmpdir"
require_relative "../lib/before_launch/command"

class TestBeforeLaunch < Minitest::Test
  SITE = File.expand_path("site", __dir__)

  def whats(html)
    BeforeLaunch.check(html).map(&:what)
  end

  def run_command(*args)
    out = StringIO.new
    err = StringIO.new
    [BeforeLaunch::Command.new(out: out, err: err).run(args), out.string, err.string]
  end

  def test_every_mistake_is_named_at_its_place
    found = BeforeLaunch.check_file("#{SITE}/index.html", root: SITE).map(&:to_a)
    want = [
      [:look, "no lang on <html>: a screen reader guesses the language", 2, 1],
      [:mend, "no meta description: a search engine picks a sentence itself", 3, 1],
      [:mend, "no viewport: a phone shows the wide page made small", 3, 1],
      [:mend, "the title is still a default: Vite App", 4, 3],
      [:mend, "noindex: search engines leave this page out", 5, 3],
      [:mend, "og:image has to be a whole address, with https: /share.png", 6, 3],
      [:mend, "this address works on your own computer only: http://localhost:3000/", 7, 3],
      [:look, "2 h1 on this page", 11, 3],
      [:mend, "left over: Lorem ipsum", 13, 6],
      [:mend, "nothing stands at gone.html#x", 14, 84],
      [:mend, "nothing stands at /img/", 14, 115],
      [:look, "a link that leads nowhere", 15, 3],
      [:mend, "nothing stands at img/b.png", 16, 32],
      [:look, 'a picture without alt: write what it shows, or alt="" when it is decoration', 16, 32],
      [:look, "an address of a preview or test site: https://my-app.vercel.app/x", 19, 3]
    ]
    assert_equal want, found
  end

  def test_a_folder_gives_its_pages_in_order
    found = BeforeLaunch.check_folder(SITE).map { |page| [page.path.delete_prefix("#{SITE}/"), page.findings.length] }
    assert_equal [["_nav.html", 1], ["about.html", 0], ["good.html", 0], ["index.html", 15], ["blog/index.html", 0]], found
  end

  def test_broken_html
    ["", "<", "</", "<a", "<a href", "<a href=", '<a href="', "<html><head><title>", "<p <b>>", "<!--", "<!-->", "<!", "<a / b>",
     "</script></svg>", "\uFEFF<!-- -->", "a < b && c > d", "<é>", "<a href=é>é</a>", "<script>", "<svg><svg></svg>", "%",
     "\xFF<p>\xC3", "<a href='%'>", "<a href='%00'>", "<title></title>", "<script></script>", "<a =>x</a>"].each { |text| whats(text) }
    assert_equal ["left over: TODO"], whats("<svg/><p>TODO</p>")
    assert_equal ["left over: TODO"], whats("1 < 2 <p>TODO</p>")
    assert_empty whats("<svg><svg></svg>TODO</svg><!-- TODO --><script>'</b> TODO'</script>")
    assert_empty whats('<a href="gone.html">x</a><img src="/b.png" alt="">')
  end

  def test_letters_are_counted_and_not_bytes
    assert_equal [2, 7], BeforeLaunch.check("<p>é</p>\n<p>éé TODO</p>")[0].to_a.last(2)
    assert_empty whats("<p>todo lo que</p>")
    assert_equal :mend, BeforeLaunch.check("<p>LOREM IPSUM</p>")[0].level
  end

  def test_what_a_template_fills_in_is_left_alone
    assert_equal ["words of an example: Your company here"],
                 whats('<a href="{{ url }}">x</a><img src="<%= x %>" alt=""><p>Hi {{ name }}, Your company here</p>')
    assert_empty whats('<html><head><meta http-equiv="Refresh" content="0; url=/new"></head></html>')
  end

  def test_attributes_in_every_way_they_are_written
    assert_equal ["this address works on your own computer only: http://localhost/", "a link that leads nowhere", "a link that leads nowhere"],
                 whats("<A HREF=http://localhost/>x</A><a href = '#' >y</a><a href>z</a><img alt src=x>")
  end

  def test_a_site_in_a_folder_of_its_domain
    Dir.mktmpdir do |root|
      File.write("#{root}/a b.html", "")
      File.write("#{root}/index.html", '<a href="/blog/a%20b.html">1</a><a href="/blog">2</a><a href="/blog/no">3</a><a href="/shop">4</a>')
      assert_equal ["nothing stands at /blog/no"], BeforeLaunch.check_file("#{root}/index.html", root: root, base: "/blog/").map(&:what)
      assert_equal 1, run_command("--base", "/blog", root)[0]
    end
  end

  def test_the_command
    code, out, = run_command(SITE)
    assert_equal 1, code
    assert_includes out, "  4:3  MEND  the title is still a default: Vite App\n"
    assert out.end_with?("5 pages read, 11 to mend, 5 to look at.\n")
    assert_equal [0, "1 page read, 0 to mend, 0 to look at.\n", ""], run_command("#{SITE}/good.html")
    assert_includes run_command("--github", SITE)[1], "index.html,line=5,col=3::noindex: search engines leave this page out\n"
    assert_equal [2, 2, 2, 0], [["nowhere"], [], ["--what"], ["--help"]].map { |args| run_command(*args)[0] }
  end

  def test_a_layout_is_told_once
    Dir.mktmpdir do |root|
      assert_equal 2, run_command(root)[0]
      5.times { |n| File.write("#{root}/#{n}.html", '<a href="#">x</a>') }
      code, out, = run_command(root)
      assert_equal 0, code
      assert_includes out, "On 5 pages: look  a link that leads nowhere\n  such as #{root}/0.html\n"
      assert_equal 1, run_command("--strict", root)[0]
    end
  end
end
