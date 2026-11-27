# frozen_string_literal: true

# portage_world: the host's world file and world sets (portage(5)), so a build
# host can mirror a consumer's package list into a target chroot.
#
#   { 'world' => ['app-editors/neovim', ...], 'world_sets' => ['@tools-shell', ...] }
#
# A missing file yields [] for its key; any other read error leaves the fact
# unresolved rather than reporting a partial list.
Facter.add(:portage_world) do
  confine { Facter.value(:os)&.dig('family') == 'Gentoo' }

  files = {
    'world' => '/var/lib/portage/world',
    'world_sets' => '/var/lib/portage/world_sets',
  }

  read_entries = lambda do |path|
    File.readlines(path, chomp: true)
        .map { |line| line.sub(%r{#.*}, '').strip }
        .reject(&:empty?)
        .uniq
        .sort
  rescue Errno::ENOENT
    []
  end

  setcode do
    files.transform_values { |path| read_entries.call(path) }
  rescue SystemCallError, IOError => e
    Facter.debug("portage_world: #{e.message}")
    nil
  end
end
