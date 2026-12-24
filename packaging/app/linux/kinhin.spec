# Filled in and built by scripts/app-package/linux.sh, from files that are finished: rpm changes none of them.
%global debug_package %{nil}
%global __os_install_post %{nil}
%global _build_id_links none
%global _binary_payload w19.zstdio
# The app's own libraries are for the app alone.
%global __provides_exclude_from ^/usr/lib/kinhin/.*$
%global __requires_exclude ^lib(app|flutter_linux_gtk|cnativeapi|.*_plugin)\\.so.*$

Name: kinhin
Version: @RPM_VERSION@
Release: 1
Summary: Run CI jobs on your own machine, each in its own clean room
License: Apache-2.0
URL: https://kinhin.dev
Vendor: Rabin Apps, LLC
Packager: Rabin Apps <support@rabinapps.com>
# rpm finds the libraries that the programs are linked to. The engine opens these three by name, and ends without them.
Requires: libEGL.so.1()(64bit)
Requires: libGL.so.1()(64bit)
Requires: libGLESv2.so.2()(64bit)
# The command trusts the certificates of the system.
Requires: ca-certificates
Requires: hicolor-icon-theme
Suggests: bubblewrap

%description
kinhin starts a runner for each CI job that waits on GitHub, Gitea, Forgejo,
GitLab, Azure DevOps, Buildkite or Bitbucket, and removes it when the job ends.
This package has the desktop app and the kinhin command. On Linux each job runs
in a Docker container, so Docker is needed too.

Installing starts nothing: the app or "kinhin daemon install" sets up the
daemon, as a service of the user.

%install
cp -a @TREE@/. %{buildroot}/

# 0 is the number of versions that are left: an upgrade says nothing.
%postun
if [ "$1" -eq 0 ]; then
cat <<'REMOVED'
@REMOVED@
REMOVED
fi

%files
%license /usr/share/licenses/kinhin
/usr/bin/kinhin
/usr/lib/kinhin
/usr/share/applications/com.RabinApps.kinhin_app.desktop
/usr/share/icons/hicolor/*/apps/com.RabinApps.kinhin_app.png
/usr/share/metainfo/com.rabinapps.kinhin_app.metainfo.xml
/usr/share/man/man1/kinhin.1.gz

%changelog
* @RPM_DATE@ Rabin Apps <support@rabinapps.com> - @RPM_VERSION@-1
- Version @VERSION@: https://github.com/RabinApps/kinhin/blob/main/CHANGELOG.md
