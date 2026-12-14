#!/bin/sh
set -eu
D=/etc/r3g-dns
BASE=$(cat "$D/url")
cd "$D"
umask 022
mkdir /tmp/r3g-dns.lock || exit 1
T=/tmp/r3g-dns.lock
trap 'rm -f "$T/list" "$T/hash" "$D/.new" "$D/.bak"; rmdir "$T"' EXIT
trap 'exit 1' INT TERM HUP
fetch() {
    curl --proto '=https' -fsSL --retry 2 --connect-timeout 12 --max-time 75 --max-filesize "$2" "$BASE/$1" -o "$3"
}
validate() {
    [ "$(wc -c < "$1")" -le 2000000 ] || return 1
    awk '
    NF!=2 || length($2)>253 || $2 !~ /^[a-z0-9.-]+$/ || $2 !~ /\./ || $2 ~ /(^|\.)[.-]|[.-](\.|$)/ {exit 1}
    NR%2==1 {
        if ($1!="0.0.0.0") exit 1
        h=$2
        n=split(h,a,"[.]")
        if(a[n] ~ /^[0-9]+$/) exit 1
        for(i=1;i<=n;i++) if(length(a[i])>63) exit 1
    }
    NR%2==0 && ($1!="::" || h!=$2) {exit 1}
    END {if(NR<2000 || NR>40000 || NR%2) exit 1}' "$1"
}
case "${1:-update}" in
update)
    fetch ads.sha256 256 "$T/hash"
    fetch ads.hosts 2000000 "$T/list"
    want=$(awk 'NR==1 {print $1}' "$T/hash")
    got=$(sha256sum "$T/list" | cut -d' ' -f1)
    [ "$got" = "$want" ] || { echo 'SHA256 mismatch'; exit 1; }
    validate "$T/list" || { echo 'Format or size rejected'; exit 1; }
    if [ -s active ]; then
        old=$(wc -l <active)
        new=$(wc -l <"$T/list")
        [ $((new*100)) -ge $((old*60)) ] && [ $((new*100)) -le $((old*140)) ] || { echo 'Count changed over 40%'; exit 1; }
    fi
    ;;
rollback) cp previous "$T/list" ;;
disable) : > "$T/list" ;;
*) exit 2 ;;
esac
if cmp -s active "$T/list"; then echo 'Unchanged'; exit 0; fi
cp "$T/list" .new
cp active .bak
mv .bak previous
mv .new active
probe() {
    /etc/init.d/dnsmasq restart || return 1
    sleep 3
    nslookup example.org 127.0.0.1 >/dev/null 2>&1 || return 1
    if [ -s active ]; then
        name=$(head -n 1 active | cut -d' ' -f2)
        nslookup "$name" 127.0.0.1 2>&1 | grep -Fq '0.0.0.0' || return 1
    fi
}
if ! probe; then
    cp previous .new
    mv .new active
    /etc/init.d/dnsmasq restart
    echo 'Probe failed. Restored prior file. Check upstream DNS.'
    exit 1
fi
echo "Active lines: $(wc -l <active)"
