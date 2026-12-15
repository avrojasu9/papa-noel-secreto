-- Ejecutar una sola vez en un proyecto Supabase nuevo.
begin;
create schema if not exists santa_private;
revoke all on schema santa_private from public, anon, authenticated;
create table santa_private.admins (uid uuid primary key references auth.users(id));
create table santa_private.events (id integer primary key check(id=1), drawn_at timestamptz);
create table santa_private.people (
 id uuid primary key default gen_random_uuid(),
 event_id integer not null references santa_private.events(id),
 name text not null, token text not null unique default replace(gen_random_uuid()::text||gen_random_uuid()::text,'-',''),
 wishes text[] not null default '{}', recipient uuid unique references santa_private.people(id),
 revealed_at timestamptz, check(recipient is null or recipient<>id), check(cardinality(wishes)<=3)
);
alter table santa_private.admins enable row level security;
alter table santa_private.events enable row level security;
alter table santa_private.people enable row level security;
revoke all on all tables in schema santa_private from public, anon, authenticated;
create function santa_private.require_admin() returns void language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from santa_private.admins where uid=auth.uid()) then raise exception 'Acceso administrativo denegado'; end if;
end; $$;
-- Crea una sola edición. Los nombres y enlaces nunca van al repositorio.
create function public.santa_create(names text[]) returns void language plpgsql security definer set search_path='' as $$
declare n text;
begin
 perform santa_private.require_admin();
 if coalesce(cardinality(names),0)<2 or cardinality(names)>100 then raise exception 'Se requieren entre 2 y 100 participantes'; end if;
 if exists(select 1 from unnest(names) x where x is null or length(btrim(x)) not between 1 and 80) then raise exception 'Nombre inválido'; end if;
 if (select count(distinct lower(btrim(x))) from unnest(names) x)<>cardinality(names) then raise exception 'Distingue los nombres repetidos'; end if;
 insert into santa_private.events(id) values(1);
 foreach n in array names loop insert into santa_private.people(event_id,name) values(1,btrim(n)); end loop;
end; $$;
-- Única operación participante. Serializa escrituras y sorteo con el bloqueo del evento.
create function public.santa_visit(link_token text, new_wishes text[] default null, reveal boolean default false) returns jsonb language plpgsql security definer set search_path='' as $$
declare p santa_private.people%rowtype; target santa_private.people%rowtype; e santa_private.events%rowtype; pending jsonb; total int; ids uuid[]; shuffled uuid[]; i int; j int; tmp uuid; attempts int:=0; cleaned text[];
begin
 if link_token is null or link_token !~ '^[0-9a-f]{64}$' then raise exception 'Invitación inválida'; end if;
 select * into p from santa_private.people where token=link_token;
 if not found then raise exception 'Invitación inválida'; end if;
 select * into e from santa_private.events where id=p.event_id for update;
 select * into p from santa_private.people where id=p.id;
 if new_wishes is not null then
  if e.drawn_at is not null then raise exception 'El sorteo ya está cerrado'; end if;
  if cardinality(new_wishes) not between 1 and 3 or exists(select 1 from unnest(new_wishes) x where x is null or length(btrim(x)) not between 1 and 1000) then raise exception 'Escribe de 1 a 3 opciones válidas, de máximo 1000 caracteres cada una'; end if;
  select array_agg(btrim(x) order by ord) into cleaned from unnest(new_wishes) with ordinality as w(x,ord);
  if (select count(distinct lower(x)) from unnest(cleaned) x)<>cardinality(cleaned) then raise exception 'No repitas opciones'; end if;
  update santa_private.people set wishes=cleaned where id=p.id;
  p.wishes:=cleaned;
 end if;
 select coalesce(jsonb_agg(name order by name),'[]'::jsonb) into pending from santa_private.people where event_id=e.id and cardinality(wishes)=0;
 select count(*) into total from santa_private.people where event_id=e.id;
 if e.drawn_at is null and jsonb_array_length(pending)=0 then
  -- Fisher-Yates + rechazo de puntos fijos: permutación sin autoasignación.
  select array_agg(id order by id) into ids from santa_private.people where event_id=e.id;
  loop
   attempts:=attempts+1; shuffled:=ids;
   for i in reverse total..2 loop j:=floor(random()*i)::int+1; tmp:=shuffled[i]; shuffled[i]:=shuffled[j]; shuffled[j]:=tmp; end loop;
   exit when not exists(select 1 from generate_subscripts(ids,1) as s(k) where ids[k]=shuffled[k]);
   if attempts>=1000 then raise exception 'No fue posible completar el sorteo; intenta nuevamente'; end if;
  end loop;
  for i in 1..total loop update santa_private.people set recipient=shuffled[i] where id=ids[i]; end loop;
  update santa_private.events set drawn_at=now() where id=e.id returning * into e;
  select * into p from santa_private.people where id=p.id;
 end if;
 if reveal and e.drawn_at is not null then
  update santa_private.people set revealed_at=coalesce(revealed_at,now()) where id=p.id returning * into p;
 end if;
 if e.drawn_at is not null and p.revealed_at is not null then select * into target from santa_private.people where id=p.recipient; end if;
 return jsonb_build_object('name',p.name,'wishes',p.wishes,'pending',pending,'total',total,'ready',e.drawn_at is not null,'recipient',case when target.id is not null then jsonb_build_object('name',target.name,'wishes',target.wishes) else null end);
end; $$;
create function public.santa_admin() returns jsonb language plpgsql security definer set search_path='' as $$
begin
 perform santa_private.require_admin();
 return jsonb_build_object('exists',exists(select 1 from santa_private.events),'ready',exists(select 1 from santa_private.events where drawn_at is not null),'people',coalesce((select jsonb_agg(jsonb_build_object('name',p.name,'token',p.token,'wishes',p.wishes,'recipient',r.name,'revealed',p.revealed_at is not null) order by p.name) from santa_private.people p left join santa_private.people r on r.id=p.recipient),'[]'::jsonb));
end; $$;
revoke all on function santa_private.require_admin() from public, anon, authenticated;
revoke all on function public.santa_create(text[]) from public, anon, authenticated;
revoke all on function public.santa_visit(text,text[],boolean) from public, anon, authenticated;
revoke all on function public.santa_admin() from public, anon, authenticated;
grant execute on function public.santa_create(text[]) to authenticated;
grant execute on function public.santa_admin() to authenticated;
grant execute on function public.santa_visit(text,text[],boolean) to anon, authenticated;
commit;
-- Después de crear tu usuario en Authentication > Users, ejecuta por separado:
-- insert into santa_private.admins(uid) select id from auth.users where email='TU_CORREO';
