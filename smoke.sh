#!/bin/sh
# Offline simulation only. Replace absolute router paths in a disposable copy.
set -eu
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
mkdir "$t/out" "$t/bin"
cp build.py allow.txt deny.txt "$t/out/"
sed "s|/etc/r3g-dns|$t/out|g;s|/tmp/r3g-dns.lock|$t/lock|g;s|/etc/init.d/dnsmasq|true|g" update.sh > "$t/check"
cd "$t/out"
echo https://example.invalid >url
: >active
cat >"$t/bin/curl" <<'EOF'
#!/bin/sh
while [ "$2" != "-o" ]; do shift; done
cp "${1##*/}" "$3"
EOF
cat >"$t/bin/nslookup" <<'EOF'
#!/bin/sh
[ ! -e broken ] || exit 1
echo 'Address: 0.0.0.0'
EOF
chmod +x "$t/bin/"*
export PATH="$t/bin:$PATH"
make_list(){
    awk -v n="$1" 'BEGIN{for(i=1;i<=n;i++) print "127.0.0.1 ad" i ".test"}' > raw
    python3 build.py raw
    sha256sum ads.hosts >ads.sha256
}
run(){ sh "$t/check" "$@"; }
make_list 1500
run
cp active good
run
echo rubbish >>ads.hosts
if run; then exit 1; fi
sha256sum ads.hosts >ads.sha256
if run; then exit 1; fi
make_list 2500
if run; then exit 1; fi
make_list 1600
touch broken
if run; then exit 1; fi
cmp active good
rm broken
run
run rollback
cmp active good
run disable
test ! -s active
echo 'Simulation OK'
