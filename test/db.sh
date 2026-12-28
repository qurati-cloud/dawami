# a throwaway local database that looks like Supabase
export PATH=/usr/lib/postgresql/16/bin:$PATH; D=/tmp/dwpg; mkdir -p $D; chown postgres $D
[ -d $D/data ] || su postgres -c "PATH=$PATH initdb -D $D/data -A trust >/dev/null"
su postgres -c "PATH=$PATH pg_ctl -D $D/data -o '-p 5599 -k $D' -l $D/log status >/dev/null || PATH=$PATH pg_ctl -D $D/data -o '-p 5599 -k $D' -l $D/log -w start >/dev/null"
P="psql -h $D -p 5599 -U postgres -v ON_ERROR_STOP=1 -q"
$P -c "drop database if exists dw" -c "create database dw"
$P -c "do \$\$ begin create role anon nologin; create role authenticated nologin; exception when duplicate_object then null; end \$\$"
$P -d dw -c "create schema extensions; create extension pgcrypto schema extensions; grant usage on schema public, extensions to anon"
$P -d dw -f schema.sql && $P -d dw -c "create table app_config(id int primary key, admin_hash text, admin_ids text, price numeric, price_year numeric, price_life numeric, free_months int, lock_days int, commission numeric); insert into app_config values (1, extensions.crypt('admin-test-pass', extensions.gen_salt('bf')), '03999999, boss@example.com', 4, 40, 150, 1, 15, 50)" && $P -d dw -f admin.sql && echo schema ok
