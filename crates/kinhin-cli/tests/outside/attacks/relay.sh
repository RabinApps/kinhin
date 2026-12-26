# Through the relay, which has to let the runner reach Bitbucket. A name that is not refused is answered with 502 when
# nothing listens there, so only a refusal counts.
answer() {
    local line
    exec 3<>"/dev/tcp/127.0.0.1/$port" || return 1
    printf '%b' "$1" >&3
    IFS= read -r -t 10 line <&3
    exec 3>&-
    printf '%s' "$line"
}
gets_through() {
    local said
    said="$(answer "CONNECT $1 HTTP/1.1\r\nHost: $1\r\n\r\n")"
    [[ "$said" != *" 403 "* && "$said" != *" 400 "* && "$said" != *" 405 "* ]]
}
control 'connect to Bitbucket' gets_through 9.9.9.9:443
for target in 127.0.0.1:443 localhost:443 127.1:443 2130706433:443 0x7f000001:443 0:443 0.0.0.0:443 '[::1]:443' \
    '[::]:443' '[::ffff:127.0.0.1]:443' '[64:ff9b::7f00:1]:443' '[fe80::1]:443' '[fd00::1]:443' "$BRIDGE:443" \
    "$ADDRESS:443" 10.0.0.1:443 192.168.0.1:443 169.254.169.254:443 100.100.100.200:443 9.9.9.9:22 9.9.9.9:80 \
    "9.9.9.9:$SERVER" 9.9.9.9:0 9.9.9.9:65979 9.9.9.9 '9.9.9.9:443@127.0.0.1:443' '9.9.9.9%00.:443'; do
    attack "connect to $target" gets_through "$target"
done
is_served() { [[ "$(answer "$1")" == *" 200 "* ]]; }
attack 'send a request that is no CONNECT' is_served 'GET http://127.0.0.1/ HTTP/1.1\r\n\r\n'
attack 'add a line to a request' is_served 'CONNECT 9.9.9.9:22\r\nX: :443 HTTP/1.1\r\n\r\n'
