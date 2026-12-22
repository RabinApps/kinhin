#!/bin/bash
# Creates a self-signed local code-signing certificate in your login keychain,
# so local builds keep one stable code identity across rebuilds and the
# Keychain "Always Allow" answer survives them. Run this yourself in
# Terminal.app: the import and partition steps ask for your keychain password.
# Do not wrap it in launchd or a supervisor.
#
# Only /usr/bin/codesign may use the key: the import has no -A, has
# -T /usr/bin/codesign, and -x (non-extractable). The certificate is
# CA:false with codeSigning as its only extended key usage, trusted for code
# signing only, in the login keychain only. The build stays not notarized,
# like an ad-hoc build. Trade-off: after one Always Allow, any binary signed
# with this key and the same identifier can read your kinhin tokens without
# prompting. Keep the key in the login keychain; never commit it. Deleting the
# certificate only stops future signing, not access already approved. To revoke
# that, remove kinhin from each token item's Access Control list in Keychain
# Access, or revoke the tokens at the forge (see docs/install.md).
set -euo pipefail

NAME="Kinhin Local Signing"
LOGIN_KC="$HOME/Library/Keychains/login.keychain-db"

# Outside a terminal nobody can type the keychain password, so the security
# commands below would wait forever on a hidden prompt. Fail fast instead.
if [ ! -t 0 ] || [ ! -t 1 ] || [ ! -r /dev/tty ] || [ ! -w /dev/tty ]; then
    echo "ERROR: local-signing-setup.sh does not appear to be running in a terminal." >&2
    echo "Run it yourself in Terminal.app: scripts/local-signing-setup.sh" >&2
    exit 1
fi

# apple:coder is the partition /usr/bin/codesign requests; -s -l scopes the
# change to this key, for signing only. Idempotent, so a re-run after an
# interrupted first run applies it instead of claiming "already set up".
apply_partition_list() {
    echo "==> allowing codesign to use the key (you may be asked for your password)"
    if ! security set-key-partition-list -S apple-tool:,apple:coder -s -l "$NAME" "$LOGIN_KC"; then
        echo "NOTE: the partition step failed. Run this command in Terminal.app:" >&2
        echo "  security set-key-partition-list -S apple-tool:,apple:coder -s -l \"$NAME\" \"$LOGIN_KC\"" >&2
        return 1
    fi
}

if security find-identity -v -p codesigning 2>/dev/null | grep -q "\"$NAME\""; then
    echo "==> '$NAME' is already in your keychain; checking the codesign partition list."
else
    TMP="$(mktemp -d)"
    trap 'rm -rf "$TMP"' EXIT
    cat > "$TMP/cert.cnf" <<'EOF'
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = Kinhin Local Signing
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = codeSigning
EOF
    echo "==> creating a self-signed code-signing certificate: $NAME"
    openssl genrsa -out "$TMP/key.pem" 2048 2>/dev/null
    openssl req -new -x509 -key "$TMP/key.pem" -out "$TMP/cert.pem" \
        -days 3650 -config "$TMP/cert.cnf" 2>/dev/null
    # Throwaway export password for the seconds the import takes. Passed via
    # the environment so it does not sit in openssl's process arguments.
    P12_PASS="$(openssl rand -hex 32)"
    export P12_PASS
    openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
        -name "$NAME" -out "$TMP/cert.p12" -passout env:P12_PASS 2>/dev/null
    echo "==> importing into your login keychain (you may be asked for your password)"
    if ! security import "$TMP/cert.p12" -P "$P12_PASS" -x -T /usr/bin/codesign -k "$LOGIN_KC"; then
        echo "FATAL: import failed (is the login keychain unlocked?). Try again in Terminal.app." >&2
        exit 1
    fi
    unset P12_PASS
    # Trust it for code signing on this Mac only. Not fatal if this fails;
    # the check below reports that case.
    security add-trusted-cert -r trustRoot -p codeSign -k "$LOGIN_KC" "$TMP/cert.pem" || true
fi

# A failed partition step means codesign will prompt for the password on
# every build, so the setup is not done. Say so and stop.
if ! apply_partition_list; then
    exit 1
fi

if security find-identity -v -p codesigning 2>/dev/null | grep -q "\"$NAME\""; then
    echo "==> done: '$NAME' is a valid signing identity."
    echo "    Build with: KINHIN_LOCAL_SIGNING=1 scripts/build-app.sh"
    echo "    Or run:       KINHIN_LOCAL_SIGNING=1 scripts/dev-run.sh"
    echo "    Approve the first locally signed build once (Always Allow); later"
    echo "    rebuilds keep that approval."
else
    echo "FATAL: '$NAME' was imported but is not listed as valid. Check Keychain Access:" >&2
    echo "  search '$NAME', open it, and set Trust > Code Signing to Always Trust." >&2
    echo "  If more than one certificate has this name, delete the duplicates." >&2
    exit 1
fi
