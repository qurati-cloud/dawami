-- دوامي: institutions are added by the admin or an agent; the manager enters with a code. Runs once, after schema.sql.
alter table public.dw_orgs alter column pass_hash drop not null,
  add column owner text not null default '', add column agent_id uuid, add column region text not null default '', add column note text not null default '',
  add column plan text not null default 'm' check (plan in ('m','y','l')), add column price numeric check (price >= 0), add column intro_n int check (intro_n between 0 and 120), add column intro_price numeric check (intro_price >= 0),
  add column joined_at timestamptz, add column seen_at timestamptz, add column code text unique;
create table public.dw_agents(id uuid primary key default gen_random_uuid(), name text not null, phone text not null, phone_norm text not null unique, pass_hash text not null,
  commission numeric not null default 50 check (commission between 0 and 100), active boolean not null default true, fails int not null default 0, locked_until timestamptz, created_at timestamptz not null default now());
alter table public.dw_orgs add foreign key (agent_id) references public.dw_agents(id) on delete set null;
create table public.dw_pays(id uuid primary key default gen_random_uuid(), org_id uuid references public.dw_orgs(id) on delete set null, org_name text not null, amount numeric not null check (amount > 0), period text not null default '', note text not null default '',
  collected_by text not null check (collected_by in ('admin','agent')), agent_id uuid references public.dw_agents(id), commission numeric not null default 0, at timestamptz not null default now());
create index on public.dw_pays(org_id); create index on public.dw_pays(agent_id);
create table public.dw_moves(id uuid primary key default gen_random_uuid(), agent_id uuid not null references public.dw_agents(id), amount numeric not null check (amount > 0), dir text not null check (dir in ('to','from')), note text not null default '', at timestamptz not null default now());
create index on public.dw_moves(agent_id);
create table public.dw_tsess(token_hash text primary key, role text not null check (role in ('admin','agent')), agent_id uuid references public.dw_agents(id) on delete cascade, created_at timestamptz not null default now());
create table public.dw_cfg(id int primary key default 1 check (id = 1), price numeric not null, price_year numeric not null, price_life numeric not null, free_months int not null, lock_days int not null, commission numeric not null,
  wa text not null default '96181571456', texts jsonb not null default '{}', admin_hash text, admin_ids text not null default '', fails int not null default 0, locked_until timestamptz);
-- starts with the same prices and the same admin login as Sajilha; both can be changed from the admin page
insert into public.dw_cfg(price, price_year, price_life, free_months, lock_days, commission) select price, price_year, price_life, free_months, lock_days, commission from public.app_config where id = 1;
do $$ declare t text; begin foreach t in array array['dw_agents','dw_pays','dw_moves','dw_tsess','dw_cfg'] loop
  execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from anon, authenticated', t); end loop; end $$;

-- what an institution owes. Months are counted from the month the manager first entered
create function public.dw__bill(p_org uuid) returns jsonb language plpgsql stable set search_path to '' as $$
declare o public.dw_orgs; c public.dw_cfg; per int; pr numeric; inn int; ip numeric; paid numeric; j int; nw int; n int; i int := 0; r numeric; x numeric; od int := 0; tot numeric; begin
  select * into o from public.dw_orgs where id = p_org; select * into c from public.dw_cfg where id = 1;
  pr := coalesce(o.price, case o.plan when 'y' then c.price_year when 'l' then c.price_life else c.price end);
  inn := case when o.plan = 'l' then 0 else coalesce(o.intro_n, case when o.plan = 'm' then c.free_months else 0 end) end; ip := coalesce(o.intro_price,0);
  select coalesce(sum(amount),0) into paid from public.dw_pays where org_id = p_org;
  if o.joined_at is null then return jsonb_build_object('state','new','plan',o.plan,'price',pr,'intro_n',inn,'intro_price',ip,'paid',paid,'balance',0); end if;
  if o.plan = 'l' then
    if paid >= pr then return jsonb_build_object('state','life','plan','l','price',pr,'paid',paid,'balance',0); end if;
    od := greatest(0, current_date - o.joined_at::date);
    return jsonb_build_object('state',case when c.lock_days > 0 and od > c.lock_days then 'locked' else 'due' end,'plan','l','price',pr,'paid',paid,'balance',pr-paid,'overdue',od,'lock_days',c.lock_days); end if;
  per := case when o.plan = 'y' then 12 else 1 end;
  j := extract(year from o.joined_at)::int*12 + extract(month from o.joined_at)::int - 1; nw := extract(year from now())::int*12 + extract(month from now())::int - 1;
  n := (nw - j)/per + 1; tot := least(n,inn)*ip + greatest(0,n-inn)*pr; r := paid;
  while i < n + 240 loop x := case when i < inn then ip else pr end; exit when x > r; exit when x = 0 and i >= n and i >= inn; r := r - x; i := i + 1; end loop;
  if i < n then od := current_date - greatest(make_date((j+i*per)/12, (j+i*per)%12+1, 1), o.joined_at::date); end if;
  return jsonb_build_object('state',case when i < n and c.lock_days > 0 and od > c.lock_days then 'locked' when i < n then 'due' when paid = 0 and i <= inn then 'free' else 'ok' end,
    'plan',o.plan,'price',pr,'intro_n',inn,'intro_price',ip,'paid',paid,'balance',greatest(0,tot-paid),'until',to_char(make_date((j+i*per-1)/12,(j+i*per-1)%12+1,1),'YYYY-MM'),'idx',i,'overdue',od,'lock_days',c.lock_days); end $$;

-- a manager whose subscription is locked cannot open or change anything; the employees keep clocking, so nothing is lost
create function public.dw__boss0(p text) returns public.dw_orgs language plpgsql stable set search_path to '' as $$
declare o public.dw_orgs; begin
  select g.* into o from public.dw_sess s join public.dw_orgs g on g.id = s.org_id where s.token_hash = public.dw__h(p) and s.emp_id is null and g.active;
  if o.id is null then raise exception 'denied'; end if; return o; end $$;
create or replace function public.dw__boss(p text) returns public.dw_orgs language plpgsql stable set search_path to '' as $$
declare o public.dw_orgs := public.dw__boss0(p); begin if public.dw__bill(o.id)->>'state' = 'locked' then raise exception 'locked'; end if; return o; end $$;
alter function public.dw_boss(text,text) rename to dw__month_of;
alter function public.dw__month_of(text,text) security invoker;
create function public.dw_boss(p_token text, p_month text) returns jsonb language plpgsql security definer set search_path to '' as $$
declare o public.dw_orgs := public.dw__boss0(p_token); b jsonb := public.dw__bill(o.id); begin
  update public.dw_orgs set seen_at = now() where id = o.id and (seen_at is null or seen_at < now() - interval '1 hour');
  if b->>'state' = 'locked' then return jsonb_build_object('locked',true,'sub',b,'org',jsonb_build_object('name',o.name,'tz',o.tz)); end if;
  return public.dw__month_of(p_token,p_month) || jsonb_build_object('sub',b); end $$;

-- the manager's code. The first time it sets the password; after that it works like the phone number
drop function public.dw_signup(text,text,text,text);
create function public.dw__clean(p text) returns text language sql immutable set search_path to '' as $$ select upper(regexp_replace(coalesce(p,''),'[^A-Za-z0-9]','','g')) $$;
create or replace function public.dw__code() returns text language plpgsql volatile set search_path to '' as $$
declare a text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; b bytea; r text; i int; begin
  loop b := extensions.gen_random_bytes(8); r := ''; for i in 0..7 loop r := r || substr(a, 1 + get_byte(b,i) % 31, 1); end loop;
    exit when not exists(select 1 from public.dw_emps where code = r) and not exists(select 1 from public.dw_orgs where code = r); end loop; return r; end $$;
create function public.dw_code(p_code text) returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('org',name,'owner',owner,'set',pass_hash is not null) from public.dw_orgs where code = public.dw__clean(p_code) and active $$;
create function public.dw_code_use(p_code text, p_pass text) returns jsonb language plpgsql security definer set search_path to '' as $$
declare o public.dw_orgs; begin
  select * into o from public.dw_orgs where code = public.dw__clean(p_code) and active for update;
  if o.id is null then return '{"err":"mcode"}'; end if;
  if o.pass_hash is not null then return public.dw_login(o.phone, p_pass); end if;
  if length(coalesce(p_pass,'')) not between 6 and 72 then return '{"err":"short"}'; end if;
  update public.dw_orgs set pass_hash = extensions.crypt(p_pass, extensions.gen_salt('bf')), joined_at = coalesce(joined_at,now()), fails = 0, locked_until = null where id = o.id;
  return jsonb_build_object('token', public.dw__token(o.id, null)); end $$;
create or replace function public.dw_login(p_phone text, p_pass text) returns jsonb language plpgsql security definer set search_path to '' as $$
declare o public.dw_orgs; begin
  select * into o from public.dw_orgs where phone_norm = public.dw__phone(p_phone) or code = public.dw__clean(p_phone) limit 1 for update;
  if o.id is null or not o.active then return '{"err":"denied"}'; end if;
  if o.pass_hash is null then return '{"err":"first"}'; end if;
  if o.locked_until > now() then return '{"err":"wait"}'; end if;
  if o.pass_hash <> extensions.crypt(coalesce(p_pass,''), o.pass_hash) then
    update public.dw_orgs set fails = case when fails >= 7 then 0 else fails + 1 end, locked_until = case when fails >= 7 then now() + interval '10 minutes' end where id = o.id;
    return '{"err":"denied"}'; end if;
  update public.dw_orgs set fails = 0, locked_until = null where id = o.id;
  return jsonb_build_object('token', public.dw__token(o.id, null)); end $$;
create function public.dw_pub() returns jsonb language sql stable security definer set search_path to '' as $$ select jsonb_build_object('wa',wa,'texts',texts) from public.dw_cfg where id = 1 $$;

-- the team: the admin sees and changes everything, an agent only what is his
create function public.dw__team(p text) returns public.dw_tsess language plpgsql stable set search_path to '' as $$
declare s public.dw_tsess; begin
  select t.* into s from public.dw_tsess t left join public.dw_agents a on a.id = t.agent_id where t.token_hash = public.dw__h(p) and (t.role = 'admin' or a.active) and t.created_at > now() - interval '90 days';
  if s.token_hash is null then raise exception 'denied'; end if; return s; end $$;
create function public.dw__admin(p text) returns void language plpgsql stable set search_path to '' as $$
declare s public.dw_tsess := public.dw__team(p); begin if s.role <> 'admin' then raise exception 'denied'; end if; end $$;
create function public.dw__orgof(s public.dw_tsess, p_org uuid) returns public.dw_orgs language plpgsql stable set search_path to '' as $$
declare o public.dw_orgs; begin select * into o from public.dw_orgs where id = p_org and (s.role = 'admin' or agent_id = s.agent_id);
  if o.id is null then raise exception 'denied'; end if; return o; end $$;
create function public.dw_team_login(p_id text, p_pass text) returns jsonb language plpgsql security definer set search_path to '' as $$
declare c public.dw_cfg; a public.dw_agents; h text; ids text; k text := encode(extensions.gen_random_bytes(24),'hex'); n text := public.dw__phone(p_id); begin
  if coalesce(p_pass,'') = '' or trim(coalesce(p_id,'')) = '' then return '{"err":"denied"}'; end if;
  select * into a from public.dw_agents where phone_norm = n and n <> '' for update;
  if a.id is not null and a.active then
    if a.locked_until > now() then return '{"err":"wait"}'; end if;
    if a.pass_hash = extensions.crypt(p_pass, a.pass_hash) then
      update public.dw_agents set fails = 0, locked_until = null where id = a.id; insert into public.dw_tsess(token_hash,role,agent_id) values (public.dw__h(k),'agent',a.id);
      return jsonb_build_object('token',k,'role','agent'); end if;
    update public.dw_agents set fails = case when fails >= 7 then 0 else fails + 1 end, locked_until = case when fails >= 7 then now() + interval '10 minutes' end where id = a.id; end if;
  select * into c from public.dw_cfg where id = 1 for update;
  select coalesce(c.admin_hash,x.admin_hash), coalesce(nullif(c.admin_ids,''),x.admin_ids) into h, ids from public.app_config x where x.id = 1;
  if not exists(select 1 from unnest(string_to_array(ids,',')) i where lower(trim(i)) = lower(trim(p_id)) or (n <> '' and public.dw__phone(i) = n)) then return '{"err":"denied"}'; end if;
  if c.locked_until > now() then return '{"err":"wait"}'; end if;
  if h is null or h <> extensions.crypt(p_pass, h) then
    update public.dw_cfg set fails = case when fails >= 9 then 0 else fails + 1 end, locked_until = case when fails >= 9 then now() + interval '10 minutes' end where id = 1; return '{"err":"denied"}'; end if;
  update public.dw_cfg set fails = 0, locked_until = null where id = 1;
  insert into public.dw_tsess(token_hash,role) values (public.dw__h(k),'admin'); return jsonb_build_object('token',k,'role','admin'); end $$;
create function public.dw_team_logout(p_token text) returns void language sql security definer set search_path to '' as $$ delete from public.dw_tsess where token_hash = public.dw__h(p_token) $$;
create function public.dw_team(p_token text) returns jsonb language plpgsql security definer set search_path to '' as $$
declare s public.dw_tsess := public.dw__team(p_token); c public.dw_cfg; ad boolean := s.role = 'admin'; begin
  select * into c from public.dw_cfg where id = 1;
  return jsonb_build_object('role',s.role,'me',s.agent_id,'today',current_date,
   'cfg',jsonb_build_object('price',c.price,'price_year',c.price_year,'price_life',c.price_life,'free_months',c.free_months,'lock_days',c.lock_days,'commission',c.commission,'wa',c.wa,'texts',c.texts)
     || case when ad then jsonb_build_object('admin_ids',c.admin_ids,'own_pass',c.admin_hash is not null) else '{}'::jsonb end,
   'agents',coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',name,'phone',phone,'commission',commission,'active',active) order by created_at) from public.dw_agents where ad or id = s.agent_id),'[]'),
   'orgs',coalesce((select jsonb_agg(jsonb_build_object('id',o.id,'name',o.name,'owner',o.owner,'phone',o.phone,'region',o.region,'note',o.note,'tz',o.tz,'agent',o.agent_id,'plan',o.plan,'price',o.price,'intro_n',o.intro_n,'intro_price',o.intro_price,
      'code',o.code,'set',o.pass_hash is not null,'active',o.active,'created',o.created_at,'joined',o.joined_at,'seen',o.seen_at,'bill',public.dw__bill(o.id),
      'emps',(select count(*) from public.dw_emps e where e.org_id = o.id and e.active),'now',(select count(distinct v.emp_id) from public.dw_events v join public.dw_emps e on e.id = v.emp_id where e.org_id = o.id and v.d = (now() at time zone o.tz)::date)) order by o.created_at desc)
      from public.dw_orgs o where ad or o.agent_id = s.agent_id),'[]'),
   'pays',coalesce((select jsonb_agg(jsonb_build_object('id',id,'org',org_id,'org_name',org_name,'amount',amount,'period',period,'note',note,'by',collected_by,'agent',agent_id,'com',commission,'at',at) order by at desc) from public.dw_pays where ad or agent_id = s.agent_id),'[]'),
   'moves',coalesce((select jsonb_agg(jsonb_build_object('id',id,'agent',agent_id,'amount',amount,'dir',dir,'note',note,'at',at) order by at desc) from public.dw_moves where ad or agent_id = s.agent_id),'[]')); end $$;
create function public.dw_org_put(p_token text, p jsonb) returns uuid language plpgsql security definer set search_path to '' as $$
declare s public.dw_tsess := public.dw__team(p_token); o public.dw_orgs; i uuid := nullif(p->>'id','')::uuid; n text := public.dw__phone(p->>'phone'); z text := coalesce(p->>'tz','Asia/Beirut'); begin
  if length(trim(coalesce(p->>'name',''))) not between 1 and 80 then raise exception 'name'; end if;
  if length(n) not between 7 and 15 then raise exception 'phone'; end if;
  if exists(select 1 from public.dw_orgs where phone_norm = n and id is distinct from i) then raise exception 'taken'; end if;
  if not exists(select 1 from pg_catalog.pg_timezone_names where name = z) then z := 'Asia/Beirut'; end if;
  if i is null then insert into public.dw_orgs(name,phone,phone_norm,code,agent_id) values (trim(p->>'name'),trim(p->>'phone'),n,public.dw__code(),s.agent_id) returning id into i;
  else o := public.dw__orgof(s,i); end if;
  update public.dw_orgs set name = trim(p->>'name'), phone = trim(p->>'phone'), phone_norm = n, tz = z, owner = left(trim(coalesce(p->>'owner','')),80), region = left(trim(coalesce(p->>'region','')),80), note = left(trim(coalesce(p->>'note','')),500),
    plan = coalesce(nullif(p->>'plan',''),'m'), price = nullif(p->>'price','')::numeric, intro_n = nullif(p->>'intro_n','')::int, intro_price = nullif(p->>'intro_price','')::numeric,
    agent_id = case when s.role = 'admin' then nullif(p->>'agent','')::uuid else s.agent_id end where id = i;
  return i; end $$;
create function public.dw_org_act(p_token text, p_id uuid, p_act text) returns void language plpgsql security definer set search_path to '' as $$
declare s public.dw_tsess := public.dw__team(p_token); o public.dw_orgs := public.dw__orgof(s,p_id); begin
  if p_act = 'code' then update public.dw_orgs set code = public.dw__code(), pass_hash = null, fails = 0, locked_until = null where id = o.id; delete from public.dw_sess where org_id = o.id and emp_id is null; return; end if;
  if s.role <> 'admin' then raise exception 'denied'; end if;
  if p_act = 'stop' then update public.dw_orgs set active = false where id = o.id;
  elsif p_act = 'back' then update public.dw_orgs set active = true where id = o.id;
  elsif p_act = 'delete' then if o.active then raise exception 'active'; end if; delete from public.dw_orgs where id = o.id;
  else raise exception 'bad'; end if; end $$;
create function public.dw_pay_add(p_token text, p_org uuid, p_amount numeric, p_period text, p_note text, p_by text) returns void language plpgsql security definer set search_path to '' as $$
declare s public.dw_tsess := public.dw__team(p_token); o public.dw_orgs := public.dw__orgof(s,p_org); c numeric; begin
  if p_amount is null or p_amount <= 0 or p_amount > 100000 then raise exception 'amount'; end if;
  select commission into c from public.dw_agents where id = o.agent_id;
  insert into public.dw_pays(org_id,org_name,amount,period,note,collected_by,agent_id,commission) values (o.id,o.name,p_amount,left(coalesce(p_period,''),80),left(coalesce(p_note,''),300),
    case when s.role = 'agent' or (p_by = 'agent' and o.agent_id is not null) then 'agent' else 'admin' end,o.agent_id,round(p_amount*coalesce(c,0)/100,2)); end $$;
create function public.dw_pay_del(p_token text, p_id uuid) returns void language plpgsql security definer set search_path to '' as $$ begin perform public.dw__admin(p_token); delete from public.dw_pays where id = p_id; end $$;
create function public.dw_agent_put(p_token text, p jsonb) returns uuid language plpgsql security definer set search_path to '' as $$
declare i uuid := nullif(p->>'id','')::uuid; n text := public.dw__phone(p->>'phone'); pw text := coalesce(p->>'pass',''); begin
  perform public.dw__admin(p_token);
  if length(trim(coalesce(p->>'name',''))) not between 1 and 80 then raise exception 'name'; end if;
  if length(n) not between 7 and 15 then raise exception 'phone'; end if;
  if exists(select 1 from public.dw_agents where phone_norm = n and id is distinct from i) then raise exception 'taken'; end if;
  if (i is null or pw <> '') and length(pw) not between 6 and 72 then raise exception 'short'; end if;
  if i is null then insert into public.dw_agents(name,phone,phone_norm,pass_hash,commission) values (trim(p->>'name'),trim(p->>'phone'),n,extensions.crypt(pw,extensions.gen_salt('bf')),(p->>'commission')::numeric) returning id into i;
  else update public.dw_agents set name = trim(p->>'name'), phone = trim(p->>'phone'), phone_norm = n, commission = (p->>'commission')::numeric, active = coalesce((p->>'active')::boolean,active),
      pass_hash = case when pw <> '' then extensions.crypt(pw,extensions.gen_salt('bf')) else pass_hash end, fails = 0, locked_until = null where id = i;
    if pw <> '' or (p->>'active')::boolean is false then delete from public.dw_tsess where agent_id = i; end if; end if;
  return i; end $$;
create function public.dw_move_add(p_token text, p_agent uuid, p_amount numeric, p_dir text, p_note text) returns void language plpgsql security definer set search_path to '' as $$ begin perform public.dw__admin(p_token);
  if p_amount is null or p_amount <= 0 then raise exception 'amount'; end if; insert into public.dw_moves(agent_id,amount,dir,note) values (p_agent,p_amount,p_dir,left(coalesce(p_note,''),300)); end $$;
create function public.dw_move_del(p_token text, p_id uuid) returns void language plpgsql security definer set search_path to '' as $$ begin perform public.dw__admin(p_token); delete from public.dw_moves where id = p_id; end $$;
create function public.dw_cfg_save(p_token text, p jsonb) returns void language plpgsql security definer set search_path to '' as $$
declare pw text := coalesce(p->>'pass',''); begin perform public.dw__admin(p_token);
  if pw <> '' and length(pw) not between 8 and 72 then raise exception 'short8'; end if;
  if octet_length(coalesce(p->>'texts','')) > 200000 then raise exception 'bad'; end if;
  update public.dw_cfg set price = greatest(0,coalesce((p->>'price')::numeric,price)), price_year = greatest(0,coalesce((p->>'price_year')::numeric,price_year)), price_life = greatest(0,coalesce((p->>'price_life')::numeric,price_life)),
    free_months = greatest(0,least(120,coalesce((p->>'free_months')::int,free_months))), lock_days = greatest(0,coalesce((p->>'lock_days')::int,lock_days)), commission = greatest(0,least(100,coalesce((p->>'commission')::numeric,commission))),
    wa = coalesce(nullif(regexp_replace(coalesce(p->>'wa',''),'\D','','g'),''),wa), texts = coalesce(p->'texts',texts), admin_ids = coalesce(p->>'admin_ids',admin_ids),
    admin_hash = case when pw <> '' then extensions.crypt(pw,extensions.gen_salt('bf')) else admin_hash end where id = 1;
  if pw <> '' then delete from public.dw_tsess where role = 'admin' and token_hash <> public.dw__h(p_token); end if; end $$;

do $$ declare f record; begin for f in select p.oid::regprocedure s, p.proname n from pg_proc p join pg_namespace x on x.oid = p.pronamespace where x.nspname = 'public' and p.proname like 'dw\_%' loop
  execute format('revoke all on function %s from public, anon, authenticated', f.s);
  if f.n not like 'dw\_\_%' then execute format('grant execute on function %s to anon, authenticated', f.s); end if; end loop; end $$;
