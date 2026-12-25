-- دوامي (Dawami): attendance. Everything goes through the functions below; the tables are closed to the browser.
create table public.dw_orgs(
  id uuid primary key default gen_random_uuid(), name text not null, phone text not null, phone_norm text not null unique,
  pass_hash text not null, tz text not null default 'Asia/Beirut', lat double precision, lng double precision, loc_acc int,
  radius int not null default 100, grace int not null default 5, mode text not null default 'min' check (mode in ('min','q15')),
  secret text not null default encode(extensions.gen_random_bytes(16),'hex'),
  fails int not null default 0, locked_until timestamptz, active boolean not null default true, created_at timestamptz not null default now());
create table public.dw_emps(
  id uuid primary key default gen_random_uuid(), org_id uuid not null references public.dw_orgs(id) on delete cascade,
  name text not null, phone text not null default '', code text not null unique, pin_hash text,
  show_pay boolean not null default true, from_d date not null, full_first boolean not null default true, active boolean not null default true,
  fails int not null default 0, locked_until timestamptz, created_at timestamptz not null default now());
create index on public.dw_emps(org_id);
-- salary and hours, kept per month so that a raise never changes an old pay slip
create table public.dw_terms(emp_id uuid not null references public.dw_emps(id) on delete cascade, month text not null, data jsonb not null, primary key(emp_id, month));
create table public.dw_sess(token_hash text primary key, org_id uuid not null references public.dw_orgs(id) on delete cascade,
  emp_id uuid references public.dw_emps(id) on delete cascade, created_at timestamptz not null default now());
create index on public.dw_sess(org_id); create index on public.dw_sess(emp_id);
create table public.dw_events(id uuid primary key, emp_id uuid not null references public.dw_emps(id) on delete cascade,
  k text not null check (k in ('in','out')), t timestamptz not null, d date not null, m int not null,
  how text not null, dist int, acc int, off boolean not null default false, saved_at timestamptz not null default now());
create index on public.dw_events(emp_id, d);
create table public.dw_days(emp_id uuid not null references public.dw_emps(id) on delete cascade, d date not null,
  leave text check (leave in ('pending','paid','unpaid')), reason text, note text, asked boolean not null default false,
  why text, why_st text check (why_st in ('pending','kept')), waived boolean not null default false, primary key(emp_id, d));
create table public.dw_adv(id uuid primary key default gen_random_uuid(), emp_id uuid not null references public.dw_emps(id) on delete cascade,
  d date not null, a numeric not null check (a > 0), note text not null default '');
create index on public.dw_adv(emp_id, d);
do $$ declare t text; begin foreach t in array array['dw_orgs','dw_emps','dw_terms','dw_sess','dw_events','dw_days','dw_adv'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); end loop; end $$;

-- helpers (not callable from the browser)
create function public.dw__h(p text) returns text language sql immutable set search_path to '' as
$$ select encode(extensions.digest(coalesce(p,''),'sha256'),'hex') $$;
create function public.dw__phone(p text) returns text language plpgsql immutable set search_path to '' as $$
declare s text := regexp_replace(translate(coalesce(p,''),'٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹','01234567890123456789'),'\D','','g'); begin
  s := regexp_replace(s,'^00',''); if s ~ '^961' and length(s) >= 10 then s := substr(s,4); end if; return regexp_replace(s,'^0+',''); end $$;
create function public.dw__code() returns text language plpgsql volatile set search_path to '' as $$
declare a text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; b bytea; r text; i int; begin
  loop b := extensions.gen_random_bytes(8); r := ''; for i in 0..7 loop r := r || substr(a, 1 + get_byte(b,i) % 31, 1); end loop;
    exit when not exists(select 1 from public.dw_emps where code = r); end loop; return r; end $$;
create function public.dw__token(p_org uuid, p_emp uuid) returns text language plpgsql volatile set search_path to '' as $$
declare k text := encode(extensions.gen_random_bytes(24),'hex'); begin
  if p_emp is not null then delete from public.dw_sess where emp_id = p_emp; end if;  -- one phone per employee
  insert into public.dw_sess(token_hash, org_id, emp_id) values (public.dw__h(k), p_org, p_emp); return k; end $$;
create function public.dw__boss(p text) returns public.dw_orgs language plpgsql stable set search_path to '' as $$
declare o public.dw_orgs; begin
  select g.* into o from public.dw_sess s join public.dw_orgs g on g.id = s.org_id where s.token_hash = public.dw__h(p) and s.emp_id is null and g.active;
  if o.id is null then raise exception 'denied'; end if; return o; end $$;
create function public.dw__emp(p text) returns public.dw_emps language plpgsql stable set search_path to '' as $$
declare e public.dw_emps; begin
  select x.* into e from public.dw_sess s join public.dw_emps x on x.id = s.emp_id join public.dw_orgs g on g.id = x.org_id
   where s.token_hash = public.dw__h(p) and x.active and g.active;
  if e.id is null then raise exception 'denied'; end if; return e; end $$;
create function public.dw__own(p_org uuid, p_emp uuid) returns public.dw_emps language plpgsql stable set search_path to '' as $$
declare e public.dw_emps; begin select * into e from public.dw_emps where id = p_emp and org_id = p_org;
  if e.id is null then raise exception 'denied'; end if; return e; end $$;
create function public.dw__terms(p_emp uuid) returns jsonb language sql stable set search_path to '' as
$$ select data from public.dw_terms where emp_id = p_emp order by month desc limit 1 $$;
create function public.dw__daycode(p_secret text, p_d date) returns text language sql immutable set search_path to '' as
$$ select lpad((('x'||substr(public.dw__h(p_secret||'|'||p_d::text),1,7))::bit(28)::int % 1000000)::text, 6, '0') $$;
create function public.dw__dist(a1 float8, o1 float8, a2 float8, o2 float8) returns float8 language sql immutable set search_path to '' as
$$ select 2*6371000*asin(least(1,sqrt(power(sin(radians(a2-a1)/2),2)+cos(radians(a1))*cos(radians(a2))*power(sin(radians(o2-o1)/2),2)))) $$;
create function public.dw__month(p text) returns date language plpgsql immutable set search_path to '' as $$
begin if p is null or p !~ '^20\d\d-(0[1-9]|1[0-2])$' then raise exception 'bad month'; end if; return (p||'-01')::date; end $$;
-- which working day an event belongs to: shifts that pass midnight stay on the day they began
create function public.dw__place(p_emp uuid, p_k text, p_t timestamptz, p_tz text, out d date, out m int) language plpgsql stable set search_path to '' as $$
declare l timestamp := p_t at time zone p_tz; o record; tr jsonb := public.dw__terms(p_emp); s int; e int; begin
  d := l::date; m := extract(hour from l)::int*60 + extract(minute from l)::int;
  if p_k = 'out' then
    select x.d, x.k, x.t into o from public.dw_events x where x.emp_id = p_emp and x.t < p_t order by x.t desc limit 1;
    if o.k = 'in' and o.d = d - 1 and p_t - o.t < interval '18 hours' then d := d - 1; m := m + 1440; end if;
  else s := (tr->>'start')::int; e := (tr->>'end')::int;
    if e <= s and m < e then d := d - 1; m := m + 1440; end if;
  end if; end $$;
create function public.dw__data(p_emps uuid[], p_month text) returns jsonb language sql stable set search_path to '' as $$
  select jsonb_build_object(
   'ev', coalesce((select jsonb_agg(jsonb_build_object('id',id,'e',emp_id,'k',k,'d',d,'m',m,'how',how,'dist',dist,'off',off) order by t) from public.dw_events where emp_id = any(p_emps) and d >= public.dw__month(p_month) and d < public.dw__month(p_month) + interval '1 month'),'[]'),
   'days', coalesce((select jsonb_agg(jsonb_build_object('e',emp_id,'d',d,'leave',leave,'reason',reason,'note',note,'asked',asked,'why',why,'why_st',why_st,'waived',waived)) from public.dw_days where emp_id = any(p_emps) and d >= public.dw__month(p_month) and d < public.dw__month(p_month) + interval '1 month'),'[]'),
   'adv', coalesce((select jsonb_agg(jsonb_build_object('id',id,'e',emp_id,'d',d,'a',a,'note',note) order by d) from public.dw_adv where emp_id = any(p_emps) and d >= public.dw__month(p_month) and d < public.dw__month(p_month) + interval '1 month'),'[]')) $$;

-- the manager: account
alter table public.dw_orgs add column need_loc boolean not null default true, add column mail text not null default '';
create function public.dw_signup(p_name text, p_phone text, p_pass text, p_tz text) returns text language plpgsql security definer set search_path to '' as $$
declare o uuid; n text := public.dw__phone(p_phone); begin
  if length(trim(coalesce(p_name,''))) not between 1 and 80 then raise exception 'name'; end if;
  if length(n) not between 7 and 15 then raise exception 'phone'; end if;
  if length(coalesce(p_pass,'')) not between 6 and 72 then raise exception 'short'; end if;
  if not exists(select 1 from pg_catalog.pg_timezone_names where name = p_tz) then p_tz := 'Asia/Beirut'; end if;
  if (select count(*) from public.dw_orgs where created_at > now() - interval '1 day') >= 200 then raise exception 'busy'; end if;
  if exists(select 1 from public.dw_orgs where phone_norm = n) then raise exception 'taken'; end if;
  insert into public.dw_orgs(name, phone, phone_norm, pass_hash, tz) values (trim(p_name), trim(p_phone), n, extensions.crypt(p_pass, extensions.gen_salt('bf')), p_tz) returning id into o;
  return public.dw__token(o, null); end $$;
create function public.dw_login(p_phone text, p_pass text) returns jsonb language plpgsql security definer set search_path to '' as $$
declare o public.dw_orgs; begin
  select * into o from public.dw_orgs where phone_norm = public.dw__phone(p_phone) for update;
  if o.id is null or not o.active then return '{"err":"denied"}'; end if;
  if o.locked_until > now() then return '{"err":"wait"}'; end if;
  if o.pass_hash <> extensions.crypt(coalesce(p_pass,''), o.pass_hash) then
    update public.dw_orgs set fails = case when fails >= 7 then 0 else fails + 1 end, locked_until = case when fails >= 7 then now() + interval '10 minutes' end where id = o.id;
    return '{"err":"denied"}'; end if;
  update public.dw_orgs set fails = 0, locked_until = null where id = o.id;
  return jsonb_build_object('token', public.dw__token(o.id, null)); end $$;
create function public.dw_logout(p_token text) returns void language sql security definer set search_path to '' as
$$ delete from public.dw_sess where token_hash = public.dw__h(p_token) $$;
create function public.dw_pass(p_token text, p_old text, p_new text) returns void language plpgsql security definer set search_path to '' as $$
declare o public.dw_orgs := public.dw__boss(p_token); begin
  if length(coalesce(p_new,'')) not between 6 and 72 then raise exception 'short'; end if;
  if o.pass_hash <> extensions.crypt(coalesce(p_old,''), o.pass_hash) then raise exception 'wrong'; end if;
  update public.dw_orgs set pass_hash = extensions.crypt(p_new, extensions.gen_salt('bf')) where id = o.id;
  delete from public.dw_sess where org_id = o.id and emp_id is null and token_hash <> public.dw__h(p_token); end $$;

-- the manager: everything for one month
create function public.dw_boss(p_token text, p_month text) returns jsonb language plpgsql security definer set search_path to '' as $$
declare o public.dw_orgs := public.dw__boss(p_token); l timestamp := now() at time zone o.tz; ids uuid[]; begin
  p_month := coalesce(p_month, to_char(l,'YYYY-MM'));
  select coalesce(array_agg(id),'{}') into ids from public.dw_emps where org_id = o.id;
  return public.dw__data(ids, p_month) || jsonb_build_object('month', p_month, 'today', l::date, 'now', extract(hour from l)::int*60+extract(minute from l)::int,
   'org', jsonb_build_object('name',o.name,'phone',o.phone,'tz',o.tz,'lat',o.lat,'lng',o.lng,'acc',o.loc_acc,'mail',o.mail,'radius',o.radius,'grace',o.grace,'mode',o.mode,'need',o.need_loc),
   'code', public.dw__daycode(o.secret, l::date),
   'emps', coalesce((select jsonb_agg(jsonb_build_object('id',e.id,'n',e.name,'phone',e.phone,'code',e.code,'joined',e.pin_hash is not null,'show',e.show_pay,'from',e.from_d,'full',e.full_first,'active',e.active,'lastd',(select max(d) from public.dw_events where emp_id = e.id),
      'terms',(select jsonb_object_agg(month,data) from public.dw_terms t where t.emp_id = e.id)) order by e.created_at) from public.dw_emps e where e.org_id = o.id),'[]'),
   'pend', coalesce((select jsonb_agg(jsonb_build_object('e',y.emp_id,'d',y.d,'leave',y.leave,'reason',y.reason,'note',y.note,'why',y.why,'why_st',y.why_st) order by y.d) from public.dw_days y join public.dw_emps e on e.id = y.emp_id and e.active where e.org_id = o.id and (y.leave = 'pending' or y.why_st = 'pending')),'[]')); end $$;
create function public.dw_org_save(p_token text, p jsonb) returns void language plpgsql security definer set search_path to '' as $$
declare o public.dw_orgs := public.dw__boss(p_token); begin
  update public.dw_orgs set name = coalesce(nullif(left(trim(p->>'name'),80),''),name), radius = greatest(30,least(5000,coalesce((p->>'radius')::int,radius))),
   grace = greatest(0,least(240,coalesce((p->>'grace')::int,grace))), mode = coalesce(p->>'mode',mode), mail = left(coalesce(p->>'mail',mail),300), need_loc = coalesce((p->>'need')::boolean,need_loc),
   lat = case when p ? 'lat' then (p->>'lat')::float8 else lat end, lng = case when p ? 'lat' then (p->>'lng')::float8 else lng end, loc_acc = case when p ? 'lat' then (p->>'acc')::float8::int else loc_acc end where id = o.id; end $$;
create function public.dw_emp_save(p_token text, p_id uuid, p jsonb) returns uuid language plpgsql security definer set search_path to '' as $$
declare o public.dw_orgs := public.dw__boss(p_token); e public.dw_emps; t jsonb := p->'terms'; td date := (now() at time zone o.tz)::date; begin
  if length(trim(coalesce(p->>'n',''))) not between 1 and 80 then raise exception 'name'; end if;
  t := jsonb_build_object('sal',greatest(0,(t->>'sal')::numeric),'cur',case when t->>'cur'='LBP' then 'LBP' else 'USD' end,'trans',greatest(0,(t->>'trans')::numeric),'tc',case when t->>'tc'='LBP' then 'LBP' else 'USD' end,
    'days',(select coalesce(jsonb_agg(distinct v::int),'[]') from jsonb_array_elements_text(t->'days') v where v::int between 0 and 6),'start',(t->>'start')::int,'end',(t->>'end')::int,'ot',coalesce((t->>'ot')::boolean,false));
  if (t->>'start')::int not between 0 and 1439 or (t->>'end')::int not between 0 and 1439 or t->>'start' is null or t->>'end' is null then raise exception 'time'; end if;
  if p_id is null then
    if (select count(*) from public.dw_emps where org_id = o.id) >= 300 then raise exception 'many'; end if;
    insert into public.dw_emps(org_id,name,phone,code,show_pay,from_d,full_first) values (o.id,trim(p->>'n'),left(coalesce(p->>'phone',''),30),public.dw__code(),coalesce((p->>'show')::boolean,true),td,coalesce((p->>'full')::boolean,true)) returning * into e;
  else e := public.dw__own(o.id,p_id);
    update public.dw_emps set name = trim(p->>'n'), phone = left(coalesce(p->>'phone',''),30), show_pay = coalesce((p->>'show')::boolean,true), full_first = coalesce((p->>'full')::boolean,full_first) where id = e.id;
  end if;
  insert into public.dw_terms values (e.id, to_char(td,'YYYY-MM'), t) on conflict (emp_id,month) do update set data = excluded.data;
  return e.id; end $$;
-- stop / bring back an employee (the records stay), or a new code for a new phone or a forgotten PIN
create function public.dw_emp_act(p_token text, p_id uuid, p_act text) returns void language plpgsql security definer set search_path to '' as $$
declare o public.dw_orgs := public.dw__boss(p_token); e public.dw_emps := public.dw__own(o.id,p_id); begin
  if p_act = 'stop' then update public.dw_emps set active = false where id = e.id;
  elsif p_act = 'back' then update public.dw_emps set active = true where id = e.id;
  elsif p_act = 'reset' then update public.dw_emps set code = public.dw__code(), pin_hash = null, fails = 0, locked_until = null where id = e.id;
  else raise exception 'bad'; end if;
  if p_act <> 'back' then delete from public.dw_sess where emp_id = e.id; end if; end $$;
create function public.dw_day_set(p_token text, p_emp uuid, p_d date, p_act text) returns void language plpgsql security definer set search_path to '' as $$
declare o public.dw_orgs := public.dw__boss(p_token); e public.dw_emps := public.dw__own(o.id,p_emp); begin
  insert into public.dw_days(emp_id,d) values (e.id,p_d) on conflict do nothing;
  if p_act in ('paid','unpaid') then update public.dw_days set leave = p_act where emp_id = e.id and d = p_d;
  elsif p_act = 'noleave' then update public.dw_days set leave = null, reason = null, note = null, asked = false where emp_id = e.id and d = p_d;
  elsif p_act = 'waive' then update public.dw_days set waived = true, why_st = null where emp_id = e.id and d = p_d;
  elsif p_act = 'unwaive' then update public.dw_days set waived = false where emp_id = e.id and d = p_d;
  elsif p_act = 'keep' then update public.dw_days set waived = false, why_st = 'kept' where emp_id = e.id and d = p_d;
  else raise exception 'bad'; end if; end $$;
create function public.dw_fix(p_token text, p_emp uuid, p_d date, p_in int, p_out int) returns void language plpgsql security definer set search_path to '' as $$
declare o public.dw_orgs := public.dw__boss(p_token); e public.dw_emps := public.dw__own(o.id,p_emp); r record; begin
  if p_in not between 0 and 1439 or p_out not between 0 and 1439 then raise exception 'time'; end if;
  if p_d > (now() at time zone o.tz)::date then raise exception 'future'; end if;
  if p_in is not null and p_out is not null and p_out <= p_in then p_out := p_out + 1440; end if;
  if p_in is null and p_out is not null then select max(m) mx into r from public.dw_events where emp_id = e.id and d = p_d and k = 'in'; if r.mx is not null and p_out <= r.mx then p_out := p_out + 1440; end if; end if;
  if p_in is not null then delete from public.dw_events where emp_id = e.id and d = p_d and k = 'in';
    insert into public.dw_events(id,emp_id,k,t,d,m,how) values (gen_random_uuid(),e.id,'in',(p_d::timestamp + make_interval(mins => p_in)) at time zone o.tz,p_d,p_in,'mgr'); end if;
  if p_out is not null then delete from public.dw_events where emp_id = e.id and d = p_d and k = 'out';
    insert into public.dw_events(id,emp_id,k,t,d,m,how) values (gen_random_uuid(),e.id,'out',(p_d::timestamp + make_interval(mins => p_out)) at time zone o.tz,p_d,p_out,'mgr'); end if; end $$;
create function public.dw_ev_del(p_token text, p_id uuid) returns void language plpgsql security definer set search_path to '' as $$
declare o public.dw_orgs := public.dw__boss(p_token); begin
  delete from public.dw_events v using public.dw_emps e where v.id = p_id and e.id = v.emp_id and e.org_id = o.id; end $$;
create function public.dw_adv_add(p_token text, p_emp uuid, p_d date, p_a numeric, p_note text) returns void language plpgsql security definer set search_path to '' as $$
declare o public.dw_orgs := public.dw__boss(p_token); e public.dw_emps := public.dw__own(o.id,p_emp); begin
  insert into public.dw_adv(emp_id,d,a,note) values (e.id,p_d,p_a,left(coalesce(p_note,''),200)); end $$;
create function public.dw_adv_del(p_token text, p_id uuid) returns void language plpgsql security definer set search_path to '' as $$
declare o public.dw_orgs := public.dw__boss(p_token); begin
  delete from public.dw_adv v using public.dw_emps e where v.id = p_id and e.id = v.emp_id and e.org_id = o.id; end $$;

-- the employee
create function public.dw_peek(p_code text) returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('n',e.name,'org',o.name,'pin',e.pin_hash is not null) from public.dw_emps e join public.dw_orgs o on o.id = e.org_id
  where e.code = upper(regexp_replace(coalesce(p_code,''),'[^A-Za-z0-9]','','g')) and e.active and o.active $$;
create function public.dw__pin(p_e public.dw_emps, p_pin text) returns text language plpgsql volatile set search_path to '' as $$
declare e public.dw_emps; begin
  select * into e from public.dw_emps where id = p_e.id for update;
  if e.locked_until > now() then return 'wait'; end if;
  if e.pin_hash = extensions.crypt(coalesce(p_pin,''), e.pin_hash) then update public.dw_emps set fails = 0, locked_until = null where id = e.id; return null; end if;
  update public.dw_emps set fails = case when fails >= 4 then 0 else fails + 1 end, locked_until = case when fails >= 4 then now() + interval '10 minutes' end where id = e.id;
  return 'pin'; end $$;
create function public.dw_join(p_code text, p_pin text) returns jsonb language plpgsql security definer set search_path to '' as $$
declare e public.dw_emps; r text; begin
  select x.* into e from public.dw_emps x join public.dw_orgs o on o.id = x.org_id where x.code = upper(regexp_replace(coalesce(p_code,''),'[^A-Za-z0-9]','','g')) and x.active and o.active for update of x;
  if e.id is null then return '{"err":"code"}'; end if;
  if coalesce(p_pin,'') !~ '^\d{4}$' then return '{"err":"pin"}'; end if;
  if e.pin_hash is null then update public.dw_emps set pin_hash = extensions.crypt(p_pin, extensions.gen_salt('bf')) where id = e.id;
  else r := public.dw__pin(e,p_pin); if r is not null then return jsonb_build_object('err',r); end if; end if;
  return jsonb_build_object('token', public.dw__token(e.org_id, e.id)); end $$;
create function public.dw_me(p_token text, p_month text) returns jsonb language plpgsql security definer set search_path to '' as $$
declare e public.dw_emps := public.dw__emp(p_token); o public.dw_orgs; l timestamp; r jsonb; begin
  select * into o from public.dw_orgs where id = e.org_id; l := now() at time zone o.tz; p_month := coalesce(p_month, to_char(l,'YYYY-MM'));
  r := public.dw__data(array[e.id], p_month); if not e.show_pay then r := r || '{"adv":[]}'; end if;
  return r || jsonb_build_object('month',p_month,'today',l::date,'now',extract(hour from l)::int*60+extract(minute from l)::int,
   'org',jsonb_build_object('name',o.name,'phone',o.phone,'tz',o.tz,'lat',o.lat,'lng',o.lng,'radius',o.radius,'grace',o.grace,'mode',o.mode,'need',o.need_loc),
   'last',(select jsonb_build_object('k',k,'d',d,'m',m,'old',now()-t > interval '18 hours') from public.dw_events where emp_id = e.id order by t desc limit 1),
   'next',coalesce((select jsonb_agg(jsonb_build_object('d',d,'leave',leave,'reason',reason,'note',note,'asked',asked) order by d) from public.dw_days where emp_id = e.id and d >= l::date and leave is not null),'[]'),
   'emp',jsonb_build_object('id',e.id,'n',e.name,'show',e.show_pay,'from',e.from_d,'full',e.full_first,'terms',(select jsonb_object_agg(month, case when e.show_pay then data else data - 'sal' - 'trans' end) from public.dw_terms where emp_id = e.id))); end $$;
-- clock in / out. The time is the server's; a record made without internet carries the phone's time and is marked
create function public.dw_clock(p_token text, p_id uuid, p_k text, p_pin text, p_lat float8, p_lng float8, p_acc float8, p_code text, p_t timestamptz) returns jsonb language plpgsql security definer set search_path to '' as $$
declare e public.dw_emps := public.dw__emp(p_token); o public.dw_orgs; r text; tm timestamptz := now(); w record; dist int; how text := 'none'; lk text; begin
  if p_id is null or p_k is null or p_k not in ('in','out') then raise exception 'bad'; end if;
  r := public.dw__pin(e,p_pin); if r is not null then return jsonb_build_object('err',r); end if;
  if exists(select 1 from public.dw_events where id = p_id) then return '{"ok":true}'; end if;
  select * into o from public.dw_orgs where id = e.org_id;
  if p_t is not null then if p_t > now() + interval '10 minutes' or p_t < now() - interval '7 days' then return '{"err":"time"}'; end if; tm := least(p_t,now()); end if;
  if o.lat is null and o.need_loc then return '{"err":"noplace"}'; end if;
  if o.lat is not null then
    if p_code is not null then
      if p_code <> public.dw__daycode(o.secret,(tm at time zone o.tz)::date) then return '{"err":"daycode"}'; end if; how := 'code';
    elsif p_lat is null or p_lng is null then return '{"err":"noloc"}';
    else dist := public.dw__dist(o.lat,o.lng,p_lat,p_lng)::int; how := 'gps';
      if dist > o.radius + least(coalesce(p_acc,0),80) then return jsonb_build_object('err','far','dist',dist); end if;
    end if; end if;
  select x.k into lk from public.dw_events x where x.emp_id = e.id and x.t <= tm and x.t > tm - interval '18 hours' order by x.t desc limit 1;
  if p_k = 'in' and lk = 'in' then return '{"err":"already"}'; end if;
  if p_k = 'out' and lk is distinct from 'in' then return '{"err":"notin"}'; end if;
  select * into w from public.dw__place(e.id,p_k,tm,o.tz);
  insert into public.dw_events(id,emp_id,k,t,d,m,how,dist,acc,off) values (p_id,e.id,p_k,tm,w.d,w.m,how,dist,least(p_acc,100000)::int,p_t is not null);
  return jsonb_build_object('ok',true,'d',w.d,'m',w.m); end $$;
create function public.dw_why(p_token text, p_d date, p_why text) returns void language plpgsql security definer set search_path to '' as $$
declare e public.dw_emps := public.dw__emp(p_token); begin
  if coalesce(trim(p_why),'') = '' or not exists(select 1 from public.dw_events where emp_id = e.id and d = p_d) then raise exception 'bad'; end if;
  insert into public.dw_days(emp_id,d,why,why_st) values (e.id,p_d,left(trim(p_why),300),'pending')
   on conflict (emp_id,d) do update set why = left(concat_ws(' · ',public.dw_days.why,excluded.why),600), why_st = 'pending' where not public.dw_days.waived; end $$;
create function public.dw_absent(p_token text, p_from date, p_to date, p_reason text, p_note text) returns void language plpgsql security definer set search_path to '' as $$
declare e public.dw_emps := public.dw__emp(p_token); td date; begin
  select (now() at time zone tz)::date into td from public.dw_orgs where id = e.org_id;
  if p_reason not in ('sick','family','leave','other') or p_reason is null then raise exception 'bad'; end if;
  if p_from is null or p_to is null or p_from < td - 7 or p_to < p_from or p_to > p_from + 31 or p_to > td + 180 then raise exception 'dates'; end if;
  insert into public.dw_days(emp_id,d,leave,reason,note,asked) select e.id, g::date, 'pending', p_reason, left(trim(coalesce(p_note,'')),300), true from generate_series(p_from::timestamp,p_to::timestamp,'1 day') g
   on conflict (emp_id,d) do update set leave = 'pending', reason = excluded.reason, note = excluded.note, asked = true where public.dw_days.leave is null or public.dw_days.leave = 'pending'; end $$;
create function public.dw_absent_cancel(p_token text, p_d date) returns void language plpgsql security definer set search_path to '' as $$
declare e public.dw_emps := public.dw__emp(p_token); begin
  update public.dw_days set leave = null, reason = null, note = null, asked = false where emp_id = e.id and d = p_d and leave = 'pending' and asked; end $$;

do $$ declare f record; begin for f in select p.oid::regprocedure s, p.proname n from pg_proc p join pg_namespace x on x.oid = p.pronamespace where x.nspname = 'public' and p.proname like 'dw\_%' loop
  execute format('revoke all on function %s from public, anon, authenticated', f.s);
  if f.n not like 'dw\_\_%' then execute format('grant execute on function %s to anon, authenticated', f.s); end if; end loop; end $$;
