#!/bin/sh
set -eu

# Docker always uses 127.0.0.11. Podman uses an address on each container network.
nameservers=$(awk '$1 == "nameserver" && $2 !~ /:/ {printf "%s ", $2}' /etc/resolv.conf)
echo "resolver ${nameservers}valid=5s ipv6=off;" > /tmp/resolver.conf
exec nginx -g 'daemon off;'
