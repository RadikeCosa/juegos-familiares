-- Runs on the disposable geography_test database, never against remote data.
begin;
insert into auth.users(id) values ('10000000-0000-4000-8000-000000000001'),('10000000-0000-4000-8000-000000000002'),('10000000-0000-4000-8000-000000000003');
insert into public.groups(id,name,admin_player_id) values('20000000-0000-4000-8000-000000000001','Grupo ficticio A','30000000-0000-4000-8000-000000000001'),('20000000-0000-4000-8000-000000000002','Grupo ficticio B','30000000-0000-4000-8000-000000000003');
insert into public.players(id,group_id,auth_user_id,nickname) values('30000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','Alex'),('30000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000002','Bea'),('30000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000003','Cris');
do $$
declare x jsonb; y jsonb; a geography_private.attempts; q jsonb; op uuid; v integer; b jsonb;
begin
 perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
 op=gen_random_uuid(); b=jsonb_build_object('mode','exam','operationId',op);
 x=public.geography_action('create',b)->'attempt';
 y=public.geography_action('create',b)->'attempt';
 assert x->>'id'=y->>'id','create must be idempotent';
 assert jsonb_array_length(x->'questions')=24;
 assert not exists(select 1 from jsonb_array_elements(x->'questions') e where e ? 'correctOptionId' or e ? 'countryId' or e ? 'feedback'),'exam solutions leaked';
 select * into a from geography_private.attempts where id=(x->>'id')::uuid;
 begin perform public.geography_action('finish',jsonb_build_object('attemptId',a.id,'version',a.version,'operationId',gen_random_uuid())); raise exception 'incomplete finish accepted'; exception when sqlstate '22023' then null; end;
 perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000002',true);
 begin perform public.geography_action('read',jsonb_build_object('attemptId',a.id)); raise exception 'peer attempt exposed'; exception when sqlstate 'G0001' then null; end;
 perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000003',true);
 assert jsonb_array_length(public.geography_action('family')->'members')=1,'cross-group board';
 begin perform public.geography_action('read',jsonb_build_object('attemptId',a.id)); raise exception 'cross-group attempt exposed'; exception when sqlstate 'G0001' then null; end;
 perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
 for q in select e from jsonb_array_elements(a.questions) e loop
  op=gen_random_uuid(); b=jsonb_build_object('attemptId',a.id,'version',a.version,'operationId',op,'questionId',q->>'id','optionId',q->>'correctOptionId');
  x=public.geography_action('answer',b)->'attempt'; y=public.geography_action('answer',b)->'attempt';assert x=y,'duplicate answer differs';
  assert not exists(select 1 from jsonb_array_elements(x->'questions') e where e ? 'feedback');
  a.version=(x->>'version')::integer;
 end loop;
 begin perform public.geography_action('finish',jsonb_build_object('attemptId',a.id,'version',1,'operationId',gen_random_uuid())); raise exception 'stale version accepted'; exception when sqlstate 'G0002' then null; end;
 x=public.geography_action('finish',jsonb_build_object('attemptId',a.id,'version',a.version,'operationId',gen_random_uuid()))->'attempt';
 assert x->>'score'='24' and x->>'passed'='true';
 assert (public.geography_action('progress')->>'approved')::boolean;
 x=public.geography_action('create',jsonb_build_object('mode','practice','operationId',gen_random_uuid()))->'attempt';select * into a from geography_private.attempts where id=(x->>'id')::uuid;
 q=a.questions->0;
 x=public.geography_action('answer',jsonb_build_object('attemptId',a.id,'version',a.version,'operationId',gen_random_uuid(),'questionId',q->>'id','optionId',(select e->>'id' from jsonb_array_elements(q->'options') e where e->>'id'<>q->>'correctOptionId' limit 1)))->'attempt';
 assert (x->'questions'->0->'feedback'->>'correct')='false';
 assert not (x->'questions'->1 ? 'feedback');
 a.version=(x->>'version')::integer;
 begin perform public.geography_action('answer',jsonb_build_object('attemptId',a.id,'version',a.version,'operationId',gen_random_uuid(),'questionId',q->>'id','optionId',q->>'correctOptionId')); raise exception 'practice overwrite accepted'; exception when sqlstate '22023' then null; end;
 for q in select e from jsonb_array_elements(a.questions) with ordinality z(e,n) where n>1 loop
  x=public.geography_action('answer',jsonb_build_object('attemptId',a.id,'version',a.version,'operationId',gen_random_uuid(),'questionId',q->>'id','optionId',q->>'correctOptionId'))->'attempt';a.version=(x->>'version')::integer;
 end loop;
 perform public.geography_action('finish',jsonb_build_object('attemptId',a.id,'version',a.version,'operationId',gen_random_uuid()));
 x=public.geography_action('create',jsonb_build_object('mode','practice','reviewAttemptId',a.id,'operationId',gen_random_uuid()))->'attempt';assert jsonb_array_length(x->'questions')=1;
 assert not has_schema_privilege('authenticated','geography_private','usage');
 assert not has_function_privilege('anon','public.geography_action(text,jsonb)','execute');
end $$;
set local role authenticated;
do $$ begin assert public.geography_action('progress') ? 'practice'; end $$;
do $$ begin
 begin perform 1 from geography_private.attempts; raise exception 'private table accessible'; exception when insufficient_privilege then null; end;
end $$;
reset role;
rollback;
