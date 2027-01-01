# frozen_string_literal: true

require_relative "lib/before_launch/version"

Gem::Specification.new do |spec|
  spec.name = "before-launch"
  spec.version = BeforeLaunch::VERSION
  spec.authors = ["LaunchYay"]
  spec.email = ["directory@launchyay.com"]
  spec.summary = "Names what visitors, chat apps and search engines would trip over in the pages of a built site."
  spec.description = "Reads the HTML that Jekyll, Bridgetown, Middleman or Rails wrote and names, each with its line: a noindex " \
                     "left from the test site, links to localhost, files that aren't there, a default title, no share picture, " \
                     "lorem ipsum. As a command, as `jekyll before-launch`, and as a library for a test. No other gems, no network."
  spec.homepage = "https://launchyay.com/check"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.0"
  spec.metadata = {
    "homepage_uri" => spec.homepage,
    "source_code_uri" => "https://github.com/LaunchYay/before-launch-ruby",
    "documentation_uri" => "https://github.com/LaunchYay/before-launch-ruby#readme",
    "bug_tracker_uri" => "https://github.com/LaunchYay/before-launch-ruby/issues"
  }
  spec.files = Dir["lib/**/*.rb"] + [".yardopts", "README.md", "LICENSE", "exe/before-launch"]
  spec.bindir = "exe"
  spec.executables = ["before-launch"]
end
