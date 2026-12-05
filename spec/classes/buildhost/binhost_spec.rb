# frozen_string_literal: true

require 'spec_helper'

describe 'portage::buildhost::binhost' do
  let(:facts) do
    {
      os: { name: 'Gentoo', family: 'Gentoo', architecture: 'amd64', hardware: 'x86_64', release: { full: 'rolling', major: 'rolling' } },
      kernel: 'Linux',
      networking: { fqdn: 'buildhost.example.org', hostname: 'buildhost', domain: 'example.org', ip: '192.0.2.10' },
    }
  end

  let(:lighttpd_conf) { '/etc/lighttpd/lighttpd.conf' }
  let(:apache_conf) { '/etc/apache2/vhosts.d/50_portage-binhost.conf' }
  let(:ssl_params) { { ssl: true, ssl_cert: '/etc/ssl/binhost.crt', ssl_key: '/etc/ssl/binhost.key' } }

  def content(path)
    catalogue.resource('File', path)[:content]
  end

  it 'does not take over the published directory from portage::buildhost::publish' do
    is_expected.not_to contain_file('/srv/binhost')
  end

  context 'with lighttpd (default)' do
    it { is_expected.to compile.with_all_deps }
    it { is_expected.to contain_package('www-servers/lighttpd').with(ensure: 'installed').that_comes_before("File[#{lighttpd_conf}]") }
    it { is_expected.to contain_service('lighttpd').with(ensure: 'running', enable: true).that_subscribes_to("File[#{lighttpd_conf}]") }
    it { is_expected.not_to contain_package('www-servers/apache') }

    it 'validates the whole config before installing it' do
      is_expected.to contain_file(lighttpd_conf).with(owner: 'root', group: 'root', mode: '0644', validate_cmd: '/usr/sbin/lighttpd -tt -f %')
    end

    it 'serves plain HTTP from the published directory only' do
      expect(content(lighttpd_conf)).to eq(<<~CONF)
        # Managed by Puppet (portage::buildhost::binhost)
        var.basedir  = "/var/www/localhost"
        var.logdir   = "/var/log/lighttpd"
        var.statedir = "/var/lib/lighttpd"

        server.modules = ( "mod_access", "mod_accesslog" )
        include "/etc/lighttpd/mime.conf"

        server.username      = "lighttpd"
        server.groupname     = "lighttpd"
        server.pid-file      = "/run/lighttpd.pid"
        server.errorlog      = var.logdir + "/error.log"
        accesslog.filename   = var.logdir + "/access.log"
        server.port          = 80
        server.document-root = "/srv/binhost"
        server.follow-symlink = "enable"
        dir-listing.activate = "disable"
      CONF
    end

    context 'with ssl and the redirect' do
      let(:params) { ssl_params }

      it { is_expected.to compile.with_all_deps }

      it do
        c = content(lighttpd_conf)
        expect(c).to include('server.modules = ( "mod_access", "mod_redirect", "mod_openssl", "mod_accesslog" )')
        expect(c).to match(%r{^server.port          = 80$})
        expect(c).to include(<<~SSL)
          $SERVER["socket"] == ":443" {
              ssl.engine  = "enable"
              ssl.pemfile = "/etc/ssl/binhost.crt"
              ssl.privkey = "/etc/ssl/binhost.key"
          }
        SSL
        expect(c).to include('url.redirect = ( "" => "https://buildhost.example.org${url.path}${qsa}" )')
      end

      context 'without the redirect' do
        let(:params) { super().merge(redirect_http: false) }

        it do
          c = content(lighttpd_conf)
          expect(c).to match(%r{^server.port          = 443$})
          expect(c).to match(%r{^ssl.engine  = "enable"$})
          expect(c).not_to include('mod_redirect')
          expect(c).not_to include('$SERVER')
        end
      end

      context 'with ssl_chain' do
        let(:params) { super().merge(ssl_chain: '/etc/ssl/chain.pem') }

        it { is_expected.to compile.and_raise_error(%r{full-chain ssl_cert}) }
      end
    end

    context 'with basic auth' do
      let(:params) { { auth_user_file: '/etc/lighttpd/binhost.htpasswd', auth_name: 'My "binhost"' } }

      it do
        c = content(lighttpd_conf)
        expect(c).to include('server.modules = ( "mod_access", "mod_auth", "mod_authn_file", "mod_accesslog" )')
        expect(c).to include('auth.backend.htpasswd.userfile = "/etc/lighttpd/binhost.htpasswd"')
        expect(c).to include('"realm" => "My \"binhost\"", "require" => "valid-user"')
      end
    end
  end

  context 'with apache' do
    let(:params) { { server: 'apache' } }

    it { is_expected.to compile.with_all_deps }
    it { is_expected.to contain_package('www-servers/apache').that_comes_before("File[#{apache_conf}]") }
    it { is_expected.not_to contain_package('www-servers/lighttpd') }
    it { is_expected.to contain_file(apache_conf).with(owner: 'root', group: 'root', mode: '0644', validate_cmd: nil) }

    it 'tests the config before a graceful restart' do
      is_expected.to contain_exec('apache2ctl configtest').with(command: '/usr/sbin/apache2ctl configtest', refreshonly: true)
                                                          .that_subscribes_to("File[#{apache_conf}]").that_notifies('Service[apache2]')
      is_expected.to contain_service('apache2').with(ensure: 'running', enable: true, restart: '/usr/sbin/apache2ctl graceful')
    end

    it 'manages nothing else under /etc/apache2' do
      files = catalogue.resources.select { |r| r.type == 'File' && r.title.start_with?('/etc/apache2') }
      expect(files.map(&:title)).to eq([apache_conf])
    end

    it 'serves plain HTTP from the published directory only' do
      expect(content(apache_conf)).to eq(<<~CONF)
        # Managed by Puppet (portage::buildhost::binhost)
        <VirtualHost *:80>
            ServerName buildhost.example.org
            DocumentRoot "/srv/binhost"

            <Directory "/srv/binhost">
                Options -Indexes -ExecCGI -Includes +FollowSymLinks
                AllowOverride None
                Require all granted
            </Directory>
        </VirtualHost>
      CONF
    end

    context 'with ssl and the redirect' do
      let(:params) { super().merge(ssl_params).merge(ssl_chain: '/etc/ssl/chain.pem') }

      it do
        c = content(apache_conf)
        expect(c).to start_with("# Managed by Puppet (portage::buildhost::binhost)\n<IfModule ssl_module>\n<VirtualHost *:443>\n")
        expect(c).to include("    SSLEngine on\n")
        expect(c).to include('SSLCertificateFile "/etc/ssl/binhost.crt"')
        expect(c).to include('SSLCertificateKeyFile "/etc/ssl/binhost.key"')
        expect(c).to include('SSLCertificateChainFile "/etc/ssl/chain.pem"')
        expect(c).to include("</VirtualHost>\n</IfModule>\n")
        expect(c).to end_with(<<~REDIRECT)
          <VirtualHost *:80>
              ServerName buildhost.example.org
              Redirect permanent / https://buildhost.example.org/
          </VirtualHost>
        REDIRECT
        expect(c).not_to include('Listen')
      end

      context 'on another port without the redirect' do
        let(:params) { super().merge(port: 8443, redirect_http: false) }

        it do
          c = content(apache_conf)
          expect(c).to include("Listen 8443\n<VirtualHost *:8443>")
          expect(c).not_to include('Redirect')
        end
      end
    end

    context 'with basic auth' do
      let(:params) { super().merge(auth_user_file: '/etc/apache2/binhost.htpasswd') }

      it do
        c = content(apache_conf)
        expect(c).to include(<<-AUTH)
        AuthType Basic
        AuthName "Portage binhost"
        AuthUserFile "/etc/apache2/binhost.htpasswd"
        Require valid-user
        AUTH
        expect(c).not_to include('Require all granted')
      end
    end
  end

  context 'with server none' do
    let(:params) { { server: 'none' } }

    it { is_expected.to compile.with_all_deps }
    it { is_expected.to have_package_resource_count(0) }
    it { is_expected.to have_service_resource_count(0) }
    it { is_expected.to have_exec_resource_count(0) }
    it { is_expected.to have_file_resource_count(0) }
  end

  [['lighttpd', '/etc/lighttpd/lighttpd.conf'], ['apache', '/etc/apache2/vhosts.d/50_portage-binhost.conf']].each do |server, path|
    context "with #{server} without managing the server" do
      let(:params) { { server: server, manage_server: false } }

      it { is_expected.to compile.with_all_deps }
      it { is_expected.to contain_file(path) }
      it { is_expected.to have_package_resource_count(0) }
      it { is_expected.to have_service_resource_count(0) }
      it { is_expected.to have_exec_resource_count(0) }
    end

    context "with #{server} and a custom config_file" do
      let(:params) { { server: server, config_file: '/etc/binhost.conf' } }

      it { is_expected.to contain_file('/etc/binhost.conf') }
      it { is_expected.not_to contain_file(path) }
    end

    context "with #{server} and ssl without a key" do
      let(:params) { ssl_params.merge(server: server, ssl_key: :undef) }

      it { is_expected.to compile.and_raise_error(%r{ssl requires ssl_cert and ssl_key}) }
    end
  end

  context 'with the host target' do
    let(:pre_condition) { 'include portage' }

    it { is_expected.to compile.with_all_deps }

    it 'adds nothing to the host make.conf' do
      is_expected.to have_portage__makeconf_resource_count(0)
      files = catalogue.resources.select { |r| r.type == 'File' && r.title.start_with?('/etc/portage') }
      expect(files.map { |f| f[:content].to_s }).to all(satisfy { |c| !c.include?('APACHE2_') && !c.include?('www-servers/') })
    end
  end

  ['/var/cache/portage-targets', '/var/cache/portage-targets/desktop', '/var/cache', '/'].each do |dir|
    context "with binhost_dir #{dir}" do
      let(:params) { { binhost_dir: dir } }

      it { is_expected.to compile.and_raise_error(%r{overlaps the live PKGDIRs}) }
    end
  end
end
