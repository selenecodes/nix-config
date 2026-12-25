#!/usr/bin/env bash
# Usage: firewall-rules.sh <host>-<default|reachable|off> <ruleset> <address of gayming>
# Runs as root of a new user, network and mount namespace. See firewall-rules.nix.
set -euo pipefail
scenario=$1 ruleset=$2 gaymingAddress=$3
host=${scenario%-*} mode=${scenario##*-}
ipv6=true
if [[ ! -d /proc/sys/net/ipv6 ]]; then
  ipv6=false
  echo "SKIP all IPv6 checks: this kernel has no IPv6"
fi

# The "outside" namespace is every other machine: the home network, a public address and,
# behind tailscale0, the tailnet. "container" and "other" are containers on two
# Docker networks, "podman" is one of rootful Podman.
work=$(mktemp -d)
mount -t tmpfs tmpfs "$work"
for ns in outside tailnet container other podman; do
  touch "$work/$ns"
  unshare --net="$work/$ns" true
done
trap 'kill $(jobs -p) 2> /dev/null || true' EXIT
in_ns() { local ns=$1; shift; if [[ $ns == host ]]; then "$@"; else nsenter --net="$work/$ns" "$@"; fi; }

# address <namespace> <address> <interface>
address() {
  if [[ $2 != *:* ]]; then in_ns "$1" ip address add "$2" dev "$3"
  elif $ipv6; then in_ns "$1" ip address add "$2" dev "$3" nodad
  fi
}
default_route() { # <namespace> <gateway>
  if [[ $2 != *:* ]] || $ipv6; then in_ns "$1" ip route add default via "$2"; fi
}

# link <host interface> <namespace> <host IPv4> <host IPv6> <peer IPv4> <peer IPv6>
link() {
  ip link add "$1" type veth peer name eth0 netns "$work/$2"
  address host "$3" "$1"
  address host "$4" "$1"
  ip link set "$1" up
  in_ns "$2" ip link set lo up
  address "$2" "$5" eth0
  address "$2" "$6" eth0
  in_ns "$2" ip link set eth0 up
  default_route "$2" "${3%/*}"
  default_route "$2" "${4%/*}"
}

lan4=10.10.7.7 lan6=fd10::7
if [[ $host == gayming ]]; then lan4=$gaymingAddress; fi
public4=203.0.113.9 public6=2001:db8::9
tail4=100.64.0.2 tail6=fd7a:115c:a1e0::2

ip link set lo up
echo 1 > /proc/sys/net/ipv4/ip_forward
if $ipv6; then echo 1 > /proc/sys/net/ipv6/conf/all/forwarding; fi
link lan0 outside "$lan4/16" "$lan6/64" 10.10.1.5/16 fd10::5/64
link tailscale0 tailnet 100.64.0.1/10 fd7a:115c:a1e0::1/48 "$tail4/10" "$tail6/48"
link docker0 container 172.17.0.1/16 fd17::1/64 172.17.0.2/16 fd17::2/64
link br-0123456789ab other 172.18.0.1/16 fd18::1/64 172.18.0.2/16 fd18::2/64
link podman0 podman 10.88.0.1/16 fd88::1/64 10.88.0.2/16 fd88::2/64
address outside "$public4/32" lo
address outside "$public6/128" lo
default_route host 10.10.1.5
default_route host fd10::5
if [[ $host != gayming ]]; then address outside "$gaymingAddress/16" eth0; fi

# What Docker adds: published ports 5432 and 3000, and NAT for outgoing traffic.
nft -f - << 'NFT'
table inet fake-docker {
  chain prerouting {
    type nat hook prerouting priority dstnat;
    fib daddr type local meta nfproto ipv4 tcp dport { 5432, 3000 } dnat ip to 172.17.0.2
    fib daddr type local meta nfproto ipv6 tcp dport { 5432, 3000 } dnat ip6 to fd17::2
  }
  chain postrouting {
    type nat hook postrouting priority srcnat;
    iifname { "docker0", "br-*", "podman0" } oifname { "lan0", "tailscale0" } masquerade
  }
}
NFT
nft --check --file "$ruleset"
nft --file "$ruleset"

listen() {
  local ns=$1 port; shift
  for port in "$@"; do
    in_ns "$ns" socat "TCP4-LISTEN:$port,fork,reuseaddr" OPEN:/dev/null &
    if $ipv6; then in_ns "$ns" socat "TCP6-LISTEN:$port,ipv6only=1,fork,reuseaddr" OPEN:/dev/null & fi
  done
}
listen host 22 8000 9999
listen outside 22 53 443 8000
listen tailnet 22 53
listen container 5432 3000
listen other 5432
listen podman 5432

connects() { # <namespace> <address> <port> [source address]
  local family=TCP4 target=$2 source=${4:-}
  if [[ $2 == *:* ]]; then family=TCP6 target="[$2]" source=${4:+[$4]}; fi
  in_ns "$1" socat -u OPEN:/dev/null "$family:$target:$3,connect-timeout=2${source:+,bind=$source}" 2> /dev/null
}
# Wait for the listeners through loopback, which no rule touches.
for listener in host:9999 outside:8000 tailnet:53 container:3000 other:5432 podman:5432; do
  for _ in {1..50}; do
    if connects "${listener%:*}" 127.0.0.1 "${listener#*:}" &&
      { ! $ipv6 || connects "${listener%:*}" ::1 "${listener#*:}"; }; then continue 2; fi
    sleep 0.1
  done
  echo "listener $listener did not start" >&2
  exit 1
done

check() { # <open|closed> <description> <connects arguments>
  local expected=$1 description=$2 actual=closed; shift 2
  if connects "$@"; then actual=open; fi
  if [[ $actual == "$expected" ]]; then
    echo "ok   $description: $actual"
  else
    echo "FAIL $description: $actual, expected $expected"
    touch "$work/failed"
  fi
}
checks=()
expect() {
  if [[ $4 == *:* ]] && ! $ipv6; then return; fi
  check "$@" &
  checks+=($!)
}
when() { if [[ " $1 " == *" $2 "* ]]; then echo open; else echo closed; fi; }

server=$(when gayming "$host")
expect "$server" "home network to SSH" outside "$lan4" 22
expect "$server" "home network to Basalt" outside "$lan4" 8000
expect "$server" "tailnet to SSH, IPv4" tailnet 100.64.0.1 22
expect "$server" "tailnet to SSH, IPv6" tailnet fd7a:115c:a1e0::1 22
expect "$server" "container to Basalt on this host" other 172.18.0.1 8000
expect closed "home network to SSH, IPv6" outside "$lan6" 22
expect closed "home network to Basalt, IPv6" outside "$lan6" 8000
expect closed "home network to another port" outside "$lan4" 9999
expect closed "tailnet to Basalt" tailnet 100.64.0.1 8000
expect closed "public address to SSH, IPv4" outside "$lan4" 22 "$public4"
expect closed "public address to SSH, IPv6" outside "$lan6" 22 "$public6"
expect closed "public address to Basalt" outside "$lan4" 8000 "$public4"
expect closed "container to SSH on this host" container 172.17.0.1 22

published=$(when off "$mode")
expect "$published" "home network to a published port, IPv4" outside "$lan4" 5432
expect "$published" "home network to a published port, IPv6" outside "$lan6" 5432
expect "$published" "public address to a published port" outside "$lan4" 5432 "$public4"
expect "$published" "tailnet to a published port, IPv4" tailnet 100.64.0.1 5432
expect "$published" "tailnet to a published port, IPv6" tailnet fd7a:115c:a1e0::1 5432
expect "$(when "off reachable" "$mode")" "home network to an allowed published port" outside "$lan4" 3000
expect "$(when "off reachable" "$mode")" "tailnet to an allowed published port, IPv6" tailnet fd7a:115c:a1e0::1 3000
expect "$published" "public address to an allowed published port" outside "$lan4" 3000 "$public4"
expect open "container to a published port" other 172.18.0.1 5432

private=$(when off "$mode")
expect open "container to the Internet, IPv4" container "$public4" 443
expect open "container to the Internet, IPv6" container "$public6" 443
expect open "container to a DNS server at home" container 10.10.1.5 53
expect open "container to a DNS server on the tailnet" container "$tail4" 53
expect open "container to another container" container 172.18.0.2 5432
expect "$private" "container to the home network, IPv4" container 10.10.1.5 22
expect "$private" "container to the home network, IPv6" container fd10::5 22
expect "$private" "container to the tailnet, IPv4" container "$tail4" 22
expect "$private" "container to the tailnet, IPv6" container "$tail6" 22
expect open "Podman container to the Internet, IPv4" podman "$public4" 443
expect open "Podman container to the Internet, IPv6" podman "$public6" 443
expect "$private" "Podman container to the home network" podman 10.10.1.5 22
expect "$published" "home network to a Podman container" outside 10.88.0.2 5432

# Other machines that use this host as a router.
routed=$(when off "$mode")
expect "$routed" "home network through this host to the tailnet, IPv4" outside "$tail4" 22
expect "$routed" "home network through this host to the tailnet, IPv6" outside "$tail6" 22
expect "$routed" "tailnet through this host to the home network, IPv4" tailnet 10.10.1.5 22
expect "$routed" "tailnet through this host to the home network, IPv6" tailnet fd10::5 22
expect "$routed" "tailnet through this host to the Internet" tailnet "$public4" 443

if [[ $host != gayming ]]; then
  expect open "container to Basalt on gayming" other "$gaymingAddress" 8000
  expect "$private" "container to SSH on gayming" other "$gaymingAddress" 22
fi

wait "${checks[@]}"
[[ ! -e $work/failed ]]
