#!/bin/sh
set -eu
umask 077
: "${DATABASE_URL:?DATABASE_URL required}"
: "${1:?Specify a new backup filename}"
(set -C; : > "$1")
if ! pg_dump --format=custom --no-owner --no-acl --dbname="$DATABASE_URL" --file="$1"; then rm -f -- "$1"; exit 1; fi
