# Changelog

## [0.2.0] - 2026-12-05


### Feature

- *(publish)* Add --no-sync and use --delete-delay for the repo mirror

- *(publish)* Add --no-build to re-publish current files


### Other

- *(release)* Split Forge publish into its own workflow

- Merge pull request #26 from pdemonaco-iac/fix_release_ci

ci(release): split Forge publish into its own workflow


## [0.1.0] - 2026-12-05


### Bugfix

- *(ci)* Gha-puppet version

- *(makeconf)* Write referenced variables before their users

- *(makeconf)* Render variables in declaration order

- *(target-emerge)* Mount a tmpfs on the chroot /run so binpkg signing can lock

- *(buildhost)* Targets trust the signing key so built binpkgs pass verification


### Chore

- Initial commit

- *(github)* Issue template definition

- *(ci)* Workflow migration from kea_dhcp

- *(scaffold)* Initial module structure

- *(ci)* Actions version updates


### Documentation

- *(exec)* Document the signing key import exec

- Add profile, Hiera and laptop guidance and REFERENCE.md


### Feature

- *(types)* Add Portage::Atom, Useflag, Keyword and Targetroot aliases

- *(makeconf)* Render make.conf from a typed variable hash

- *(atomfile)* Add package.use, accept_keywords, license and mask resources

- *(env)* Add env and package_env with compile-time validation

- *(set)* Add set, patch and postsync resources

- *(repository)* Manage repos.conf with refreshonly sync

- *(profile)* Manage make.profile as a relative symlink

- *(binrepo)* Manage binrepos.conf

- *(binrepos_default)* Manage the binrepos.conf DEFAULT section

- *(target)* Add portage::target defined type

- *(init)* Manage the host target from class portage

- *(signing)* Install the binpkg signing key into target roots

- *(buildhost)* Manage chroot targets and the target-emerge wrapper

- *(publish)* Add the portage-publish step and served layout

- *(mirror)* Serve the published repositories over rsyncd

- *(binhost_key)* Import binhost signing keys into the getuto keyring

- *(binhost)* Serve the published binhost over HTTPS with apache

- Test coverage enforcement

- Wildcard atoms, USE_EXPAND, conf-update.d hooks and postsync source

- *(facts)* Add portage_world fact for world file and world_sets

- *(binhost)* Selectable stock Gentoo web server, drop puppetlabs/apache

- *(buildhost)* Add target-shell wrapper for interactive chroot sessions

- *(buildhost)* Let chroot wrappers share mounts across concurrent runs


### Other

- *(spec)* Use Gentoo facts and strict settings in spec helper

- *(settings)* Prepare for the full merge

- *(release)* Add git-cliff config for changelog generation

- Merge pull request #20 from pdemonaco-iac/initial-release

Initial release


### Refactor

- *(managed_dir)* Reuse managed_dir in atomfile and env



