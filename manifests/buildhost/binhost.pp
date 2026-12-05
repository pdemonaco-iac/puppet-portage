# @summary Serves the published binary packages to consumers over HTTP(S) with a stock Gentoo web server.
#
# `binhost_dir` is served read-only, so each target's packages are at
# `<scheme>://<servername>/<target>/`, the `sync_uri` of a consumer's binrepo.
# Only the published copy is served: the live per-target PKGDIRs under
# `pkgdir_root` are never exposed, and `binhost_dir` may not overlap them.
#
# The server is installed at default USE; no make.conf or package.use entries
# are written, so the package comes from the Gentoo binhost with no rebuild.
#
# * `lighttpd` (default): the module owns `/etc/lighttpd/lighttpd.conf`, a
#   complete config for a dedicated binhost, checked with `lighttpd -tt`
#   before it is installed.
# * `apache`: the module owns only the drop-in
#   `/etc/apache2/vhosts.d/50_portage-binhost.conf`; a change runs
#   `apache2ctl configtest` before a graceful restart.
# * `none`: nothing is managed, for hosts that serve `binhost_dir` some other way.
#
# The other server is never removed; switching is a manual step, since both
# bind port 80.
#
# @param binhost_dir
#   Published binhost directory, one subdirectory per target.
# @param pkgdir_root
#   Directory holding the live per-target PKGDIRs, which must never be served.
# @param servername
#   Host name consumers use in their binrepo `sync_uri`.
# @param ssl
#   Serve over HTTPS with `ssl_cert` and `ssl_key`.
# @param ssl_cert
#   TLS certificate; required when `ssl` is true. Under lighttpd, a full-chain file.
# @param ssl_key
#   TLS private key; required when `ssl` is true.
# @param ssl_chain
#   Optional TLS certificate chain; Apache only.
# @param redirect_http
#   With `ssl`, redirect port 80 to HTTPS.
# @param port
#   Port of the binhost; defaults to 443 with `ssl`, 80 otherwise.
# @param auth_user_file
#   htpasswd file enabling HTTP basic authentication; the file itself is not
#   managed. Consumers put the credentials in their binrepo `sync_uri`.
# @param auth_name
#   Basic authentication realm.
# @param server
#   Web server serving `binhost_dir`.
# @param manage_server
#   Install the server package and keep its service running; false manages
#   only the config file.
# @param config_file
#   Config file to manage; defaults to the backend's path above.
class portage::buildhost::binhost (
  Stdlib::Unixpath $binhost_dir = '/srv/binhost',
  Stdlib::Unixpath $pkgdir_root = '/var/cache/portage-targets',
  Stdlib::Fqdn $servername = $facts['networking']['fqdn'],
  Boolean $ssl = false,
  Optional[Stdlib::Unixpath] $ssl_cert = undef,
  Optional[Stdlib::Unixpath] $ssl_key = undef,
  Optional[Stdlib::Unixpath] $ssl_chain = undef,
  Boolean $redirect_http = true,
  Optional[Stdlib::Port] $port = undef,
  Optional[Stdlib::Unixpath] $auth_user_file = undef,
  String[1] $auth_name = 'Portage binhost',
  Enum['lighttpd', 'apache', 'none'] $server = 'lighttpd',
  Boolean $manage_server = true,
  Optional[Stdlib::Unixpath] $config_file = undef,
) {
  $served = "${binhost_dir.regsubst('/+\z', '')}/"
  $live = "${pkgdir_root.regsubst('/+\z', '')}/"
  if $served.stdlib::start_with($live) or $live.stdlib::start_with($served) {
    fail("portage::buildhost::binhost: binhost_dir ${binhost_dir} overlaps the live PKGDIRs in ${pkgdir_root}")
  }
  if $ssl and ($ssl_cert =~ Undef or $ssl_key =~ Undef) {
    fail('portage::buildhost::binhost: ssl requires ssl_cert and ssl_key')
  }
  if $server == 'lighttpd' and $ssl_chain =~ NotUndef {
    fail('portage::buildhost::binhost: lighttpd reads intermediates from ssl_cert; pass a full-chain ssl_cert instead of ssl_chain')
  }

  if $server != 'none' {
    $vhost_port = $port ? {
      undef   => $ssl ? { true => 443, default => 80 },
      default => $port,
    }

    $template_params = {
      'binhost_dir'    => $binhost_dir,
      'servername'     => $servername,
      'port'           => $vhost_port,
      'ssl'            => $ssl,
      'ssl_cert'       => $ssl_cert,
      'ssl_key'        => $ssl_key,
      'redirect'       => $ssl and $redirect_http and $vhost_port != 80,
      'auth_user_file' => $auth_user_file,
      'auth_name'      => $auth_name.regsubst('(["\\\\])', '\\\\\1', 'G'),
    }

    if $server == 'lighttpd' {
      $package_name = 'www-servers/lighttpd'
      $service_name = 'lighttpd'
      $file_path = $config_file.lest || { '/etc/lighttpd/lighttpd.conf' }
      $content = epp('portage/buildhost/binhost_lighttpd.conf.epp', $template_params)
      $validate_cmd = '/usr/sbin/lighttpd -tt -f %'
    } else {
      $package_name = 'www-servers/apache'
      $service_name = 'apache2'
      $file_path = $config_file.lest || { '/etc/apache2/vhosts.d/50_portage-binhost.conf' }
      $content = epp('portage/buildhost/binhost_apache_vhost.conf.epp', $template_params + { 'ssl_chain' => $ssl_chain })
      $validate_cmd = undef
    }

    file { $file_path:
      ensure       => file,
      owner        => 'root',
      group        => 'root',
      mode         => '0644',
      content      => $content,
      validate_cmd => $validate_cmd,
    }

    if $manage_server {
      package { $package_name:
        ensure => installed,
        before => File[$file_path],
      }

      if $server == 'lighttpd' {
        File[$file_path] ~> service { $service_name:
          ensure => running,
          enable => true,
        }
      } else {
        File[$file_path] ~> exec { 'apache2ctl configtest':
          command     => '/usr/sbin/apache2ctl configtest',
          refreshonly => true,
        } ~> service { $service_name:
          ensure  => running,
          enable  => true,
          restart => '/usr/sbin/apache2ctl graceful',
        }
      }
    }
  }
}
