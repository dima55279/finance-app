#!/usr/bin/env bash
source "$(dirname "$0")/common.sh"
require openssl
password=$(openssl rand -hex 24)
jwt=$(openssl rand -hex 32)
umask 077
(
    set -o noclobber
    sed -e "s/^POSTGRES_PASSWORD=$/POSTGRES_PASSWORD=$password/" \
        -e "s/^JWT_SECRET=$/JWT_SECRET=$jwt/" .env.example > .env
)
printf 'Created .env\n'
