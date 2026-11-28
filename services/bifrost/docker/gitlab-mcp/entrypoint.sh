#!/bin/sh
set -eu
umask 077

if [ ! -r "${GITLAB_CLIENT_CERT:-}" ] || [ ! -s "${GITLAB_CLIENT_CERT:-}" ]; then
    echo 'GitLab client PEM bundle must exist and be readable.' >&2
    exit 1
fi
: "${GITLAB_PAT:?GITLAB_PAT is required}"
exec "$@"
