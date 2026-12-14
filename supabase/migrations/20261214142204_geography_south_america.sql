-- Private tables: only the authenticated action RPC may expose a filtered view.
create schema if not exists geography_private;
revoke all on schema geography_private from public,anon,authenticated;
create table geography_private.catalog(country_id text primary key, data jsonb not null);
create table geography_private.attempts(
 id uuid primary key default gen_random_uuid(), group_id uuid not null, player_id uuid not null,
 mode text not null check(mode in ('practice','exam')), status text not null default 'active' check(status in ('active','completed')),
 questions jsonb not null, answers jsonb not null default '{}', version integer not null default 1,
 score integer, created_at timestamptz not null default now(), completed_at timestamptz,
 foreign key(group_id,player_id) references public.players(group_id,id),
 check ((status='active' and score is null and completed_at is null) or (status='completed' and score between 0 and jsonb_array_length(questions) and completed_at is not null))
);
create unique index geography_active on geography_private.attempts(player_id,mode) where status='active';
create table geography_private.operations(player_id uuid references public.players(id), operation_id uuid, fingerprint jsonb not null, attempt_id uuid references geography_private.attempts(id), primary key(player_id,operation_id));
alter table geography_private.catalog enable row level security;
alter table geography_private.attempts enable row level security;
alter table geography_private.operations enable row level security;
create function geography_private.view_attempt(a geography_private.attempts) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('id',a.id,'mode',a.mode,'status',a.status,'contentVersion','south-america-v1','version',a.version,'answers',a.answers,'score',a.score,'passed',case when a.status='completed' and a.mode='exam' then a.score=24 else null end,'questions',(
 select jsonb_agg((q-'countryId'-'correctOptionId'-'explanation') || case when a.status='completed' or (a.mode='practice' and a.answers ? (q->>'id')) then jsonb_build_object('feedback',jsonb_build_object('correct',a.answers->>(q->>'id')=q->>'correctOptionId','correctOptionId',q->>'correctOptionId','explanation',q->>'explanation')) else '{}'::jsonb end order by n)
 from jsonb_array_elements(a.questions) with ordinality v(q,n)));
$$;
revoke all on function geography_private.view_attempt(geography_private.attempts) from public;
create function public.geography_action(action text,payload jsonb default '{}') returns jsonb
language plpgsql security definer set search_path='' as $$
declare p public.players; a geography_private.attempts; previous geography_private.operations; q jsonb; qs jsonb; opts jsonb; correct text; c record; kind text; saved text; total integer; board jsonb; operation uuid; fingerprint jsonb;
begin
 select * into p from public.players where auth_user_id=auth.uid();
 if p.id is null then raise exception 'Entrá a tu grupo desde Juegos Familiares para jugar.' using errcode='28000'; end if;
 -- Serialize writes for the same participant, including creates and retries.
 perform pg_advisory_xact_lock(hashtextextended(p.id::text,0));
 if action='family' then
  select coalesce(jsonb_agg(jsonb_build_object('id',m.id,'name',m.nickname,'state',case when exists(select 1 from geography_private.attempts t where t.player_id=m.id and t.mode='exam' and t.status='completed' and t.score=24) then 'approved' when exists(select 1 from geography_private.attempts t where t.player_id=m.id) then 'in-progress' else 'not-started' end) order by m.created_at,m.id),'[]') into board from public.players m where m.group_id=p.group_id;
  return jsonb_build_object('members',board,'allApproved',jsonb_array_length(board)>0 and not exists(select 1 from jsonb_array_elements(board) m where m->>'state'<>'approved'));
 end if;
 if action='progress' then
  return jsonb_build_object('practice',(select geography_private.view_attempt(t) from geography_private.attempts t where t.player_id=p.id and t.mode='practice' and t.status='active'),'exam',(select geography_private.view_attempt(t) from geography_private.attempts t where t.player_id=p.id and t.mode='exam' and t.status='active'),'latestPractice',(select geography_private.view_attempt(t) from geography_private.attempts t where t.player_id=p.id and t.mode='practice' and t.status='completed' order by created_at desc,id desc limit 1),'latestExam',(select geography_private.view_attempt(t) from geography_private.attempts t where t.player_id=p.id and t.mode='exam' and t.status='completed' order by created_at desc,id desc limit 1),'approved',exists(select 1 from geography_private.attempts where player_id=p.id and mode='exam' and score=24 and status='completed'));
 end if;
 if action in ('create','answer','finish') then
  operation=(payload->>'operationId')::uuid;
  if operation is null then raise exception 'Identificador de envío requerido.' using errcode='22023'; end if;
  fingerprint=jsonb_build_object('action',action,'payload',payload-'operationId');
  select * into previous from geography_private.operations where player_id=p.id and operation_id=operation;
  if found then
   if previous.fingerprint<>fingerprint then raise exception 'Este envío se usó con otro contenido.' using errcode='22023'; end if;
   select * into a from geography_private.attempts where id=previous.attempt_id and player_id=p.id;
   return jsonb_build_object('attempt',geography_private.view_attempt(a));
  end if;
 end if;
 if action='create' then
  if payload->>'mode' is null or payload->>'mode' not in ('practice','exam') then raise exception 'Modalidad inválida.' using errcode='22023'; end if;
  select * into a from geography_private.attempts where player_id=p.id and mode=payload->>'mode' and status='active';
  if a.id is not null and payload ? 'reviewAttemptId' then raise exception 'Terminá tu práctica actual antes del repaso.' using errcode='22023'; end if;
  if a.id is null then
   if payload ? 'reviewAttemptId' then
    if payload->>'mode'<>'practice' then raise exception 'El repaso corresponde a práctica.' using errcode='22023'; end if;
    select * into a from geography_private.attempts where id=(payload->>'reviewAttemptId')::uuid and player_id=p.id and status='completed';
    if a.id is null then raise exception 'No encontramos el resultado.' using errcode='G0001'; end if;
    select jsonb_agg(e order by n) into qs from jsonb_array_elements(a.questions) with ordinality x(e,n) where a.answers->>(e->>'id') is distinct from e->>'correctOptionId';
    if qs is null then raise exception 'No hay preguntas para repasar.' using errcode='22023'; end if;
   else
    qs='[]';
    for c in select data from geography_private.catalog order by random() loop
     foreach kind in array array['flag','capital'] loop
      correct=case when kind='flag' then c.data->>'name' else c.data->>'capital' end;
      select jsonb_agg(jsonb_build_object('id',gen_random_uuid(),'label',label) order by random()) into opts from (select correct label union all select label from (select case when kind='flag' then data->>'name' else data->>'capital' end label from geography_private.catalog where data->>'id'<>c.data->>'id' order by random() limit 3) d) choices;
      qs=qs||jsonb_build_array(jsonb_build_object('id',gen_random_uuid(),'kind',kind,'countryId',c.data->>'id','prompt',case when kind='flag' then '¿A qué país pertenece esta bandera?' when c.data->>'id'='bo' then '¿Cuál es la capital de Bolivia según su Constitución?' else '¿Cuál es la capital de '||(c.data->>'name')||'?' end,'image',case when kind='flag' then jsonb_build_object('src',c.data->>'flag','alt',c.data->>'flagDescription') else jsonb_build_object('src','/geografia/maps/'||(c.data->>'id')||'.svg','alt','Mapa de '||(c.data->>'name')||'. Un punto señala la capital, sin nombrarla. '||(c.data->>'capitalLocation')||' El norte está arriba.') end,'options',opts,'correctOptionId',(select e->>'id' from jsonb_array_elements(opts) e where e->>'label'=correct),'explanation',case when kind='flag' then 'Es la bandera de '||(c.data->>'name')||'.' else (c.data->>'capital')||' es la capital'||case when c.data->>'id'='bo' then ' constitucional' else '' end||' de '||(c.data->>'name')||'.'||case when c.data->>'id'='bo' then ' La Paz es la sede del Gobierno.' else '' end end));
     end loop;
    end loop;
    select jsonb_agg(e order by random()) into qs from jsonb_array_elements(qs) e;
   end if;
   insert into geography_private.attempts(group_id,player_id,mode,questions) values(p.group_id,p.id,payload->>'mode',qs) returning * into a;
  end if;
 elsif action in ('read','answer','finish') then
  select * into a from geography_private.attempts where id=(payload->>'attemptId')::uuid and player_id=p.id and group_id=p.group_id for update;
  if a.id is null then raise exception 'No encontramos esta partida.' using errcode='G0001'; end if;
  if action<>'read' then
   if (payload->>'version')::integer is distinct from a.version then raise exception 'Esta partida cambió. Actualizá el estado antes de continuar.' using errcode='G0002'; end if;
   if a.status<>'active' then raise exception 'La partida ya terminó.' using errcode='22023'; end if;
   if action='answer' then
    select e into q from jsonb_array_elements(a.questions) e where e->>'id'=payload->>'questionId';
    if q is null or not exists(select 1 from jsonb_array_elements(q->'options') e where e->>'id'=payload->>'optionId') then raise exception 'Respuesta inválida.' using errcode='22023'; end if;
    if a.mode='practice' and a.answers ? (q->>'id') then raise exception 'Esta respuesta ya fue comprobada.' using errcode='22023'; end if;
    update geography_private.attempts set answers=answers||jsonb_build_object(q->>'id',payload->>'optionId'),version=version+1 where id=a.id returning * into a;
   else
    if exists(select 1 from jsonb_array_elements(a.questions) e where not a.answers ? (e->>'id')) then raise exception 'Respondé las preguntas pendientes antes de terminar.' using errcode='22023'; end if;
    select count(*) into total from jsonb_array_elements(a.questions) e where a.answers->>(e->>'id')=e->>'correctOptionId';
    update geography_private.attempts set status='completed',score=total,completed_at=now(),version=version+1 where id=a.id returning * into a;
   end if;
  end if;
 else raise exception 'Acción inválida.' using errcode='22023';
 end if;
 if action<>'read' then insert into geography_private.operations values(p.id,operation,fingerprint,a.id); end if;
 return jsonb_build_object('attempt',geography_private.view_attempt(a));
end;
$$;
revoke all on function public.geography_action(text,jsonb) from public,anon;
grant execute on function public.geography_action(text,jsonb) to authenticated;

insert into geography_private.catalog values ('ar', '{"id": "ar", "name": "Argentina", "capital": "Buenos Aires", "flag": "/geografia/flags/825821dcf204b9ae067f224d.svg", "flagDescription": "Tres franjas horizontales iguales: celeste, blanca y celeste. Un sol dorado con rostro ocupa el centro.", "capitalLocation": "En la costa oriental, junto al Río de la Plata.", "coordinates": [-58.432513, -34.610715], "source": "https://data.un.org/legacy/en/iso/ar.html", "note": ""}'::jsonb);

insert into geography_private.catalog values ('bo', '{"id": "bo", "name": "Bolivia", "capital": "Sucre", "flag": "/geografia/flags/da6f6d65766ebc0709c96ac7.svg", "flagDescription": "Tres franjas horizontales iguales: roja, amarilla y verde, de arriba hacia abajo. Un escudo multicolor ocupa el centro de la franja amarilla.", "capitalLocation": "En el interior del país, al sudeste de su zona central.", "coordinates": [-65.259516, -19.040971], "source": "https://data.un.org/legacy/en/iso/bo.html", "note": "Sucre es la capital según la Constitución. La Paz es la sede del Gobierno. En la prueba se preguntará expresamente por la capital constitucional."}'::jsonb);

insert into geography_private.catalog values ('br', '{"id": "br", "name": "Brasil", "capital": "Brasilia", "flag": "/geografia/flags/ec80854977423a5c8964fbf4.svg", "flagDescription": "Fondo verde, rombo amarillo y círculo azul central con estrellas blancas y una banda blanca curva.", "capitalLocation": "En el interior, en la zona central del país.", "coordinates": [-47.917998, -15.781394], "source": "https://data.un.org/legacy/en/iso/br.html", "note": ""}'::jsonb);

insert into geography_private.catalog values ('cl', '{"id": "cl", "name": "Chile", "capital": "Santiago", "flag": "/geografia/flags/c940d82621587a16c0465b0b.svg", "flagDescription": "Dos franjas horizontales: blanca arriba y roja abajo. Un cuadrado azul en la esquina superior izquierda contiene una estrella blanca.", "capitalLocation": "En la zona central, cerca del borde occidental y de los Andes.", "coordinates": [-70.650504, -33.440205], "source": "https://data.un.org/legacy/en/iso/cl.html", "note": ""}'::jsonb);

insert into geography_private.catalog values ('co', '{"id": "co", "name": "Colombia", "capital": "Bogotá", "flag": "/geografia/flags/8af819a186232b1fa28e00a7.svg", "flagDescription": "Tres franjas horizontales: amarilla arriba, ocupando la mitad de la altura; azul y roja abajo, de un cuarto cada una. Sin escudo ni estrellas.", "capitalLocation": "En el interior, en la zona andina central.", "coordinates": [-74.08529, 4.598369], "source": "https://data.un.org/legacy/en/iso/co.html", "note": ""}'::jsonb);

insert into geography_private.catalog values ('ec', '{"id": "ec", "name": "Ecuador", "capital": "Quito", "flag": "/geografia/flags/fd38c23a936745df44db44b3.svg", "flagDescription": "Tres franjas horizontales: amarilla arriba, de doble altura que la azul y la roja. En el centro hay un escudo multicolor coronado por un cóndor.", "capitalLocation": "En el norte del país, en el interior andino.", "coordinates": [-78.501997, -0.213042], "source": "https://data.un.org/legacy/en/iso/ec.html", "note": ""}'::jsonb);

insert into geography_private.catalog values ('gy', '{"id": "gy", "name": "Guyana", "capital": "Georgetown", "flag": "/geografia/flags/20d91e09b8d7efcfc77edc8e.svg", "flagDescription": "Fondo verde con un triángulo amarillo de borde blanco que apunta hacia la derecha. Dentro, un triángulo rojo más corto con borde negro nace en el lado izquierdo.", "capitalLocation": "En la costa norte, junto al océano Atlántico.", "coordinates": [-58.167029, 6.801974], "source": "https://data.un.org/legacy/en/iso/gy.html", "note": ""}'::jsonb);

insert into geography_private.catalog values ('py', '{"id": "py", "name": "Paraguay", "capital": "Asunción", "flag": "/geografia/flags/9f1079dfddf7013b58a09016.svg", "flagDescription": "Tres franjas horizontales iguales: roja, blanca y azul. En el centro de la blanca hay un pequeño sello circular con una estrella rodeada por ramas.", "capitalLocation": "En el borde occidental de la región oriental, junto al río Paraguay.", "coordinates": [-57.625834, -25.290671], "source": "https://data.un.org/legacy/en/iso/py.html", "note": ""}'::jsonb);

insert into geography_private.catalog values ('pe', '{"id": "pe", "name": "Perú", "capital": "Lima", "flag": "/geografia/flags/9d446037abfa2a94147ef495.svg", "flagDescription": "Tres franjas verticales iguales: roja, blanca y roja. La franja blanca no lleva escudo.", "capitalLocation": "En la costa occidental, junto al océano Pacífico.", "coordinates": [-77.052008, -12.046067], "source": "https://data.un.org/legacy/en/iso/pe.html", "note": ""}'::jsonb);

insert into geography_private.catalog values ('sr', '{"id": "sr", "name": "Surinam", "capital": "Paramaribo", "flag": "/geografia/flags/1007e8f0b84d014607149cef.svg", "flagDescription": "Cinco franjas horizontales: verde, blanca fina, roja ancha, blanca fina y verde. Una estrella amarilla está en el centro de la franja roja.", "capitalLocation": "En el norte, cerca de la costa atlántica.", "coordinates": [-55.167031, 5.83503], "source": "https://data.un.org/legacy/en/iso/sr.html", "note": ""}'::jsonb);

insert into geography_private.catalog values ('uy', '{"id": "uy", "name": "Uruguay", "capital": "Montevideo", "flag": "/geografia/flags/e1430835c402707b734e4e62.svg", "flagDescription": "Nueve franjas horizontales alternadas, cinco blancas y cuatro azules. En la esquina superior izquierda hay un sol dorado con rostro sobre fondo blanco.", "capitalLocation": "En la costa sur, junto al Río de la Plata.", "coordinates": [-56.186823, -34.905376], "source": "https://data.un.org/legacy/en/iso/uy.html", "note": ""}'::jsonb);

insert into geography_private.catalog values ('ve', '{"id": "ve", "name": "Venezuela", "capital": "Caracas", "flag": "/geografia/flags/cbc3b2f4c876b19e1ce1a963.svg", "flagDescription": "Tres franjas horizontales iguales: amarilla, azul y roja. Ocho estrellas blancas forman un arco en la franja azul. Sin escudo.", "capitalLocation": "En el norte, cerca de la costa del mar Caribe.", "coordinates": [-66.918983, 10.502944], "source": "https://data.un.org/legacy/en/iso/ve.html", "note": ""}'::jsonb);
