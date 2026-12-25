if [ -z "${HOME:-}" ]; then HOME="$(eval "printf '%s' ~$(id -un)")"; export HOME; fi
kinhin_sudo=""
if [ "$(id -u)" -ne 0 ]; then kinhin_sudo="sudo"; fi
kinhin_template_home="$HOME"
kinhin_flutter_sdk=/opt/flutter
KINHIN_FORWARD_ENV="${KINHIN_FORWARD_ENV:-} LANG LC_ALL JAVA_HOME ANDROID_HOME ANDROID_SDK_ROOT"
# fvm reads its SDK cache from FVM_CACHE_PATH. The bake installs it on the shared cache at $KINHIN_CACHE_MOUNT/fvm,
# so when the variable is not exported here, point it there and forward it, so kinhin_as gives each runner its
# own copy of that cache (kinhin_fvm_cache) instead of an empty directory.
if [ -z "${FVM_CACHE_PATH:-}" ] && [ -n "${KINHIN_CACHE_MOUNT:-}" ] && [ -d "$KINHIN_CACHE_MOUNT/fvm" ]; then
  FVM_CACHE_PATH="$KINHIN_CACHE_MOUNT/fvm"
  export FVM_CACHE_PATH
fi
if [ -n "${FVM_CACHE_PATH:-}" ]; then
  case " ${KINHIN_FORWARD_ENV:-} " in *" FVM_CACHE_PATH "*) ;; *) KINHIN_FORWARD_ENV="${KINHIN_FORWARD_ENV:-} FVM_CACHE_PATH" ;; esac
fi
kinhin_home_of() {
  kinhin_h="$(eval "printf '%s' ~$1")"
  case "$kinhin_h" in
    /*) printf '%s' "$kinhin_h" ;;
    *) echo "kinhin: no home directory for $1" >&2; return 1 ;;
  esac
}
kinhin_no_symlink() {
  kinhin_p="$1"
  kinhin_rest="$2"
  while [ -n "$kinhin_rest" ]; do
    kinhin_p="$kinhin_p/${kinhin_rest%%/*}"
    case "$kinhin_rest" in */*) kinhin_rest="${kinhin_rest#*/}" ;; *) kinhin_rest="" ;; esac
    if $kinhin_sudo test -L "$kinhin_p"; then
      echo "kinhin: $kinhin_p is a symlink; refusing to write through it" >&2
      return 1
    fi
  done
}
kinhin_copy_tree() {
  if [ "$(uname -s)" = Linux ]; then
    $kinhin_sudo cp -a --reflink=auto "$1" "$2" 2>/dev/null || {
      $kinhin_sudo rm -rf "$2"
      $kinhin_sudo cp -a "$1" "$2" || { $kinhin_sudo rm -rf "$2"; return 1; }
    }
  else
    $kinhin_sudo cp -c -R "$1" "$2" 2>/dev/null || {
      $kinhin_sudo rm -rf "$2"
      $kinhin_sudo cp -R "$1" "$2" || { $kinhin_sudo rm -rf "$2"; return 1; }
    }
  fi
}
kinhin_copy_private() {
  kinhin_stage="$2.kinhin-partial"
  $kinhin_sudo rm -rf "$kinhin_stage"
  if kinhin_copy_tree "$1" "$kinhin_stage" && $kinhin_sudo chown -R "$3" "$kinhin_stage" \
    && { [ -z "${4:-}" ] || kinhin_as "${3%%:*}" sh -c 'find "$1" -type l | while IFS= read -r l; do t="$(readlink "$l")"; case "$t" in "$3"|"$3"/*) ;; "$2"/*) ln -sfn "$3/${t#"$2"/}" "$l" || exit 1 ;; esac; done' sh "$kinhin_stage" "$4" "$5"; }; then
    if [ "$(uname -s)" = Linux ]; then
      $kinhin_sudo mv -T "$kinhin_stage" "$2" && return 0
    else
      $kinhin_sudo mv "$kinhin_stage" "$2" && return 0
    fi
  fi
  $kinhin_sudo rm -rf "$kinhin_stage"
  echo "kinhin: could not copy $1 to $2" >&2
  return 1
}
kinhin_cache_dirs() {
  [ -n "${KINHIN_CACHE_MOUNT:-}" ] || return 0
  for kinhin_cvar in ${KINHIN_FORWARD_ENV:-}; do
    eval "kinhin_cval=\"\${$kinhin_cvar:-}\""
    case "$kinhin_cval" in "$KINHIN_CACHE_MOUNT"/*) ;; *) continue ;; esac
    $kinhin_sudo chmod 1777 "$kinhin_cval" 2>/dev/null \
      || echo "kinhin: warning: could not share $kinhin_cval between runner users" >&2
    kinhin_cdir="$kinhin_cval/$1"
    if ! $kinhin_sudo test -e "$kinhin_cdir" && ! $kinhin_sudo test -L "$kinhin_cdir"; then
      if $kinhin_sudo mkdir "$kinhin_cdir" 2>/dev/null && ! $kinhin_sudo chown "$1" "$kinhin_cdir" 2>/dev/null; then
        $kinhin_sudo rmdir "$kinhin_cdir" 2>/dev/null || true
      fi
    fi
    if ! $kinhin_sudo test -e "$kinhin_cdir" && ! $kinhin_sudo test -L "$kinhin_cdir"; then
      echo "kinhin: warning: $1 has no $kinhin_cvar cache directory" >&2
    elif $kinhin_sudo test -L "$kinhin_cdir" || ! $kinhin_sudo test -d "$kinhin_cdir" \
      || [ "$(kinhin_owner_of "$kinhin_cdir")" != "$1" ]; then
      echo "kinhin: $kinhin_cdir is not a directory owned by $1; refusing it as its $kinhin_cvar cache" >&2
      return 1
    fi
  done
  kinhin_fvm_cache "$1"
}
kinhin_owner_of() {
  if [ "$(uname -s)" = Linux ]; then $kinhin_sudo stat -c %U "$1"; else $kinhin_sudo stat -f %Su "$1"; fi
}
kinhin_fvm_cache() {
  case "${FVM_CACHE_PATH:-}" in "${KINHIN_CACHE_MOUNT:-/nonexistent-kinhin}"/*) ;; *) return 0 ;; esac
  kinhin_fdir="$FVM_CACHE_PATH/$1"
  $kinhin_sudo test -d "$kinhin_fdir" || return 0
  kinhin_fowner="$(kinhin_owner_of "$FVM_CACHE_PATH")"
  if [ -d "$FVM_CACHE_PATH/versions" ] && [ "$(kinhin_owner_of "$FVM_CACHE_PATH/versions")" = "$kinhin_fowner" ] \
    && ! $kinhin_sudo test -e "$kinhin_fdir/versions" && ! $kinhin_sudo test -L "$kinhin_fdir/versions"; then
    kinhin_copy_private "$FVM_CACHE_PATH/versions" "$kinhin_fdir/versions" "$1" "$FVM_CACHE_PATH" "$kinhin_fdir" \
      || return 1
  fi
  if [ -L "$FVM_CACHE_PATH/default" ] && [ "$(kinhin_owner_of "$FVM_CACHE_PATH/default")" = "$kinhin_fowner" ] \
    && ! $kinhin_sudo test -e "$kinhin_fdir/default" && ! $kinhin_sudo test -L "$kinhin_fdir/default"; then
    kinhin_ftarget="$(readlink "$FVM_CACHE_PATH/default")"
    case "$kinhin_ftarget" in
      "$FVM_CACHE_PATH"/*) kinhin_ftarget="$kinhin_fdir/${kinhin_ftarget#"$FVM_CACHE_PATH"/}" ;;
    esac
    kinhin_as "$1" ln -s "$kinhin_ftarget" "$kinhin_fdir/default" || return 1
  fi
}
kinhin_rehome() {
  kinhin_r="$1"
  if [ -n "$kinhin_template_home" ] && [ "$kinhin_template_home" != / ]; then
    case "$kinhin_r" in
      "$kinhin_template_home"/*) kinhin_r="$kinhin_home/${kinhin_r#"$kinhin_template_home"/}" ;;
    esac
  fi
  if [ -n "$kinhin_flutter_bin" ]; then
    case "$kinhin_r" in
      "$kinhin_flutter_sdk"/bin|"$kinhin_flutter_sdk"/bin/*)
        kinhin_r="$kinhin_home/.kinhin-flutter${kinhin_r#"$kinhin_flutter_sdk"}" ;;
    esac
  fi
  printf '%s' "$kinhin_r"
}
kinhin_as() {
  kinhin_user="$1"
  shift
  kinhin_home="$(kinhin_home_of "$kinhin_user")"
  kinhin_flutter_bin=""
  if [ "$(uname -s)" = Linux ] && [ -x "$kinhin_flutter_sdk/bin/flutter" ]; then
    kinhin_flutter_bin="$kinhin_home/.kinhin-flutter/bin"
  fi
  kinhin_path=""
  kinhin_flutter_seen=""
  while IFS= read -r kinhin_entry; do
    kinhin_entry="$(kinhin_rehome "$kinhin_entry")"
    if [ -n "$kinhin_flutter_bin" ] && [ "$kinhin_entry" = "$kinhin_flutter_bin" ]; then kinhin_flutter_seen=1; fi
    kinhin_path="${kinhin_path:+$kinhin_path:}$kinhin_entry"
  done <<< "$(printf '%s' "$PATH" | tr ':' '\n')"
  if [ -n "$kinhin_flutter_bin" ] && [ -z "$kinhin_flutter_seen" ]; then
    kinhin_path="$kinhin_flutter_bin${kinhin_path:+:$kinhin_path}"
  fi
  for kinhin_gem_bin in "$kinhin_template_home"/.gem/ruby/*/bin "$kinhin_template_home"/.local/share/gem/ruby/*/bin; do
    [ -d "$kinhin_gem_bin" ] || continue
    kinhin_gem_bin="$(kinhin_rehome "$kinhin_gem_bin")"
    case ":$kinhin_path:" in *":$kinhin_gem_bin:"*) ;; *) kinhin_path="$kinhin_gem_bin${kinhin_path:+:$kinhin_path}" ;; esac
  done
  for kinhin_var in ${KINHIN_FORWARD_ENV:-}; do
    eval "kinhin_isset=\${$kinhin_var+x}"
    if [ -n "$kinhin_isset" ]; then
      eval "kinhin_val=\$$kinhin_var"
      case "$kinhin_val" in
        "${KINHIN_CACHE_MOUNT:-/nonexistent-kinhin}"/*) kinhin_val="$kinhin_val/$kinhin_user" ;;
        *) kinhin_val="$(kinhin_rehome "$kinhin_val")" ;;
      esac
      set -- "$kinhin_var=$kinhin_val" "$@"
    fi
  done
  set -- env HOME="$kinhin_home" PATH="$kinhin_path" MISE_DATA_DIR="$kinhin_home/.local/share/mise" MISE_CONFIG_DIR="$kinhin_home/.config/mise" RUSTUP_HOME="$kinhin_home/.rustup" CARGO_HOME="$kinhin_home/.cargo" "$@"
  if [ -n "${kinhin_sandboxed:-}" ]; then
    $kinhin_sudo unshare --mount --pid --ipc --fork --kill-child --mount-proc -- \
      sh -c "$kinhin_sandbox_init" kinhin-sandbox "$kinhin_user" "$@"
  elif [ "$(uname -s)" = Linux ]; then
    $kinhin_sudo runuser -u "$kinhin_user" -- "$@"
  else
    kinhin_uid="$(id -u "$kinhin_user")" || return 1
    $kinhin_sudo launchctl asuser "$kinhin_uid" sudo -H -u "$kinhin_user" -- "$@"
  fi
}
set -e
KINHIN_NO_DOCKER_GROUP=1; export KINHIN_NO_DOCKER_GROUP
if ! id kinhin-r1 >/dev/null 2>&1; then
  if [ "$(uname -s)" = Linux ]; then
    $kinhin_sudo useradd -m -U -s /bin/bash kinhin-r1
  else
    if [ -n "$(dscl . -search /Users UniqueID 601)" ]; then
      echo "kinhin: user id 601 is already taken; cannot create the kinhin-r1 user" >&2
      exit 1
    fi
    if ! dscl . -read /Groups/kinhin-r1 >/dev/null 2>&1; then
      if [ -n "$(dscl . -search /Groups PrimaryGroupID 601)" ]; then
        echo "kinhin: group id 601 is already taken; cannot create the kinhin-r1 group" >&2
        exit 1
      fi
      $kinhin_sudo dscl . -create /Groups/kinhin-r1
      $kinhin_sudo dscl . -create /Groups/kinhin-r1 PrimaryGroupID 601
      $kinhin_sudo dscl . -create /Groups/kinhin-r1 RealName 'kinhin runner 1'
    fi
    $kinhin_sudo dscl . -create /Users/kinhin-r1
    $kinhin_sudo dscl . -create /Users/kinhin-r1 UserShell /bin/bash
    $kinhin_sudo dscl . -create /Users/kinhin-r1 RealName 'kinhin runner 1'
    $kinhin_sudo dscl . -create /Users/kinhin-r1 UniqueID 601
    $kinhin_sudo dscl . -create /Users/kinhin-r1 PrimaryGroupID 601
    $kinhin_sudo dscl . -create /Users/kinhin-r1 NFSHomeDirectory /Users/kinhin-r1
    $kinhin_sudo dscl . -create /Users/kinhin-r1 IsHidden 1
    $kinhin_sudo mkdir -p /Users/kinhin-r1
    $kinhin_sudo chown kinhin-r1:kinhin-r1 /Users/kinhin-r1
  fi
fi
$kinhin_sudo chmod 0700 "$(kinhin_home_of kinhin-r1)"
if [ "$(uname -s)" != Linux ]; then
  kinhin_keychain="$(kinhin_home_of kinhin-r1)/Library/Keychains/kinhin.keychain-db"
  if ! kinhin_as kinhin-r1 security default-keychain -d user >/dev/null 2>&1; then
    if ! { kinhin_as kinhin-r1 mkdir -p "$(dirname "$kinhin_keychain")" \
        "$(kinhin_home_of kinhin-r1)/Library/Preferences" \
      && { $kinhin_sudo test -f "$kinhin_keychain" \
        || kinhin_as kinhin-r1 security create-keychain -p "" "$kinhin_keychain"; } \
      && kinhin_as kinhin-r1 security set-keychain-settings "$kinhin_keychain" \
      && kinhin_as kinhin-r1 security list-keychains -d user -s "$kinhin_keychain" \
      && kinhin_as kinhin-r1 security default-keychain -d user -s "$kinhin_keychain" \
      && kinhin_as kinhin-r1 security default-keychain -d user >/dev/null 2>&1; }; then
      echo 'kinhin: warning: could not give kinhin-r1 a keychain; a job that uses the Keychain will hang' >&2
    fi
  fi
  if $kinhin_sudo test -f "$kinhin_keychain" \
    && ! kinhin_as kinhin-r1 security unlock-keychain -p "" "$kinhin_keychain"; then
    echo 'kinhin: warning: could not give kinhin-r1 a keychain; a job that uses the Keychain will hang' >&2
  fi
fi
if [ "$(uname -s)" != Linux ]; then
  kinhin_uid="$(id -u kinhin-r1)"
  if ! $kinhin_sudo launchctl print "user/$kinhin_uid/dev.kinhin.pboard" >/dev/null 2>&1; then
    if ! { $kinhin_sudo sh -c 'printf "%s" "$1" > "$2"' sh '<plist version="1.0"><dict><key>Label</key><string>dev.kinhin.pboard</string><key>ProgramArguments</key><array><string>/usr/libexec/pboard</string></array><key>MachServices</key><dict><key>com.apple.pasteboard.1</key><true/></dict><key>LimitLoadToSessionType</key><string>Background</string></dict></plist>' /private/var/db/dev.kinhin.pboard.plist \
      && $kinhin_sudo chmod 0644 /private/var/db/dev.kinhin.pboard.plist \
      && $kinhin_sudo launchctl bootstrap "user/$kinhin_uid" /private/var/db/dev.kinhin.pboard.plist; }; then
      echo 'kinhin: warning: could not give kinhin-r1 a pasteboard; a job that uses the clipboard will fail' >&2
    fi
  fi
fi
if [ "$(uname -s)" = Linux ] && [ -z "${KINHIN_NO_DOCKER_GROUP:-}" ]; then
  if getent group docker >/dev/null 2>&1; then
    $kinhin_sudo usermod -aG docker kinhin-r1
  fi
  if [ -S /var/run/docker.sock ]; then
    kinhin_sock_group="$(getent group "$(stat -c %g /var/run/docker.sock)" | cut -d: -f1 || true)"
    if [ -n "$kinhin_sock_group" ] && [ "$kinhin_sock_group" != root ]; then
      $kinhin_sudo usermod -aG "$kinhin_sock_group" kinhin-r1
    fi
  fi
fi
$kinhin_sudo rm -f /etc/sudoers.d/kinhin-r1
if ! id kinhin-r2 >/dev/null 2>&1; then
  if [ "$(uname -s)" = Linux ]; then
    $kinhin_sudo useradd -m -U -s /bin/bash kinhin-r2
  else
    if [ -n "$(dscl . -search /Users UniqueID 602)" ]; then
      echo "kinhin: user id 602 is already taken; cannot create the kinhin-r2 user" >&2
      exit 1
    fi
    if ! dscl . -read /Groups/kinhin-r2 >/dev/null 2>&1; then
      if [ -n "$(dscl . -search /Groups PrimaryGroupID 602)" ]; then
        echo "kinhin: group id 602 is already taken; cannot create the kinhin-r2 group" >&2
        exit 1
      fi
      $kinhin_sudo dscl . -create /Groups/kinhin-r2
      $kinhin_sudo dscl . -create /Groups/kinhin-r2 PrimaryGroupID 602
      $kinhin_sudo dscl . -create /Groups/kinhin-r2 RealName 'kinhin runner 2'
    fi
    $kinhin_sudo dscl . -create /Users/kinhin-r2
    $kinhin_sudo dscl . -create /Users/kinhin-r2 UserShell /bin/bash
    $kinhin_sudo dscl . -create /Users/kinhin-r2 RealName 'kinhin runner 2'
    $kinhin_sudo dscl . -create /Users/kinhin-r2 UniqueID 602
    $kinhin_sudo dscl . -create /Users/kinhin-r2 PrimaryGroupID 602
    $kinhin_sudo dscl . -create /Users/kinhin-r2 NFSHomeDirectory /Users/kinhin-r2
    $kinhin_sudo dscl . -create /Users/kinhin-r2 IsHidden 1
    $kinhin_sudo mkdir -p /Users/kinhin-r2
    $kinhin_sudo chown kinhin-r2:kinhin-r2 /Users/kinhin-r2
  fi
fi
$kinhin_sudo chmod 0700 "$(kinhin_home_of kinhin-r2)"
if [ "$(uname -s)" != Linux ]; then
  kinhin_keychain="$(kinhin_home_of kinhin-r2)/Library/Keychains/kinhin.keychain-db"
  if ! kinhin_as kinhin-r2 security default-keychain -d user >/dev/null 2>&1; then
    if ! { kinhin_as kinhin-r2 mkdir -p "$(dirname "$kinhin_keychain")" \
        "$(kinhin_home_of kinhin-r2)/Library/Preferences" \
      && { $kinhin_sudo test -f "$kinhin_keychain" \
        || kinhin_as kinhin-r2 security create-keychain -p "" "$kinhin_keychain"; } \
      && kinhin_as kinhin-r2 security set-keychain-settings "$kinhin_keychain" \
      && kinhin_as kinhin-r2 security list-keychains -d user -s "$kinhin_keychain" \
      && kinhin_as kinhin-r2 security default-keychain -d user -s "$kinhin_keychain" \
      && kinhin_as kinhin-r2 security default-keychain -d user >/dev/null 2>&1; }; then
      echo 'kinhin: warning: could not give kinhin-r2 a keychain; a job that uses the Keychain will hang' >&2
    fi
  fi
  if $kinhin_sudo test -f "$kinhin_keychain" \
    && ! kinhin_as kinhin-r2 security unlock-keychain -p "" "$kinhin_keychain"; then
    echo 'kinhin: warning: could not give kinhin-r2 a keychain; a job that uses the Keychain will hang' >&2
  fi
fi
if [ "$(uname -s)" != Linux ]; then
  kinhin_uid="$(id -u kinhin-r2)"
  if ! $kinhin_sudo launchctl print "user/$kinhin_uid/dev.kinhin.pboard" >/dev/null 2>&1; then
    if ! { $kinhin_sudo sh -c 'printf "%s" "$1" > "$2"' sh '<plist version="1.0"><dict><key>Label</key><string>dev.kinhin.pboard</string><key>ProgramArguments</key><array><string>/usr/libexec/pboard</string></array><key>MachServices</key><dict><key>com.apple.pasteboard.1</key><true/></dict><key>LimitLoadToSessionType</key><string>Background</string></dict></plist>' /private/var/db/dev.kinhin.pboard.plist \
      && $kinhin_sudo chmod 0644 /private/var/db/dev.kinhin.pboard.plist \
      && $kinhin_sudo launchctl bootstrap "user/$kinhin_uid" /private/var/db/dev.kinhin.pboard.plist; }; then
      echo 'kinhin: warning: could not give kinhin-r2 a pasteboard; a job that uses the clipboard will fail' >&2
    fi
  fi
fi
if [ "$(uname -s)" = Linux ] && [ -z "${KINHIN_NO_DOCKER_GROUP:-}" ]; then
  if getent group docker >/dev/null 2>&1; then
    $kinhin_sudo usermod -aG docker kinhin-r2
  fi
  if [ -S /var/run/docker.sock ]; then
    kinhin_sock_group="$(getent group "$(stat -c %g /var/run/docker.sock)" | cut -d: -f1 || true)"
    if [ -n "$kinhin_sock_group" ] && [ "$kinhin_sock_group" != root ]; then
      $kinhin_sudo usermod -aG "$kinhin_sock_group" kinhin-r2
    fi
  fi
fi
$kinhin_sudo rm -f /etc/sudoers.d/kinhin-r2
# runners_per_vm: a runner user may not connect to a socket another runner user owns.
kinhin_gatekeeper_ready="/var/run/kinhin-netgate.ready"
kinhin_pf_loaded=0
kinhin_net_fail() {
  sudo -n pkill -f 'kinhin-probe-[l]istener' >/dev/null 2>&1 || true
  if [ "$kinhin_pf_loaded" = 1 ]; then
    sudo -n pfctl -a com.apple/kinhin-runners -F all >/dev/null 2>&1 || true
  fi
  sudo -n launchctl bootout system/dev.kinhin.netgate >/dev/null 2>&1 || true
  sudo -n rm -f "$kinhin_gatekeeper_ready" >/dev/null 2>&1 || true
  echo "kinhin: runner network rules: $1; refusing to share this guest between runners" >&2
  exit 1
}
if [ "$(uname -s)" = Linux ]; then
  # nftables cannot see who owns a listener, so no rule of it could part them.
  echo "kinhin: runner network rules: the runner users of a Linux guest share one network, which nothing can part; refusing to share this guest between runners" >&2
  exit 1
fi
PATH="$PATH:/sbin:/usr/sbin"
for kinhin_tool in awk ifconfig ipconfig launchctl perl pfctl pkill; do
  command -v "$kinhin_tool" >/dev/null 2>&1 || kinhin_net_fail "this guest has no $kinhin_tool"
done
id -u kinhin-r1 >/dev/null 2>&1 || kinhin_net_fail "user kinhin-r1 does not exist"
id -u kinhin-r2 >/dev/null 2>&1 || kinhin_net_fail "user kinhin-r2 does not exist"
sudo -n mkdir -p /usr/local/libexec
sudo -n tee /usr/local/libexec/kinhin-netgate.pl >/dev/null <<'KINHIN_NETGATE'
#!/usr/bin/perl
# kinhin-netgate: the root gatekeeper behind the pf rdr rules for several strict runners in one macOS guest.
#
# pf redirects every TCP and UDP connection on lo0 (IPv4 and IPv6), except traffic to or from the proxy's two
# loopback addresses, to this daemon. For each connection it asks pf for the original destination (DIOCNATLOOK),
# reads the sender and listener owners from the kernel's socket tables (net.inet.{tcp,udp}.pcblist_n), and drops
# the connection when a runner user tries to reach a socket another runner user owns. Own-user loopback, root and
# other non-runner users (the admin user, system daemons) are allowed.
#
# Usage: kinhin-netgate <runner-uid>...
use strict;
use warnings;
use Socket qw(
    AF_INET AF_INET6 SOCK_STREAM SOCK_DGRAM IPPROTO_TCP IPPROTO_UDP
    SOL_SOCKET SO_REUSEADDR SO_ERROR TCP_NODELAY IPV6_V6ONLY
    inet_pton inet_ntop pack_sockaddr_in unpack_sockaddr_in pack_sockaddr_in6 unpack_sockaddr_in6
    sockaddr_family
);
use Fcntl qw(F_GETFL F_SETFL O_NONBLOCK);
use IO::Select;
use Errno qw(EAGAIN EWOULDBLOCK EINPROGRESS EINTR);

my $PROXY_V4 = '127.0.0.254';
my $PROXY_V6 = 'fd6b:696e:6869:6e00::1';
my $PROXY_PORT = 45999;
my $READY_FILE = '/var/run/kinhin-netgate.ready';
my $PF_DEV = '/dev/pf';
my $DIOCNATLOOK = 0xc0544417;
my $SYS___sysctl = 202;
my $IPPROTO_IPV6 = 41;

my $MAX_TCP = 1024;
my $MAX_UDP = 1024;
my $BUFFER_LIMIT = 262144;
my $UDP_IDLE = 60;

my %runners;
for my $arg (@ARGV) {
    die "usage: kinhin-netgate <runner-uid>...\n" unless $arg =~ /^\d+$/;
    $runners{$arg + 0} = 1;
}
die "usage: kinhin-netgate <runner-uid>...\n" unless %runners;
die "kinhin-netgate: must run as root\n" unless $> == 0;

# xnu's sysctl table MIBs are resolved once at startup; OID_AUTO ids differ between macOS releases.
sub sysctl_mib {
    my ($name) = @_;
    my $oid = pack('L2', 0, 3);
    my $mib = "\0" x 256;
    my $len = pack('Q', 256);
    my $ret = syscall($SYS___sysctl, $oid, 2, $mib, $len, $name, length($name));
    return undef if $ret != 0;
    my $bytes = unpack('Q', $len);
    return undef if $bytes == 0 || $bytes > 256 || ($bytes % 4) != 0;
    return ($mib, $bytes / 4);
}

my %pcb_mib;
for my $name (qw(net.inet.tcp.pcblist_n net.inet.udp.pcblist_n)) {
    my ($mib, $count) = sysctl_mib($name);
    die "kinhin-netgate: cannot resolve $name\n" unless defined $mib;
    $pcb_mib{$name} = [$mib, $count];
}

sub sysctl_read {
    my ($name) = @_;
    my ($mib, $count) = @{$pcb_mib{$name}};
    my $len = pack('Q', 0);
    my $ret = syscall($SYS___sysctl, $mib, $count, 0, $len, 0, 0);
    return undef if $ret != 0;
    my $need = unpack('Q', $len);
    return undef if $need < 24 || $need > 8 * 1024 * 1024;
    for (1 .. 3) {
        my $buf = "\0" x $need;
        my $got = pack('Q', $need);
        $ret = syscall($SYS___sysctl, $mib, $count, $buf, $got, 0, 0);
        return substr($buf, 0, unpack('Q', $got)) if $ret == 0;
        # The table can grow between the size query and the read. Ask again.
        $len = pack('Q', 0);
        $ret = syscall($SYS___sysctl, $mib, $count, 0, $len, 0, 0);
        return undef if $ret != 0;
        $need = unpack('Q', $len);
        return undef if $need < 24 || $need > 8 * 1024 * 1024;
    }
    return undef;
}

# Normalize an inpcb address field to (family, address string). IPv4 is stored in the last 4 bytes of the 16-byte
# in_addr_4in6 field.
sub pcb_addr {
    my ($raw, $vflag) = @_;
    # A dual-stack (::) socket has both INP_IPV4 and INP_IPV6 in inp_vflag; prefer IPv6 unless the address is
    # IPv4-mapped.
    if ($vflag & 0x2) {
        my $prefix = substr($raw, 0, 12);
        if ($prefix eq "\0" x 10 . "\xff\xff") {
            return (AF_INET, inet_ntop(AF_INET, substr($raw, 12, 4)));
        }
        return (AF_INET6, inet_ntop(AF_INET6, $raw));
    }
    if ($vflag & 0x1) {
        return (AF_INET, inet_ntop(AF_INET, substr($raw, 12, 4)));
    }
    return (undef, undef);
}

# Read the kernel socket table and return the entries this gatekeeper needs. A malformed or missing table returns
# no entries: the callers then fail closed.
sub pcb_entries {
    my ($proto) = @_;
    my $name = $proto == IPPROTO_TCP ? 'net.inet.tcp.pcblist_n' : 'net.inet.udp.pcblist_n';
    my $buf = sysctl_read($name);
    return [] unless defined $buf && length($buf) >= 24;
    my $first = unpack('L', substr($buf, 0, 4));
    return [] unless $first == 24;
    my $off = 24;
    my @entries;
    my ($inp, $sock, $tcp);
    my $flush = sub {
        if (defined $inp && defined $sock
            && length($inp) >= 80 && length($sock) >= 68
            && ($proto == IPPROTO_UDP || (defined $tcp && length($tcp) >= 40))) {
            my $family = unpack('l', substr($sock, 40, 4));
            my $so_state = unpack('S', substr($sock, 26, 2));
            if ($family != 0 && !($so_state & 0x1)) {
                my $uid = unpack('L', substr($sock, 64, 4));
                my $fport = unpack('n', substr($inp, 16, 2));
                my $lport = unpack('n', substr($inp, 18, 2));
                my $vflag = ord(substr($inp, 44, 1));
                my ($lfam, $laddr) = pcb_addr(substr($inp, 64, 16), $vflag);
                my ($ffam, $faddr) = pcb_addr(substr($inp, 48, 16), $vflag);
                my $state = $proto == IPPROTO_TCP ? unpack('l', substr($tcp, 36, 4)) : undef;
                if (defined $lfam) {
                    push @entries, {
                        uid => $uid, lfam => $lfam, laddr => $laddr, lport => $lport,
                        ffam => $ffam, faddr => $faddr, fport => $fport, state => $state,
                    };
                }
            }
        }
        undef $inp; undef $sock; undef $tcp;
    };
    my $closed = 0;
    while ($off + 8 <= length($buf)) {
        my $len = unpack('L', substr($buf, $off, 4));
        if ($len <= 24) {
            $closed = ($len == 24 && $off + 24 <= length($buf)) ? 1 : 0;
            last;
        }
        last if $off + $len > length($buf);
        my $kind = unpack('L', substr($buf, $off + 4, 4));
        my $rec = substr($buf, $off, $len);
        if ($kind == 0x10) {
            $flush->();
            $inp = $rec;
        } elsif ($kind == 0x01) {
            $sock = $rec;
        } elsif ($kind == 0x20) {
            $tcp = $rec;
        }
        $off += ($len + 7) & ~7;
    }
    return [] unless $closed;
    $flush->();
    return \@entries;
}

sub wildcard_addr {
    my ($fam) = @_;
    return $fam == AF_INET ? '0.0.0.0' : '::';
}

# Addresses that a listener bound to `$laddr` in family `$lfam` accepts for destination `$dfam`/`$daddr`.
sub listener_addr_matches {
    my ($lfam, $laddr, $dfam, $daddr) = @_;
    if ($dfam == AF_INET) {
        if ($lfam == AF_INET) {
            return $laddr eq $daddr || $laddr eq '0.0.0.0';
        }
        # An IPv6 wildcard listener is dual-stack on macOS and accepts IPv4.
        return $laddr eq '::';
    }
    return $lfam == AF_INET6 && ($laddr eq $daddr || $laddr eq '::');
}

sub source_uid_tcp {
    my ($sfam, $saddr, $sport, $dfam, $daddr, $dport) = @_;
    my $entries = pcb_entries(IPPROTO_TCP);
    my %uids;
    for my $e (@$entries) {
        next unless defined $e->{state};
        next if $e->{state} == 0 || $e->{state} == 1 || $e->{state} == 10; # CLOSED, LISTEN, TIME_WAIT
        next unless $e->{lfam} == $sfam && $e->{laddr} eq $saddr && $e->{lport} == $sport;
        next unless $e->{ffam} == $dfam && $e->{faddr} eq $daddr && $e->{fport} == $dport;
        $uids{$e->{uid}} = 1;
    }
    my @uids = keys %uids;
    return @uids == 1 ? $uids[0] : undef;
}

sub source_uid_udp {
    my ($sfam, $saddr, $sport, $dfam, $daddr, $dport) = @_;
    my $entries = pcb_entries(IPPROTO_UDP);
    my %uids;
    for my $e (@$entries) {
        next unless $e->{lfam} == $sfam && $e->{lport} == $sport;
        next unless $e->{laddr} eq $saddr || $e->{laddr} eq wildcard_addr($sfam);
        my $unconnected = defined $e->{ffam} && $e->{ffam} == $sfam
            && (!defined $e->{faddr} || $e->{faddr} eq wildcard_addr($sfam)) && $e->{fport} == 0;
        my $connected = defined $e->{ffam} && defined $e->{faddr}
            && $e->{ffam} == $dfam && $e->{faddr} eq $daddr && $e->{fport} == $dport;
        next unless $unconnected || $connected;
        $uids{$e->{uid}} = 1;
    }
    my @uids = keys %uids;
    return @uids == 1 ? $uids[0] : undef;
}

sub listener_uids {
    my ($proto, $dfam, $daddr, $dport) = @_;
    my $entries = pcb_entries($proto);
    my %uids;
    for my $e (@$entries) {
        next unless $e->{lport} == $dport;
        next unless listener_addr_matches($e->{lfam}, $e->{laddr}, $dfam, $daddr);
        if ($proto == IPPROTO_TCP) {
            next unless defined $e->{state} && $e->{state} == 1; # TCPS_LISTEN
            next if $e->{fport} != 0;
        }
        $uids{$e->{uid}} = 1;
    }
    return [keys %uids];
}

# Whether a runner sender may reach a listener. Unknown source or unknown listener fails closed for runner listeners.
sub allowed {
    my ($src_uid, $listeners) = @_;
    return 0 unless @$listeners;
    return 1 if defined $src_uid && !$runners{$src_uid};
    for my $luid (@$listeners) {
        if ($runners{$luid}) {
            return 0 unless defined $src_uid && $luid == $src_uid;
        }
    }
    return 1;
}

# DIOCNATLOOK: turn the translated connection tuple (client -> proxy) back into the original destination.
sub natlook {
    my ($pf, $af, $proto, $saddr, $sport, $daddr, $dport) = @_;
    my $sa = inet_pton($af, $saddr);
    my $da = inet_pton($af, $daddr);
    return unless defined $sa && defined $da;
    $sa .= "\0" x (16 - length($sa));
    $da .= "\0" x (16 - length($da));
    # XNU keys UDP states with their extfilter variant (PF_EXTFILTER_APD = 1 for the stock rdr rule).
    my $variant = $proto == IPPROTO_UDP ? 1 : 0;
    my $nl = pack(
        'a16a16a16a16a4a4a4a4C4',
        $sa, $da, "\0" x 16, "\0" x 16,
        pack('n', $sport) . "\0\0",
        pack('n', $dport) . "\0\0",
        "\0" x 4, "\0" x 4,
        $af, $proto, $variant, 2 # PF_OUT
    );
    my $ret = ioctl($pf, $DIOCNATLOOK, $nl);
    return unless defined $ret && $ret ne '';
    my $rdfam = ord(substr($nl, 80, 1));
    my $rdport = unpack('n', substr($nl, 76, 2));
    return unless $rdfam == AF_INET || $rdfam == AF_INET6;
    return unless $rdport != 0;
    my $rdraw = substr($nl, 48, 16);
    my $rdaddr = $rdfam == AF_INET
        ? inet_ntop(AF_INET, substr($rdraw, 0, 4))
        : inet_ntop(AF_INET6, $rdraw);
    return unless defined $rdaddr;
    return ($rdfam, $rdaddr, $rdport);
}

sub parse_sockaddr {
    my ($sa) = @_;
    return undef unless defined $sa;
    my $len = length($sa);
    if ($len == 16 && sockaddr_family($sa) == AF_INET) {
        my ($port, $addr) = unpack_sockaddr_in($sa);
        return (AF_INET, inet_ntop(AF_INET, $addr), $port);
    }
    if ($len >= 28 && sockaddr_family($sa) == AF_INET6) {
        my ($port, $addr) = unpack_sockaddr_in6($sa);
        return (AF_INET6, inet_ntop(AF_INET6, $addr), $port);
    }
    return undef;
}

sub proxy_sockaddr {
    my ($fam, $port) = @_;
    return pack_sockaddr_in($port, inet_pton(AF_INET, $PROXY_V4)) if $fam == AF_INET;
    return pack_sockaddr_in6($port, inet_pton(AF_INET6, $PROXY_V6), 0, 0);
}

sub set_nonblock {
    my ($fh) = @_;
    my $flags = fcntl($fh, F_GETFL, 0);
    return 0 unless defined $flags;
    return fcntl($fh, F_SETFL, $flags | O_NONBLOCK) ? 1 : 0;
}

sub err_is_wouldblock {
    return $! == EAGAIN || $! == EWOULDBLOCK || $! == EINTR;
}

sub open_listener {
    my ($fam, $type, $proto, $addr, $port) = @_;
    my $sock;
    socket($sock, $fam, $type, $proto) or return undef;
    setsockopt($sock, SOL_SOCKET, SO_REUSEADDR, 1);
    if ($fam == AF_INET6) {
        setsockopt($sock, $IPPROTO_IPV6, IPV6_V6ONLY, 1);
    }
    my $sa = $fam == AF_INET
        ? pack_sockaddr_in($port, inet_pton(AF_INET, $addr))
        : pack_sockaddr_in6($port, inet_pton(AF_INET6, $addr), 0, 0);
    bind($sock, $sa) or return undef;
    if ($type == SOCK_STREAM) {
        listen($sock, 256) or return undef;
    }
    set_nonblock($sock) or return undef;
    return $sock;
}

open(my $pf, '<', $PF_DEV) or die "kinhin-netgate: cannot open $PF_DEV: $!\n";

my @listeners;
my %listener_kind;
for my $spec (
    [AF_INET, SOCK_STREAM, IPPROTO_TCP, $PROXY_V4],
    [AF_INET6, SOCK_STREAM, IPPROTO_TCP, $PROXY_V6],
    [AF_INET, SOCK_DGRAM, IPPROTO_UDP, $PROXY_V4],
    [AF_INET6, SOCK_DGRAM, IPPROTO_UDP, $PROXY_V6],
) {
    my ($fam, $type, $proto, $addr) = @$spec;
    my $s = open_listener($fam, $type, $proto, $addr, $PROXY_PORT);
    die "kinhin-netgate: cannot listen on $addr:$PROXY_PORT: $!\n" unless $s;
    push @listeners, $s;
    $listener_kind{fileno($s)} = $type == SOCK_STREAM ? 'tcp' : 'udp';
}

my $rsel = IO::Select->new();
my $wsel = IO::Select->new();
for my $s (@listeners) {
    $rsel->add($s);
}

my %conns;     # client fd -> connection state
my %udp_flows; # flow key -> UDP flow state
my %handle_owner; # fd -> [ 'conn', $conn ] or [ 'udp', $flow ]

sub sel_add {
    my ($sel, $fh) = @_;
    $sel->add($fh) unless $sel->exists($fh);
}

sub sel_remove {
    my ($sel, $fh) = @_;
    $sel->remove($fh) if defined $fh && $sel->exists($fh);
}

sub close_conn {
    my ($c) = @_;
    return if $c->{closed};
    $c->{closed} = 1;
    delete $conns{fileno($c->{client})} if defined $c->{client};
    delete $handle_owner{fileno($c->{client})} if defined $c->{client};
    delete $handle_owner{fileno($c->{up})} if defined $c->{up};
    sel_remove($rsel, $c->{client}) if defined $c->{client};
    sel_remove($wsel, $c->{client}) if defined $c->{client};
    sel_remove($rsel, $c->{up}) if defined $c->{up};
    sel_remove($wsel, $c->{up}) if defined $c->{up};
    close($c->{client}) if defined $c->{client};
    close($c->{up}) if defined $c->{up};
}

sub conn_refresh {
    my ($c) = @_;
    return if $c->{closed};
    my $want = {
        cr => !$c->{c_eof} && length($c->{cbuf}) < $BUFFER_LIMIT,
        ur => !$c->{connecting} && !$c->{u_eof} && length($c->{ubuf}) < $BUFFER_LIMIT,
        uw => $c->{connecting} || length($c->{cbuf}) > 0,
        cw => length($c->{ubuf}) > 0,
    };
    for my $pair ([ 'cr', $rsel, $c->{client} ], [ 'ur', $rsel, $c->{up} ],
                  [ 'cw', $wsel, $c->{client} ], [ 'uw', $wsel, $c->{up} ]) {
        my ($key, $sel, $fh) = @$pair;
        next unless defined $fh;
        if ($want->{$key}) { sel_add($sel, $fh); } else { sel_remove($sel, $fh); }
    }
}

sub finish_conn_if_done {
    my ($c) = @_;
    if ($c->{c_eof} && !length($c->{cbuf})) {
        shutdown($c->{up}, 1) if defined $c->{up} && !$c->{u_shut};
        $c->{u_shut} = 1;
    }
    if ($c->{u_eof} && !length($c->{ubuf})) {
        shutdown($c->{client}, 1) if defined $c->{client} && !$c->{c_shut};
        $c->{c_shut} = 1;
    }
    if ($c->{c_eof} && $c->{u_eof} && !length($c->{cbuf}) && !length($c->{ubuf})) {
        close_conn($c);
        return;
    }
    conn_refresh($c);
}

sub flush_client_to_upstream {
    my ($c) = @_;
    while (length($c->{cbuf})) {
        my $n = syswrite($c->{up}, $c->{cbuf});
        if (!defined $n) {
            return if err_is_wouldblock();
            close_conn($c);
            return;
        }
        last if $n <= 0;
        substr($c->{cbuf}, 0, $n, '');
    }
}

sub flush_upstream_to_client {
    my ($c) = @_;
    while (length($c->{ubuf})) {
        my $n = syswrite($c->{client}, $c->{ubuf});
        if (!defined $n) {
            return if err_is_wouldblock();
            close_conn($c);
            return;
        }
        last if $n <= 0;
        substr($c->{ubuf}, 0, $n, '');
    }
}

sub conn_start_upstream {
    my ($c) = @_;
    my $up;
    socket($up, $c->{dfam}, SOCK_STREAM, IPPROTO_TCP) or do { close_conn($c); return };
    if ($c->{dfam} == AF_INET6) {
        setsockopt($up, $IPPROTO_IPV6, IPV6_V6ONLY, 1);
    }
    setsockopt($up, IPPROTO_TCP, TCP_NODELAY, 1);
    bind($up, proxy_sockaddr($c->{dfam}, 0)) or do { close($up); close_conn($c); return };
    set_nonblock($up) or do { close($up); close_conn($c); return };
    my $dest = $c->{dfam} == AF_INET
        ? pack_sockaddr_in($c->{dport}, inet_pton(AF_INET, $c->{daddr}))
        : pack_sockaddr_in6($c->{dport}, inet_pton(AF_INET6, $c->{daddr}), 0, 0);
    my $ok = connect($up, $dest);
    my $connecting = 0;
    if (!$ok) {
        if ($! == EINPROGRESS) {
            $connecting = 1;
        } else {
            close($up);
            close_conn($c);
            return;
        }
    }
    $c->{up} = $up;
    $c->{connecting} = $connecting;
    $handle_owner{fileno($up)} = [ 'conn', $c ];
    conn_refresh($c);
}

sub accept_tcp {
    my ($listener) = @_;
    my $client;
    my $peer = accept($client, $listener);
    return unless defined $peer;
    set_nonblock($client) or do { close($client); return };
    my $local = getsockname($client);
    my ($sfam, $saddr, $sport) = parse_sockaddr($peer);
    my ($pfam, $paddr, $pport) = parse_sockaddr($local);
    if (!defined $sfam || !defined $pfam) {
        close($client);
        return;
    }
    my @orig = natlook($pf, $sfam, IPPROTO_TCP, $saddr, $sport, $paddr, $pport);
    if (!@orig) {
        close($client);
        return;
    }
    my ($rdfam, $rdaddr, $rdport) = @orig;
    my $src_uid = source_uid_tcp($sfam, $saddr, $sport, $rdfam, $rdaddr, $rdport);
    my $list = listener_uids(IPPROTO_TCP, $rdfam, $rdaddr, $rdport);
    if (!allowed($src_uid, $list)) {
        close($client);
        return;
    }
    if (keys(%conns) >= $MAX_TCP) {
        close($client);
        return;
    }
    setsockopt($client, IPPROTO_TCP, TCP_NODELAY, 1);
    my $c = {
        client => $client, up => undef, cbuf => '', ubuf => '',
        c_eof => 0, u_eof => 0, connecting => 0, closed => 0,
        dfam => $rdfam, daddr => $rdaddr, dport => $rdport,
    };
    $conns{fileno($client)} = $c;
    $handle_owner{fileno($client)} = [ 'conn', $c ];
    conn_start_upstream($c);
}

sub handle_conn_event {
    my ($c, $fh, $writable) = @_;
    return if $c->{closed};
    if (!$writable) {
        if (defined $c->{client} && fileno($fh) == fileno($c->{client})) {
            if (!$c->{c_eof}) {
                my $buf;
                my $n = sysread($c->{client}, $buf, 65536);
                if (!defined $n) {
                    if (err_is_wouldblock()) { conn_refresh($c); return; }
                    close_conn($c);
                    return;
                }
                if ($n == 0) {
                    $c->{c_eof} = 1;
                } else {
                    $c->{cbuf} .= $buf;
                    if (defined $c->{up} && !$c->{connecting}) {
                        flush_client_to_upstream($c);
                    }
                }
            }
        } elsif (defined $c->{up} && fileno($fh) == fileno($c->{up})) {
            if (!$c->{u_eof}) {
                my $buf;
                my $n = sysread($c->{up}, $buf, 65536);
                if (!defined $n) {
                    if (err_is_wouldblock()) { conn_refresh($c); return; }
                    close_conn($c);
                    return;
                }
                if ($n == 0) {
                    $c->{u_eof} = 1;
                } else {
                    $c->{ubuf} .= $buf;
                    flush_upstream_to_client($c);
                }
            }
        }
    }
    if (!$c->{closed} && $writable) {
        if ($c->{connecting} && defined $c->{up} && fileno($fh) == fileno($c->{up})) {
            my $err = unpack('i', getsockopt($c->{up}, SOL_SOCKET, SO_ERROR) || "\0\0\0\0");
            if ($err != 0) {
                close_conn($c);
                return;
            }
            $c->{connecting} = 0;
            flush_client_to_upstream($c);
        } elsif (defined $c->{up} && fileno($fh) == fileno($c->{up})) {
            flush_client_to_upstream($c);
        } elsif (fileno($fh) == fileno($c->{client})) {
            flush_upstream_to_client($c);
        }
    }
    finish_conn_if_done($c) unless $c->{closed};
}

sub close_udp_flow {
    my ($flow) = @_;
    return if $flow->{closed};
    $flow->{closed} = 1;
    delete $udp_flows{$flow->{key}};
    delete $handle_owner{fileno($flow->{up})} if defined $flow->{up};
    sel_remove($rsel, $flow->{up}) if defined $flow->{up};
    close($flow->{up}) if defined $flow->{up};
}

sub handle_udp_client {
    my ($listener) = @_;
    my $data;
    my $client_sa = recv($listener, $data, 65535, 0);
    return unless defined $client_sa && length($data) > 0;
    my ($sfam, $saddr, $sport) = parse_sockaddr($client_sa);
    return unless defined $sfam;
    my @orig = natlook($pf, $sfam, IPPROTO_UDP, $saddr, $sport,
        $sfam == AF_INET ? $PROXY_V4 : $PROXY_V6, $PROXY_PORT);
    return unless @orig;
    my ($dfam, $daddr, $dport) = @orig;
    my $src_uid = source_uid_udp($sfam, $saddr, $sport, $dfam, $daddr, $dport);
    my $list = listener_uids(IPPROTO_UDP, $dfam, $daddr, $dport);
    return unless allowed($src_uid, $list);
    my $key = join('|', $sfam, $saddr, $sport, $dfam, $daddr, $dport);
    my $flow = $udp_flows{$key};
    if (!defined $flow) {
        if (keys(%udp_flows) >= $MAX_UDP) {
            my ($oldest_key, $oldest_time);
            for my $k (keys %udp_flows) {
                my $t = $udp_flows{$k}{last};
                if (!defined $oldest_time || $t < $oldest_time) {
                    $oldest_time = $t; $oldest_key = $k;
                }
            }
            close_udp_flow($udp_flows{$oldest_key}) if defined $oldest_key;
        }
        my $up;
        socket($up, $sfam, SOCK_DGRAM, IPPROTO_UDP) or return;
        if ($sfam == AF_INET6) {
            setsockopt($up, $IPPROTO_IPV6, IPV6_V6ONLY, 1);
        }
        bind($up, proxy_sockaddr($sfam, 0)) or do { close($up); return };
        set_nonblock($up) or do { close($up); return };
        my $dest = $sfam == AF_INET
            ? pack_sockaddr_in($dport, inet_pton(AF_INET, $daddr))
            : pack_sockaddr_in6($dport, inet_pton(AF_INET6, $daddr), 0, 0);
        # Leave the socket unconnected: a wildcard-bound peer replies from the proxy alias on loopback, not from
        # the destination address, and a connected socket would reject that reply. The reply handler validates
        # the sender address and port instead.
        $flow = {
            key => $key, up => $up, listener => $listener, client_sa => $client_sa,
            dest => $dest, dfam => $dfam, daddr => $daddr, dport => $dport,
            listener_uids => $list, last => time(), closed => 0,
        };
        $udp_flows{$key} = $flow;
        $handle_owner{fileno($up)} = [ 'udp', $flow ];
        sel_add($rsel, $up);
    }
    $flow->{last} = time();
    send($flow->{up}, $data, 0, $flow->{dest});
}

# A wildcard-bound UDP listener on loopback replies from the destination address, which here is the proxy alias.
# A different runner that binds the same port on the proxy alias (or an IPv6 wildcard) could spoof that reply, so
# refuse alias-sourced replies while such a foreign runner socket exists.
sub foreign_runner_on_udp_port {
    my ($fam, $port, $listeners) = @_;
    my %expected = map { $_ => 1 } @$listeners;
    my $wild = wildcard_addr($fam);
    my $proxy = $fam == AF_INET ? $PROXY_V4 : $PROXY_V6;
    my $entries = pcb_entries(IPPROTO_UDP);
    return 1 unless @$entries; # cannot verify the sender: fail closed
    for my $e (@$entries) {
        next unless $e->{lport} == $port;
        my $bound = $e->{lfam} == $fam && ($e->{laddr} eq $wild || $e->{laddr} eq $proxy);
        $bound ||= $fam == AF_INET && $e->{lfam} == AF_INET6 && $e->{laddr} eq '::';
        next unless $bound;
        return 1 if $runners{$e->{uid}} && !$expected{$e->{uid}};
    }
    return 0;
}

sub handle_udp_reply {
    my ($flow) = @_;
    my $data;
    my $peer = recv($flow->{up}, $data, 65535, 0);
    return unless defined $peer && defined $data && length($data) > 0;
    my ($pfam, $paddr, $pport) = parse_sockaddr($peer);
    my $proxy_addr = $flow->{dfam} == AF_INET ? $PROXY_V4 : $PROXY_V6;
    my $valid = defined $pfam && $pfam == $flow->{dfam} && $pport == $flow->{dport}
        && ($paddr eq $flow->{daddr} || $paddr eq $proxy_addr);
    return unless $valid;
    return if $paddr eq $proxy_addr
        && foreign_runner_on_udp_port($flow->{dfam}, $flow->{dport}, $flow->{listener_uids});
    $flow->{last} = time();
    # Send the reply from the proxy listener: pf's rdr state translates its source back to the original listener.
    send($flow->{listener}, $data, 0, $flow->{client_sa});
}

my $last_sweep = time();
my $stop = 0;
$SIG{TERM} = $SIG{INT} = sub { $stop = 1 };

open(my $ready, '>', $READY_FILE) or die "kinhin-netgate: cannot write $READY_FILE: $!\n";
my $pid = $$;
$ready->autoflush(1);
print $ready "$pid\n";
close($ready);

while (!$stop) {
    my ($r, $w) = IO::Select->select($rsel, $wsel, undef, 1);
    for my $fh (@{$r || []}) {
        my $fd = fileno($fh);
        next unless defined $fd;
        if (my $kind = $listener_kind{$fd}) {
            $kind eq 'tcp' ? accept_tcp($fh) : handle_udp_client($fh);
        } elsif (my $owner = $handle_owner{$fd}) {
            if ($owner->[0] eq 'conn') {
                handle_conn_event($owner->[1], $fh, 0);
            } else {
                handle_udp_reply($owner->[1]);
            }
        }
    }
    for my $fh (@{$w || []}) {
        my $fd = fileno($fh);
        next unless defined $fd;
        if (my $owner = $handle_owner{$fd}) {
            handle_conn_event($owner->[1], $fh, 1) if $owner->[0] eq 'conn';
        }
    }
    my $now = time();
    if ($now - $last_sweep >= 5) {
        $last_sweep = $now;
        for my $k (keys %udp_flows) {
            my $flow = $udp_flows{$k};
            close_udp_flow($flow) if $now - $flow->{last} > $UDP_IDLE;
        }
    }
}

unlink $READY_FILE;
for my $c (values %conns) { close_conn($c); }
for my $flow (values %udp_flows) { close_udp_flow($flow); }
for my $s (@listeners) { close($s); }
close($pf);
KINHIN_NETGATE
sudo -n chmod 755 /usr/local/libexec/kinhin-netgate.pl
sudo -n mkdir -p /Library/LaunchDaemons
sudo -n tee /Library/LaunchDaemons/dev.kinhin.netgate.plist >/dev/null <<'KINHIN_PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>dev.kinhin.netgate</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/perl</string>
    <string>/usr/local/libexec/kinhin-netgate.pl</string>
    <string>601</string>
    <string>602</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
</dict>
</plist>
KINHIN_PLIST
sudo -n launchctl bootout system/dev.kinhin.netgate >/dev/null 2>&1 || true
# Removing the ready file after bootout ensures a file left by an old daemon cannot look like the new one.
sudo -n rm -f "$kinhin_gatekeeper_ready"
kinhin_ensure_alias() {
  kinhin_alias_addr="$1"; shift
  sudo -n ifconfig lo0 "$@" >/dev/null 2>&1 && return 0
  # An alias already configured makes SIOCAIFADDR fail with "File exists"; accept that case only.
  ifconfig lo0 2>/dev/null | awk -v a="$kinhin_alias_addr" '{ for (i = 1; i <= NF; i++) if ($i == a) found = 1 } END { exit !found }' && return 0
  kinhin_net_fail "could not add the proxy alias $kinhin_alias_addr to lo0"
}
kinhin_ensure_alias 127.0.0.254 alias 127.0.0.254
kinhin_ensure_alias fd6b:696e:6869:6e00::1 inet6 alias fd6b:696e:6869:6e00::1
kinhin_booted=0
for kinhin_try in $(seq 1 10); do
  if sudo -n launchctl bootstrap system /Library/LaunchDaemons/dev.kinhin.netgate.plist >/dev/null 2>&1; then kinhin_booted=1; break; fi
  # A launchctl bootout that has not finished unloading the old daemon makes bootstrap fail; retry.
  sudo -n launchctl bootout system/dev.kinhin.netgate >/dev/null 2>&1 || true
  sleep 0.1
done
[ "$kinhin_booted" = 1 ] || kinhin_net_fail "could not start the network gatekeeper"
kinhin_ready=0
for kinhin_i in $(seq 1 50); do
  if [ -f "$kinhin_gatekeeper_ready" ]; then kinhin_ready=1; break; fi
  sleep 0.1
done
[ "$kinhin_ready" = 1 ] || kinhin_net_fail "network gatekeeper did not start"

kinhin_rules="$(cat <<KINHIN_PF
no rdr on lo0 inet proto { tcp udp } from 127.0.0.254 to any
no rdr on lo0 inet proto { tcp udp } from any to 127.0.0.254
no rdr on lo0 inet6 proto { tcp udp } from fd6b:696e:6869:6e00::1 to any
no rdr on lo0 inet6 proto { tcp udp } from any to fd6b:696e:6869:6e00::1
rdr on lo0 inet proto { tcp udp } from any to any -> 127.0.0.254 port 45999
rdr on lo0 inet6 proto { tcp udp } from any to any -> fd6b:696e:6869:6e00::1 port 45999
pass out quick on lo0 proto { tcp udp } from 127.0.0.254 to any user root
pass out quick on lo0 proto { tcp udp } from fd6b:696e:6869:6e00::1 to any user root
pass out quick on lo0 proto udp from 127.0.0.254 to 127.0.0.254
pass out quick on lo0 proto udp from fd6b:696e:6869:6e00::1 to fd6b:696e:6869:6e00::1
block drop out quick on lo0 proto { tcp udp } from 127.0.0.254 to any
block drop out quick on lo0 proto { tcp udp } from fd6b:696e:6869:6e00::1 to any
pass in quick on lo0 proto { tcp udp } from any to 127.0.0.254 user root
pass in quick on lo0 proto { tcp udp } from any to fd6b:696e:6869:6e00::1 user root
block drop in quick on lo0 proto { tcp udp } from any to 127.0.0.254
block drop in quick on lo0 proto { tcp udp } from any to fd6b:696e:6869:6e00::1
pass quick on lo0 proto { tcp udp } from any to any
KINHIN_PF
)"
sudo -n pfctl -f /etc/pf.conf >/dev/null 2>&1 || kinhin_net_fail "could not load /etc/pf.conf"
sudo -n pfctl -E >/dev/null 2>&1 || kinhin_net_fail "could not enable pf"
printf '%s\n' "$kinhin_rules" | sudo -n pfctl -a com.apple/kinhin-runners -f - >/dev/null 2>&1 || kinhin_net_fail "pf refused the rules"
kinhin_pf_loaded=1
kinhin_loaded="$(sudo -n pfctl -a com.apple/kinhin-runners -sr 2>/dev/null || true)"
printf '%s\n' "$kinhin_loaded" | grep -q 'pass quick on lo0' || kinhin_net_fail "proxy rules are not loaded"

# Verify the behaviour pf is believed to have: own loopback works, a sibling's does not.
kinhin_marker="kinhin-probe-listener"
kinhin_listen() {
  sudo -n -u "$1" perl -MIO::Socket::IP -e 'alarm 300; my $s = IO::Socket::IP->new(Listen => 8, LocalAddr => $ARGV[0], LocalPort => $ARGV[1], ReuseAddr => 1) or exit 2; while (my $c = $s->accept) { print $c "kinhin\n"; close $c }' "$2" "$3" "$kinhin_marker" >/dev/null 2>&1 &
}
kinhin_connect() {
  sudo -n -u "$1" perl -MIO::Socket::IP -e 'alarm 6; my $s = IO::Socket::IP->new(PeerAddr => $ARGV[0], PeerPort => $ARGV[1], Timeout => 2) or exit 1; my $l = <$s>; exit(defined $l && $l =~ /kinhin/ ? 0 : 1)' "$2" "$3" >/dev/null 2>&1
}
kinhin_listen kinhin-r1 0.0.0.0 49401
kinhin_listen kinhin-r1 ::1 49401
kinhin_listen kinhin-r2 0.0.0.0 49402
kinhin_listen kinhin-r2 ::1 49402
sleep 1
kinhin_hosts="127.0.0.1 ::1"
kinhin_ip="$(ipconfig getifaddr en0 2>/dev/null || true)"
[ -n "$kinhin_ip" ] || kinhin_net_fail "the VM has no address on en0 to probe"
kinhin_hosts="$kinhin_hosts $kinhin_ip"
kinhin_reach_own() {
  kinhin_connect kinhin-r1 "$kinhin_host" 49401 || kinhin_net_fail "runner 1 lost its own loopback service on $kinhin_host"
  kinhin_connect kinhin-r2 "$kinhin_host" 49402 || kinhin_net_fail "runner 2 lost its own loopback service on $kinhin_host"
}
for kinhin_host in $kinhin_hosts; do
  kinhin_reach_own
  if kinhin_connect kinhin-r1 "$kinhin_host" 49402; then kinhin_net_fail "runner 1 still reaches runner 2 on $kinhin_host"; fi
  if kinhin_connect kinhin-r2 "$kinhin_host" 49401; then kinhin_net_fail "runner 2 still reaches runner 1 on $kinhin_host"; fi
  # A listener that ended meanwhile would look like one that is out of reach.
  kinhin_reach_own
done
sudo -n pkill -f 'kinhin-probe-[l]istener' >/dev/null 2>&1 || true
set +e
