# frozen_string_literal: true

require 'open3'
require 'spec_helper'

SIGNING_FPR = 'B72973F05D174CE284F8E7B050073307957A3765'
SIGNING_PUBLIC_KEY = "-----BEGIN PGP PUBLIC KEY BLOCK-----\n\npublicpublic\n-----END PGP PUBLIC KEY BLOCK-----\n"
OTHER_FPR = '0123456789ABCDEF0123456789ABCDEF01234567'
OTHER_PUBLIC_KEY = "-----BEGIN PGP PUBLIC KEY BLOCK-----\n\nother\n-----END PGP PUBLIC KEY BLOCK-----\n"

describe 'portage::buildhost' do
  let(:facts) do
    {
      os: { name: 'Gentoo', family: 'Gentoo', architecture: 'amd64', hardware: 'x86_64', release: { full: 'rolling', major: 'rolling' } },
      kernel: 'Linux',
      networking: { fqdn: 'buildhost.example.org', hostname: 'buildhost', domain: 'example.org', ip: '192.0.2.10' },
    }
  end
  let(:targets) do
    {
      'desktop' => { 'profile' => { 'path' => 'default/linux/amd64/23.0/desktop/systemd' }, 'make_conf' => { 'MAKEOPTS' => ['-j8'] } },
      'server' => { 'make_conf' => { 'FEATURES' => ['buildpkg'] }, 'binrepos' => { 'extra' => { 'sync_uri' => 'https://binhost.example.org/x' } } },
    }
  end
  let(:params) { { targets: targets, signing: false } }
  let(:wrapper) { catalogue.resource('File', '/usr/local/sbin/target-emerge')[:content] }

  context 'without targets' do
    let(:params) { {} }

    it { is_expected.to compile.with_all_deps }
    it { is_expected.to contain_file('/usr/local/sbin/target-emerge').with(ensure: 'file', mode: '0755', owner: 'root') }
    it { is_expected.to contain_file('/usr/local/sbin/target-shell').with(ensure: 'file', mode: '0755', owner: 'root') }
    it { is_expected.not_to contain_class('portage::buildhost::signing') }
    it { is_expected.to contain_class('portage::buildhost::publish').with(targets: [], target_emerge: '/usr/local/sbin/target-emerge') }
  end

  context 'with a targets hash' do
    it { is_expected.to compile.with_all_deps }
    it { is_expected.to contain_portage__target('desktop').with_root('/var/lib/portage-targets/desktop') }
    it { is_expected.to contain_portage__target('server').with_root('/var/lib/portage-targets/server') }
    it { is_expected.to contain_portage__profile('desktop/profile').with_root('/var/lib/portage-targets/desktop') }
    it { is_expected.to contain_file('/var/lib/portage-targets/desktop/etc/portage/make.conf').with_content(%r{^FEATURES="getbinpkg buildpkg"$}).with_content(%r{^MAKEOPTS="-j8"$}) }
    it { is_expected.to contain_file('/var/lib/portage-targets/server/etc/portage/make.conf').with_content(%r{^FEATURES="buildpkg"$}) }
    it { is_expected.to contain_portage__makeconf_file('desktop/make.conf').with_root('/var/lib/portage-targets/desktop') }
    it { is_expected.to contain_portage__makeconf_file('server/make.conf').with_root('/var/lib/portage-targets/server') }

    %w[desktop server].each do |name|
      it { is_expected.to contain_file("/var/lib/portage-targets/#{name}/etc/portage").with(ensure: 'directory', mode: '0755') }
      it { is_expected.to contain_file("/var/lib/portage-targets/#{name}/etc/portage/binrepos.conf").with(ensure: 'directory', purge: true) }
      it { is_expected.to contain_portage__managed_dir("/var/lib/portage-targets/#{name}/etc/portage/binrepos.conf") }
      it { is_expected.to contain_portage__binrepo("#{name}/upstream").with_root("/var/lib/portage-targets/#{name}") }
    end

    it { is_expected.to contain_portage__binrepo('server/extra').with(root: '/var/lib/portage-targets/server', sync_uri: 'https://binhost.example.org/x') }
    it { is_expected.to contain_file('/var/lib/portage-targets/desktop/etc/portage/make.profile').with_target('../../var/db/repos/gentoo/profiles/default/linux/amd64/23.0/desktop/systemd') }

    it 'adds the upstream binrepo with signature verification to every target' do
      %w[desktop server].each do |name|
        is_expected.to contain_file("/var/lib/portage-targets/#{name}/etc/portage/binrepos.conf/upstream.conf")
          .with_content(%r{^sync-uri = https://distfiles.gentoo.org/releases/amd64/binpackages/23.0/x86-64-v3/$})
          .with_content(%r{^priority = 1$})
          .with_content(%r{^verify-signature = yes$})
      end
    end

    it { is_expected.to contain_file('/var/lib/portage-targets/server/etc/portage/binrepos.conf/extra.conf') }
    it { is_expected.not_to contain_file('/var/lib/portage-targets/desktop/etc/portage/binrepos.conf/extra.conf') }
    it { is_expected.to contain_file('/var/cache/portage-targets').with(ensure: 'directory') }
    it { is_expected.to contain_file('/var/cache/portage-targets/desktop').with(ensure: 'directory') }
    it { is_expected.to contain_file('/var/cache/portage-targets/server').with(ensure: 'directory') }
    it { is_expected.to contain_class('portage::buildhost::publish').with_targets(%w[desktop server]) }
    it { is_expected.to contain_file('/usr/local/sbin/portage-publish').with_content(%r{^targets=\(desktop server\)$}) }
    it { is_expected.to contain_file('/srv/binhost/desktop') }
    it { is_expected.to contain_class('portage::buildhost::mirror').with(repos: ['gentoo'], mirror_dir: '/srv/portage-mirror') }
    it { is_expected.to contain_service('rsyncd').with(ensure: 'running', enable: true) }
    it { is_expected.to contain_class('portage::buildhost::binhost').with(binhost_dir: '/srv/binhost', pkgdir_root: '/var/cache/portage-targets') }
    it { is_expected.to contain_file('/etc/lighttpd/lighttpd.conf').with_content(%r{^server.document-root = "/srv/binhost"$}) }
  end

  context 'without publish' do
    let(:params) { { targets: targets, signing: false, publish: false } }

    it { is_expected.to compile.with_all_deps }
    it { is_expected.not_to contain_class('portage::buildhost::publish') }
    it { is_expected.not_to contain_file('/usr/local/sbin/portage-publish') }
    it { is_expected.to contain_class('portage::buildhost::mirror').with_repos(['gentoo']) }
  end

  context 'without binhost' do
    let(:params) { { targets: targets, signing: false, binhost: false } }

    it { is_expected.to compile.with_all_deps }
    it { is_expected.not_to contain_class('portage::buildhost::binhost') }
    it { is_expected.not_to contain_package('www-servers/lighttpd') }
  end

  context 'without mirror' do
    let(:params) { { targets: targets, signing: false, mirror: false } }

    it { is_expected.to compile.with_all_deps }
    it { is_expected.not_to contain_class('portage::buildhost::mirror') }
    it { is_expected.not_to contain_service('rsyncd') }
  end

  context 'with a custom upstream_binrepo' do
    let(:params) { super().merge(upstream_binrepo: { 'sync_uri' => 'https://mirror.example.org/binpkgs', 'verify_signature' => false }) }

    it { is_expected.to contain_file('/var/lib/portage-targets/desktop/etc/portage/binrepos.conf/upstream.conf').with_content(%r{^verify-signature = no$}) }
  end

  context 'with signing' do
    let(:hiera_config) { 'spec/hiera_buildhost_signing.yaml' }
    let(:params) { { targets: targets } }

    it { is_expected.to compile.with_all_deps }
    it { is_expected.to contain_class('portage::buildhost::signing').with_roots(['/var/lib/portage-targets/desktop', '/var/lib/portage-targets/server']) }
    it { is_expected.to contain_file('/var/lib/portage-targets/desktop/etc/portage/binpkg-signing/signing-key.asc').with_mode('0600') }
    it { is_expected.to contain_file('/var/lib/portage-targets/server/etc/portage/binpkg-signing/signing-key.asc').with_mode('0600') }

    %w[desktop server].each do |name|
      it { is_expected.to contain_file("/var/lib/portage-targets/#{name}/etc/portage/binpkg-signing").with(ensure: 'directory', mode: '0700') }
      it { is_expected.to contain_file("/var/lib/portage-targets/#{name}/etc/portage/binpkg-signing/signing-key.pub.asc").with(ensure: 'file', mode: '0644') }

      it do
        is_expected.to contain_exec("import binpkg signing key into /var/lib/portage-targets/#{name}")
          .that_requires("File[/var/lib/portage-targets/#{name}/etc/portage/binpkg-signing/signing-key.asc]")
      end
    end

    it 'adds the signing settings to every target' do
      %w[desktop server].each do |name|
        is_expected.to contain_file("/var/lib/portage-targets/#{name}/etc/portage/make.conf")
          .with_content(%r{^BINPKG_GPG_SIGNING_GPG_HOME="/etc/portage/binpkg-signing"$})
          .with_content(%r{^BINPKG_GPG_SIGNING_KEY="0xb72973f05d174ce284f8e7b050073307957a3765!"$})
      end
    end

    it { is_expected.to contain_file('/var/lib/portage-targets/desktop/etc/portage/make.conf').with_content(%r{^FEATURES="getbinpkg buildpkg binpkg-signing"$}) }

    %w[desktop server].each do |name|
      it { is_expected.to contain_portage__target(name).with_binhost_keys('buildhost-signing' => { 'fingerprint' => SIGNING_FPR, 'public_key' => SIGNING_PUBLIC_KEY }) }
      it { is_expected.to contain_file("/var/lib/portage-targets/#{name}/etc/portage/binhost-keys/buildhost-signing.asc").with_content(SIGNING_PUBLIC_KEY) }

      it do
        is_expected.to contain_exec("import binhost key #{SIGNING_FPR} into /var/lib/portage-targets/#{name}")
          .that_requires("Exec[getuto /var/lib/portage-targets/#{name}]")
      end
    end

    context 'with a target that sets its own binhost_keys' do
      let(:targets) do
        super().merge(
          'desktop' => { 'binhost_keys' => { 'extra' => { 'fingerprint' => OTHER_FPR, 'public_key' => OTHER_PUBLIC_KEY } } },
          'server' => { 'binhost_keys' => { 'buildhost-signing' => { 'fingerprint' => OTHER_FPR, 'public_key' => OTHER_PUBLIC_KEY } } },
        )
      end

      it { is_expected.to compile.with_all_deps }

      it do
        is_expected.to contain_portage__target('desktop').with_binhost_keys(
          'buildhost-signing' => { 'fingerprint' => SIGNING_FPR, 'public_key' => SIGNING_PUBLIC_KEY },
          'extra' => { 'fingerprint' => OTHER_FPR, 'public_key' => OTHER_PUBLIC_KEY },
        )
      end

      it { is_expected.to contain_portage__target('server').with_binhost_keys('buildhost-signing' => { 'fingerprint' => OTHER_FPR, 'public_key' => OTHER_PUBLIC_KEY }) }
      it { is_expected.not_to contain_exec("import binhost key #{SIGNING_FPR} into /var/lib/portage-targets/server") }
    end

    context 'with a 16-hex key_id' do
      let(:hiera_config) { 'spec/hiera_buildhost_signing_long_id.yaml' }

      it { is_expected.to compile.and_raise_error(%r{key_id must be the full 40-hex fingerprint}) }
    end
  end

  context 'without signing' do
    it { is_expected.to contain_portage__target('desktop').with_binhost_keys({}) }
    it { is_expected.not_to contain_file('/var/lib/portage-targets/desktop/etc/portage/binhost-keys/buildhost-signing.asc') }
  end

  context 'with a target name that is not a valid chroot name' do
    let(:params) { { targets: { '../etc' => {} }, signing: false } }

    it { is_expected.to compile.and_raise_error(%r{targets}) }
  end

  describe 'target-emerge wrapper' do
    let(:params) { { targets: targets, signing: false, distfiles_dir: '/srv/distfiles', pkgdir_root: '/srv/pkgdirs' } }

    it { expect(wrapper).to start_with("#!/bin/bash\n") }
    it { expect(wrapper).to include("targets_dir=/var/lib/portage-targets\n") }
    it { expect(wrapper).to include("distfiles_dir=/srv/distfiles\n") }
    it { expect(wrapper).to include("pkgdir_root=/srv/pkgdirs\n") }
    it { expect(wrapper).to match(%r{^fs proc defaults "\$\{root\}/proc"$}) }
    it { expect(wrapper).to match(%r{^fs tmpfs mode=0755,nosuid,nodev "\$\{root\}/run"$}) }
    it { expect(wrapper).to include('mount -t "$type" -o "$opts" "$type" "$dest"') }
    it { expect(wrapper).to include('is_mounted "$dest" && return') }
    it { expect(wrapper).to include('findmnt --mountpoint "$1"') }
    it { expect(wrapper).to include('exec 9>"/run/lock/portage-target-${target}.lock"') }
    it { expect(wrapper).to match(%r{^flock -u 9$}) }
    it { expect(wrapper).to include('if pid=$(in_use); then') }
    it { expect(wrapper).to include('readlink "${proc}/root"') }
    it { expect(wrapper).not_to include('--keep-mounts') }
    it { expect(wrapper).to match(%r{^mkdir -p "\$\{root\}/run/lock"$}) }
    it { expect(wrapper).not_to include('bind /run') }
    it { expect(wrapper).to include('bind /sys "${root}/sys"') }
    it { expect(wrapper).to include('bind /dev "${root}/dev"') }
    it { expect(wrapper).to include('bind "$repos_dir" "${root}${repos_dir}" ro') }
    it { expect(wrapper).to include('bind "$distfiles_dir" "${root}/var/cache/distfiles"') }
    it { expect(wrapper).to include('bind "$pkgdir" "${root}/var/cache/binpkgs"') }
    it { expect(wrapper).to include('mount -o remount,bind,ro "$dest"') }
    it { expect(wrapper).to include('trap cleanup EXIT') }
    it { expect(wrapper).to include('umount -R') }
    it { expect(wrapper).to include('chroot "$root" /usr/bin/emerge "$@" 9>&-') }
    it { is_expected.not_to contain_mount('/var/lib/portage-targets/desktop/proc') }
    it { is_expected.to contain_file('/srv/pkgdirs').with(ensure: 'directory') }
    it { is_expected.to contain_file('/srv/pkgdirs/desktop').with(ensure: 'directory') }
    it { is_expected.to contain_file('/srv/pkgdirs/server').with(ensure: 'directory') }

    it 'is valid bash' do
      _out, err, status = Open3.capture3('bash', '-n', stdin_data: wrapper)
      expect(status).to be_success, err
    end
  end

  describe 'target-shell wrapper' do
    let(:params) { { targets: targets, signing: false, pkgdir_root: '/srv/pkgdirs' } }
    let(:shell_wrapper) { catalogue.resource('File', '/usr/local/sbin/target-shell')[:content] }

    it { expect(shell_wrapper).to include('# Usage: target-shell [-k|--keep-mounts] <target> [command [arguments]]') }
    it { expect(shell_wrapper).to include("pkgdir_root=/srv/pkgdirs\n") }
    it { expect(shell_wrapper).to include('bind "$repos_dir" "${root}${repos_dir}" ro') }
    it { expect(shell_wrapper).to match(%r{^fs tmpfs mode=0755,nosuid,nodev "\$\{root\}/run"$}) }
    it { expect(shell_wrapper).to include('-k | --keep-mounts) keep_mounts=true; shift ;;') }
    it { expect(shell_wrapper).to include('if [[ $keep_mounts == true ]]; then') }
    it { expect(shell_wrapper).to include('trap cleanup EXIT') }
    it { expect(shell_wrapper).to include('chroot "$root" "$@" 9>&-') }
    it { expect(shell_wrapper).to include('/bin/bash --rcfile /run/target-shell.rc -i 9>&-') }
    it { expect(shell_wrapper).to include('PS1="(target:${target}) \${PS1}"') }
    it { expect(shell_wrapper).not_to include('/usr/bin/emerge "$@"') }
    it { expect(wrapper).not_to include('target-shell') }

    it 'is valid bash' do
      _out, err, status = Open3.capture3('bash', '-n', stdin_data: shell_wrapper)
      expect(status).to be_success, err
    end
  end

  describe 'without the wrappers' do
    let(:params) { { targets: targets, signing: false, manage_wrapper: false } }

    it { is_expected.not_to contain_file('/usr/local/sbin/target-emerge') }
    it { is_expected.not_to contain_file('/usr/local/sbin/target-shell') }
  end
end
