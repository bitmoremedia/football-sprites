#!/usr/bin/env bash
# A certificate for serving the page to this network over https.
#
#   tools/https_cert.sh            makes what is missing, and says where it is
#   tools/https_cert.sh --again    a new server certificate (this Mac's address changed)
#
# WHY. From iOS 27, Safari runs a page that came over plain http:// without its fast
# engine (WebKit bug 324968: "Enhanced Security", and meant): the match is then some
# thirty times slower on an iPad. Over https:// it is as it was. A browser only takes
# https from a server whose certificate it trusts, so:
#
#   * a certificate AUTHORITY of this Mac's own is made, once (ca.crt, and its key);
#   * each device is told to trust it, once: open ca.crt on it, install the profile
#     (Settings, Profile Downloaded), then switch it on under Settings, General, About,
#     Certificate Trust Settings;
#   * the server's certificate (server.crt, server.key) is signed by it, for this Mac's
#     addresses on the network and its .local name. tools/serve_web.py PORT FOLDER
#     server.crt server.key then serves over https.
#
# The authority's key could sign for any site a device that trusts it visits, so it is
# kept out of the repository (~/.football-sprites/https, readable by you alone) and the
# authority is held to private networks: it can only sign for 192.168.x.x, 10.x.x.x,
# 172.16-31.x.x, this machine itself and .local names. Never copy ca.key anywhere.
set -euo pipefail

DIR="${FOOTBALL_SPRITES_HTTPS:-$HOME/.football-sprites/https}"
again=0
[[ "${1:-}" == "--again" ]] && again=1

command -v openssl >/dev/null || { echo "https_cert.sh: openssl is not installed" >&2; exit 1; }
mkdir -p "$DIR"
chmod 700 "$DIR"
cd "$DIR"
umask 077

if [[ ! -f ca.key || ! -f ca.crt ]]; then
	cat > ca.cnf <<'CNF'
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = football-sprites local pages (this Mac only)
[ext]
basicConstraints = critical, CA:TRUE, pathlen:0
keyUsage = critical, keyCertSign, cRLSign
subjectKeyIdentifier = hash
nameConstraints = critical, @names
[names]
permitted;IP.1 = 192.168.0.0/255.255.0.0
permitted;IP.2 = 10.0.0.0/255.0.0.0
permitted;IP.3 = 172.16.0.0/255.240.0.0
permitted;IP.4 = 127.0.0.0/255.0.0.0
permitted;DNS.1 = local
permitted;DNS.2 = localhost
CNF
	openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 3650 -config ca.cnf -keyout ca.key -out ca.crt 2>/dev/null
	again=1
	echo "https_cert.sh: made this Mac's certificate authority" >&2
fi

if ((again)) || [[ ! -f server.key || ! -f server.crt ]]; then
	names="DNS:localhost, IP:127.0.0.1"
	host="$(scutil --get LocalHostName 2>/dev/null || true)"
	[[ -n "$host" ]] && names="$names, DNS:$host.local"
	for dev in en0 en1 en2; do
		ip="$(ipconfig getifaddr "$dev" 2>/dev/null || true)"
		[[ -n "$ip" ]] && names="$names, IP:$ip"
	done
	cat > server.cnf <<CNF
[req]
distinguished_name = dn
prompt = no
[dn]
CN = football-sprites page server
[ext]
basicConstraints = critical, CA:FALSE
keyUsage = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth
subjectAltName = $names
authorityKeyIdentifier = keyid
CNF
	openssl req -new -newkey rsa:2048 -nodes -sha256 -config server.cnf -keyout server.key -out server.csr 2>/dev/null
	# (iOS takes no server certificate good for longer than 825 days)
	openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial -sha256 -days 800 \
		-extfile server.cnf -extensions ext -out server.crt 2>/dev/null
	rm -f server.csr
	echo "https_cert.sh: made the server's certificate, for: $names" >&2
fi

openssl verify -CAfile ca.crt server.crt >/dev/null || { echo "https_cert.sh: the server's certificate does not check out against the authority" >&2; exit 1; }
chmod 600 ca.key server.key
echo "$DIR"
