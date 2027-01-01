# before-launch for Ruby

Reads the pages that Jekyll, Bridgetown, Middleman or Rails built and names what a visitor, a chat app or a search engine would trip over, each with its line. It needs no other gems, and nothing goes over the network.

```
$ gem install before-launch
$ before-launch _site
_site/index.html
  4:3  MEND  the title is still a default: Your awesome title
  5:3  MEND  noindex: search engines leave this page out
  7:3  MEND  this address works on your own computer only: http://localhost:4000/
  14:84  MEND  nothing stands at gone.html#x
  15:3  look  a link that leads nowhere
  ...

5 pages read, 11 to mend, 5 to look at.
```

`MEND` hurts a launch, `look` needs your judgment. It only reads.

## With Jekyll

```ruby
group :jekyll_plugins do
  gem "before-launch"
end
```

Then `bundle exec jekyll build && bundle exec jekyll before-launch`. It takes the folder and the `baseurl` from `_config.yml`. Build with `JEKYLL_ENV=production`, or Jekyll itself writes `http://localhost:4000` into the addresses.

## What it names

- a title that is missing or still a default, no description, no `og:image` or one that isn't a whole address, no viewport
- `noindex` that was meant for the test site
- addresses that work on your own computer only, and those of a preview site
- links and pictures whose file isn't there; links that begin with `/` count from the folder you give
- lorem ipsum, `TODO`, `Your company here`
- links that lead nowhere, pictures without `alt`, no `lang`, no `h1` or several

What a template still has to fill in, such as `{{ url }}`, is left alone. Words inside a script or an SVG are skipped. What stands in more than three pages comes from their layout, so the command tells it once. Does the site live in a folder of its domain, say so: `--base /blog`.

It doesn't open links to other sites; [html-proofer](https://github.com/gjtorikian/html-proofer) does.

## In a test

```ruby
require "before-launch"

BeforeLaunch.check_folder("_site").each do |page|
  assert_empty page.findings.select(&:mend?), page.path
end
```

`BeforeLaunch.check(html)` takes the text of one page and touches no file.

## In a workflow

It ends with 1 when there is something to mend, with `--strict` also when there is something to look at. `--github` writes the findings as annotations of GitHub Actions.

Made by the [LaunchYay](https://launchyay.com) team, with the help of an AI agent. The same check for a page that is online: [launchyay.com/check](https://launchyay.com/check).

MIT
