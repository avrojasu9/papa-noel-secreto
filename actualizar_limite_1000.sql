-- Ejecutar en Supabase SQL Editor. No recrea tablas ni modifica datos.
begin;
create or replace function public.santa_visit(link_token text, new_wishes text[] default null, reveal boolean default false) returns jsonb language plpgsql security definer set search_path='' as $$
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

commit;
