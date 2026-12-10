# frozen_string_literal: true

# Fails if Sorbet reads a file outside lib/ and sorbet/rbi/. sorbet/config gives Sorbet the whole
# repository (`--dir=.`, the LSP accepts one input directory) and ignores the other folders, so a
# new folder with Ruby files must be added to the ignores.
#
#   BUNDLE_GEMFILE=typecheck/Gemfile bundle exec ruby typecheck/check_inputs.rb

require 'json'
require 'open3'

ALLOWED = %w[lib/ sorbet/rbi/].freeze

Dir.chdir(File.expand_path('..', __dir__))
out, err, status = Open3.capture3('srb', 'tc', '--print=file-table-json')
abort "srb tc --print=file-table-json failed:\n#{err}" unless status.success?

paths = JSON.parse(out).fetch('files').map { |file| file.fetch('path') }
# Sorbet's own payload (core and stdlib RBIs) has https:// paths.
extra = paths.reject { |path| path.start_with?('https://') }
             .map { |path| path.delete_prefix('./') }
             .reject { |path| ALLOWED.any? { |dir| path.start_with?(dir) } }

exit if extra.empty?

warn 'Sorbet reads files outside lib/ and sorbet/rbi/. Add their folders to the --ignore list of sorbet/config:'
extra.sort.each { |path| warn "  #{path}" }
exit 1
