# a throwaway local database that looks like Supabase
export PATH=/usr/lib/postgresql/16/bin:$PATH; D=/tmp/dwpg; mkdir -p $D; chown postgres $D
[ -d $D/data ] || su postgres -c "PATH=$PATH initdb -D $D/data -A trust >/dev/null"
su postgres -c "PATH=$PATH pg_ctl -D $D/data -o '-p 5599 -k $D' -l $D/log status >/dev/null || PATH=$PATH pg_ctl -D $D/data -o '-p 5599 -k $D' -l $D/log -w start >/dev/null"
P="psql -h $D -p 5599 -U postgres -v ON_ERROR_STOP=1 -q"
$P -c "drop database if exists dw" -c "create database dw"
$P -c "do \$\$ begin create role anon nologin; create role authenticated nologin; exception when duplicate_object then null; end \$\$"
$P -d dw -c "create schema extensions; create extension pgcrypto schema extensions; grant usage on schema public, extensions to anon"
$P -d dw -f schema.sql && echo schema ok
