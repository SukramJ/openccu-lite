#!/bin/sh
# openccu-lite (tasks 551, 552): the hybrid post-quantum key exchange is pinned, not left to the
# defaults, and the ciphers are modern first with the old ones kept for older clients:
# - sshd (the image's and the recovery system's sshd_config): KexAlgorithms starts with
#   mlkem768x25519-sha256 and keeps curve25519-sha256 as a classic fallback; Ciphers start with
#   chacha20-poly1305 and the aes-gcm pair and keep aes-ctr; MACs put the -etm variants first;
# - lighttpd (sslsettings.conf and the recovery's HTTPS instance): Groups X25519MLKEM768 first,
#   then X25519, secp384r1 and secp256r1.
# When sshd is on this machine, `sshd -t` must accept the image's file.
#
# Usage: sh scripts/testcases/lite-pq-kex-test.sh    (from the fork's checkout)
set -u
HERE=$(cd "$(dirname "$0")/../.." && pwd)
E="$HERE/buildroot-external"
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails+1)); }

KEX='mlkem768x25519-sha256,sntrup761x25519-sha512,sntrup761x25519-sha512@openssh.com,curve25519-sha256,curve25519-sha256@libssh.org,ecdh-sha2-nistp384,ecdh-sha2-nistp256'
CIPHERS='chacha20-poly1305@openssh.com,aes256-gcm@openssh.com,aes128-gcm@openssh.com,aes256-ctr,aes192-ctr,aes128-ctr'
MACS='hmac-sha2-256-etm@openssh.com,hmac-sha2-512-etm@openssh.com,hmac-sha2-256,hmac-sha2-512'
TLS_GROUPS='"Groups" => "X25519MLKEM768:X25519:secp384r1:secp256r1"'

for f in "$E/overlay/base/etc/ssh/sshd_config" "$E/package/recovery-system/external/overlay/base/etc/ssh/sshd_config"; do
  n=${f#"$E"/}
  for kv in "KexAlgorithms $KEX" "Ciphers $CIPHERS" "MACs $MACS"; do
    k=${kv%% *}
    got=$(grep "^$k " "$f")
    [ "$got" = "$kv" ] && ok "$n: $k" || bad "$n: $k is '$got'"
    [ "$(grep -c "^$k " "$f")" = 1 ] && ok "$n: $k set once" || bad "$n: $k set $(grep -c "^$k " "$f") times"
  done
done
case "$KEX" in mlkem768x25519-sha256,*) ok "the PQ hybrid comes first";; *) bad "the PQ hybrid is not first";; esac
case ",$KEX," in *,curve25519-sha256,*) ok "a classic key exchange stays";; *) bad "no classic key exchange";; esac
case ",$CIPHERS," in *,aes128-ctr,*) ok "aes-ctr stays for old clients";; *) bad "aes-ctr dropped";; esac

for f in "$E/overlay/base/etc/lighttpd/conf.d/sslsettings.conf" "$E/package/recovery-system/external/overlay/base/etc/init.d/S51lighttpd-ssl"; do
  n=${f#"$E"/}
  grep -qF "$TLS_GROUPS" "$f" && ok "$n: Groups" || bad "$n: no $TLS_GROUPS"
done

if command -v sshd >/dev/null 2>&1 || [ -x /usr/sbin/sshd ]; then
  SSHD=$(command -v sshd || echo /usr/sbin/sshd)
  T=$(mktemp -d)
  ssh-keygen -q -t ed25519 -N '' -f "$T/hk" >/dev/null 2>&1
  sed -e "s#^\#HostKey /etc/ssh/ssh_host_ed25519_key#HostKey $T/hk#" -e 's#^Include .*##' "$E/overlay/base/etc/ssh/sshd_config" >"$T/c"
  if out=$("$SSHD" -t -f "$T/c" 2>&1); then ok "sshd -t accepts the image's sshd_config"
  else
    # an sshd older than 9.9 does not know mlkem768x25519-sha256: say so, the image's is 10.6
    case "$out" in *mlkem768x25519*|*"Bad SSH2 KexAlgorithms"*) echo "skip sshd -t: this machine's sshd is too old for the list ($("$SSHD" -V 2>&1 | head -1))";;
      *) bad "sshd -t: $out";; esac
  fi
  rm -rf "$T"
else
  echo "skip sshd -t: no sshd on this machine"
fi

[ "$fails" = 0 ] && { echo "lite-pq-kex-test: all ok"; exit 0; }
echo "lite-pq-kex-test: $fails failure(s)"; exit 1
