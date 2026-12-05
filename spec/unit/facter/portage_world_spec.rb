# frozen_string_literal: true

require 'spec_helper'

describe 'portage_world' do
  subject(:fact) { Facter.fact(:portage_world) }

  let(:world) { '/var/lib/portage/world' }
  let(:world_sets) { '/var/lib/portage/world_sets' }
  let(:family) { 'Gentoo' }

  before do
    Facter.clear
    allow(Facter).to receive(:value).and_call_original
    allow(Facter).to receive(:value).with(:os).and_return('family' => family)
    allow(File).to receive(:readlines).and_call_original
  end

  after { Facter.clear }

  def stub_file(path, content)
    allow(File).to receive(:readlines).with(path, chomp: true).and_return(content.lines(chomp: true))
  end

  def stub_error(path, error)
    allow(File).to receive(:readlines).with(path, chomp: true).and_raise(error)
  end

  context 'with both files present' do
    before do
      stub_file(world, "www-client/firefox\napp-editors/neovim\n")
      stub_file(world_sets, "@tools-shell\n")
    end

    it 'returns sorted entries' do
      expect(fact.value).to eq(
        'world' => ['app-editors/neovim', 'www-client/firefox'],
        'world_sets' => ['@tools-shell'],
      )
    end
  end

  context 'with comments, blank lines, whitespace and duplicates' do
    before do
      stub_file(world, "# managed\n\n  www-client/firefox  \napp-editors/neovim # editor\n\t\nwww-client/firefox\n")
      stub_file(world_sets, "   \n# none yet\n")
    end

    it 'skips comments and blanks, strips, sorts and dedups' do
      expect(fact.value).to eq(
        'world' => ['app-editors/neovim', 'www-client/firefox'],
        'world_sets' => [],
      )
    end
  end

  context 'with missing files' do
    before do
      stub_error(world, Errno::ENOENT)
      stub_error(world_sets, Errno::ENOENT)
    end

    it { expect(fact.value).to eq('world' => [], 'world_sets' => []) }
  end

  context 'with only world_sets missing' do
    before do
      stub_file(world, "app-editors/neovim\n")
      stub_error(world_sets, Errno::ENOENT)
    end

    it { expect(fact.value).to eq('world' => ['app-editors/neovim'], 'world_sets' => []) }
  end

  context 'with an unreadable file' do
    before do
      stub_file(world, "app-editors/neovim\n")
      stub_error(world_sets, Errno::EACCES)
    end

    it { expect(fact.value).to be_nil }
  end

  context 'when not on Gentoo' do
    let(:family) { 'Debian' }

    it { expect(fact.value).to be_nil }
  end
end
