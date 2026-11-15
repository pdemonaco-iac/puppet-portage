# frozen_string_literal: true

require 'spec_helper'

describe 'portage::makeconf_file' do
  let(:facts) do
    { os: { family: 'Gentoo', name: 'Gentoo', architecture: 'amd64' }, kernel: 'Linux' }
  end
  let(:title) { 'host/make.conf' }
  let(:params) { { root: '/', config: config } }

  context 'with scalar, array, escaped and ${VAR} values' do
    let(:config) do
      {
        'CFLAGS' => ['-O2', '-pipe', '-march=native'],
        'MAKEOPTS' => ['-j8', '-l8'],
        'CXXFLAGS' => ['${CFLAGS}'],
        'GENTOO_MIRRORS' => ['rsync://mirror.example/gentoo', 'https://mirror2.example/gentoo'],
        'EMERGE_DEFAULT_OPTS' => ['--jobs=4', '--usepkg', '--exclude "sys-apps/foo"'],
        'USE' => ['ssl', '-gtk'],
        'FEATURES' => %w[buildpkg -sandbox],
        'USE_ORDER' => %w[env pkg conf],
        'PORTAGE_BINHOST_TTL' => 3600,
        'NOCOLOR' => true,
        'BINPKG_FORMAT' => 'gpkg',
      }
    end

    it do
      is_expected.to contain_file('/etc/portage/make.conf').with(
        ensure: 'file', owner: 'root', group: 'root', mode: '0644',
      ).with_content(<<~'CONF')
        # This file is managed by Puppet. Local changes will be overwritten.
        BINPKG_FORMAT="gpkg"
        CFLAGS="-O2 -pipe -march=native"
        CXXFLAGS="${CFLAGS}"
        EMERGE_DEFAULT_OPTS="--jobs=4 --usepkg --exclude \"sys-apps/foo\""
        FEATURES="buildpkg -sandbox"
        GENTOO_MIRRORS="rsync://mirror.example/gentoo https://mirror2.example/gentoo"
        MAKEOPTS="-j8 -l8"
        NOCOLOR="true"
        PORTAGE_BINHOST_TTL="3600"
        USE="ssl -gtk"
        USE_ORDER="env:pkg:conf"
      CONF
    end
  end

  context 'with the COMMON_FLAGS layout' do
    let(:config) do
      { 'COMMON_FLAGS' => ['-O2', '-pipe'], 'CFLAGS' => ['${COMMON_FLAGS}'], 'CXXFLAGS' => ['${COMMON_FLAGS}'] }
    end

    it 'writes COMMON_FLAGS before the variables referencing it' do
      is_expected.to contain_file('/etc/portage/make.conf').with_content(<<~CONF)
        # This file is managed by Puppet. Local changes will be overwritten.
        COMMON_FLAGS="-O2 -pipe"
        CFLAGS="${COMMON_FLAGS}"
        CXXFLAGS="${COMMON_FLAGS}"
      CONF
    end
  end

  context 'with a chroot root' do
    let(:params) { { root: '/var/lib/portage-targets/stage3', config: config } }

    context 'without -march=native' do
      let(:config) { { 'CFLAGS' => ['-O2', '-march=x86-64-v3'] } }

      it { is_expected.to contain_file('/var/lib/portage-targets/stage3/etc/portage/make.conf') }
    end

    context 'with -march=native in an array' do
      let(:config) { { 'CFLAGS' => ['-O2', '-march=native'] } }

      it { is_expected.to compile.and_raise_error(%r{-march=native}) }
    end

    context 'with -march=native in a string' do
      let(:config) { { 'CXXFLAGS' => ['-O2 -march=native'] } }

      it { is_expected.to compile.and_raise_error(%r{-march=native}) }
    end
  end

  context 'with an unsupported variable name' do
    let(:config) { { 'PORTDIR' => '/var/db/repos/gentoo' } }

    it { is_expected.to compile.and_raise_error(%r{PORTDIR}) }
  end

  context 'with stdlib-typed path and mode values' do
    let(:config) { { 'PKGDIR' => '/var/cache/binpkgs', 'PORTAGE_WORKDIR_MODE' => '0700' } }

    it { is_expected.to contain_file('/etc/portage/make.conf').with_content(%r{^PKGDIR="/var/cache/binpkgs"$}) }
  end

  context 'with USE_EXPAND, COMMON_FLAGS and NINJAJOBS' do
    let(:config) do
      {
        'COMMON_FLAGS' => ['-O2', '-pipe'],
        'CFLAGS' => ['${COMMON_FLAGS}'],
        'CPU_FLAGS_X86' => %w[aes avx2 sse4_1],
        'GRUB_PLATFORMS' => ['efi-64'],
        'VIDEO_CARDS' => ['-*', 'amdgpu', 'radeonsi'],
        'NINJAJOBS' => 9,
      }
    end

    it { is_expected.to contain_file('/etc/portage/make.conf').with_content(%r{^COMMON_FLAGS="-O2 -pipe"$}) }
    it { is_expected.to contain_file('/etc/portage/make.conf').with_content(%r{^CPU_FLAGS_X86="aes avx2 sse4_1"$}) }
    it { is_expected.to contain_file('/etc/portage/make.conf').with_content(%r{^GRUB_PLATFORMS="efi-64"$}) }
    it { is_expected.to contain_file('/etc/portage/make.conf').with_content(%r{^VIDEO_CARDS="-\* amdgpu radeonsi"$}) }
    it { is_expected.to contain_file('/etc/portage/make.conf').with_content(%r{^NINJAJOBS="9"$}) }
  end

  context 'with -march=native in COMMON_FLAGS for a chroot' do
    let(:params) { { root: '/var/lib/portage-targets/stage3', config: { 'COMMON_FLAGS' => ['-march=native'] } } }

    it { is_expected.to compile.and_raise_error(%r{COMMON_FLAGS sets -march=native}) }
  end

  context 'with an invalid USE_EXPAND value' do
    let(:config) { { 'VIDEO_CARDS' => ['amd gpu'] } }

    it { is_expected.to compile.and_raise_error(%r{VIDEO_CARDS}) }
  end

  context 'with APACHE2_MODULES' do
    let(:config) { { 'APACHE2_MODULES' => ['ssl'] } }

    it { is_expected.to compile.and_raise_error(%r{APACHE2_MODULES}) }
  end

  context 'with a relative path' do
    let(:config) { { 'PKGDIR' => 'binpkgs' } }

    it { is_expected.to compile.and_raise_error(%r{PKGDIR}) }
  end

  context 'with a value of the wrong type' do
    let(:config) { { 'USE' => 'ssl -gtk' } }

    it { is_expected.to compile.and_raise_error(%r{USE}) }
  end

  context 'with extra variables' do
    let(:title) { 'host/make.conf' }
    let(:params) { { root: '/', config: { 'MAKEOPTS' => ['-j8'] }, extra: { 'APACHE2_MPMS' => 'prefork', 'APACHE2_MODULES' => 'alias "dir"' } } }

    it do
      is_expected.to contain_file('/etc/portage/make.conf').with_content(<<~CONF)
        # This file is managed by Puppet. Local changes will be overwritten.
        MAKEOPTS="-j8"
        APACHE2_MODULES="alias \\"dir\\""
        APACHE2_MPMS="prefork"
      CONF
    end
  end

  context 'with a key both in config and extra' do
    let(:title) { 'host/make.conf' }
    let(:params) { { root: '/', config: { 'MAKEOPTS' => ['-j8'] }, extra: { 'MAKEOPTS' => '-j2' } } }

    it { is_expected.to compile.and_raise_error(%r{MAKEOPTS is set both in config and in extra}) }
  end
end
