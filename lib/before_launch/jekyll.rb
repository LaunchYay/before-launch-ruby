# frozen_string_literal: true

require_relative "command"

module BeforeLaunch
  # Adds `jekyll before-launch`: it reads the folder that `jekyll build` wrote.
  #
  #     group :jekyll_plugins do
  #       gem "before-launch"
  #     end
  class JekyllCommand < Jekyll::Command
    def self.init_with_program(program)
      program.command(:"before-launch") do |c|
        c.syntax "before-launch [options]"
        c.description "Names what visitors would trip over in the built site"
        c.option "config", "--config CONFIG_FILE[,CONFIG_FILE2,...]", Array, "Custom configuration file"
        c.option "destination", "-d", "--destination DESTINATION", "The folder that holds the built site"
        c.option "strict", "--strict", "What somebody has to judge counts as a fault too"
        c.option "github", "--github", "Write annotations for GitHub Actions"
        c.action do |_args, options|
          site = configuration_from_options(options)
          args = [site["destination"]]
          args.unshift("--strict") if options["strict"]
          args.unshift("--github") if options["github"]
          exit Command.new(base: site["baseurl"].to_s).run(args)
        end
      end
    end
  end
end
