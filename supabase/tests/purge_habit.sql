-- Run on staging after migrations. All changes roll back.
begin;
insert into auth.users(id,aud,role,email,created_at,updated_at) values
 ('66666666-6666-4666-8666-666666666661','authenticated','authenticated','habit-owner@example.invalid',now(),now()),
 ('66666666-6666-4666-8666-666666666662','authenticated','authenticated','habit-other@example.invalid',now(),now());
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"66666666-6666-4666-8666-666666666661","role":"authenticated"}',true);
select public.manor_command(gen_random_uuid(),'save_profile','{"name":"Habit owner","timezone":"America/Los_Angeles","settings":{},"expected_revision":0}');
select public.manor_command(gen_random_uuid(),'create_habit','{"id":"erase-me","name":"Old routine","kind":"quantized","target_label":"4 cups","expected_revision":0}');
select public.manor_command(gen_random_uuid(),'create_habit','{"id":"keep-me","name":"Read","kind":"binary","expected_revision":0}');
reset role;
update public.habits set created_on=created_on-1 where user_id=auth.uid() and id='erase-me';
update public.habit_lifecycle set date=date-1 where user_id=auth.uid() and habit_id='erase-me';
set local role authenticated;
do $$
declare today date:=(now() at time zone 'America/Los_Angeles')::date;
 s jsonb; cmd uuid:=gen_random_uuid(); input jsonb:='{"id":"erase-me","expected_revision":4}';
begin
 perform public.manor_command(gen_random_uuid(),'log_habit',jsonb_build_object('id','erase-me','date',today,'value',50,'expected_revision',0));
 perform public.manor_command(gen_random_uuid(),'apply_habit_freeze',jsonb_build_object('id','erase-me','date',today-1,'expected_revision',1));
 begin
  perform public.manor_command(cmd,'purge_habit','{"id":"erase-me","expected_revision":2}');
  raise exception 'Deleted an active habit';
 exception when invalid_parameter_value then if sqlerrm not like 'Archive this habit%' then raise; end if; end;
 perform public.manor_command(gen_random_uuid(),'set_habit_status','{"id":"erase-me","expected_revision":2,"status":"paused"}');
 begin
  perform public.manor_command(cmd,'purge_habit','{"id":"erase-me","expected_revision":3}');
  raise exception 'Deleted a paused habit';
 exception when invalid_parameter_value then if sqlerrm not like 'Archive this habit%' then raise; end if; end;
 perform public.manor_command(gen_random_uuid(),'set_habit_status',input||'{"expected_revision":3,"status":"retired"}');
 begin
  perform public.manor_command(cmd,'purge_habit','{"id":"erase-me","expected_revision":3}');
  raise exception 'Accepted a stale confirmation';
 exception when sqlstate 'PT409' then null; end;

 s:=public.manor_weekly_review_input('2026-03-02 06:00Z','2026-03-09 05:00Z');
 perform public.manor_command(gen_random_uuid(),'save_weekly_review',jsonb_build_object(
  'id','habit-review','period_start',s->'period_start','period_end',s->'period_end','timezone',s->'timezone',
  'snapshot_id',s->'snapshot_id','input_watermark',s->'input_watermark','expected_revision',0,'title','Review','content','Old routine'));
 perform public.manor_authorize_mcp_client('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaab',true);
 begin
  perform set_config('request.jwt.claims','{"sub":"66666666-6666-4666-8666-666666666661","role":"authenticated","client_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaab"}',true);
  perform public.manor_command(cmd,'purge_habit',input);
  raise exception 'Agent could delete an archived habit';
 exception when insufficient_privilege then if sqlerrm not like 'Only you%' then raise; end if; end;
 begin
  perform set_config('request.jwt.claims','{"sub":"66666666-6666-4666-8666-666666666662","role":"authenticated"}',true);
  perform public.manor_command(cmd,'purge_habit',input);
  raise exception 'Another account could delete a habit';
 exception when no_data_found then if sqlerrm<>'Habit is unavailable' then raise; end if; end;

 if public.manor_command(cmd,'purge_habit',input)#>>'{record,purged}' is distinct from 'true'
 then raise exception 'Purge was not confirmed'; end if;
 if public.manor_command(cmd,'purge_habit',input)->>'replayed' is distinct from 'true'
 then raise exception 'Purge retry did not replay'; end if;
 if public.manor_habits_state()::text like '%erase-me%' or not exists(select 1 from public.habits where id='keep-me')
 then raise exception 'Unexpected remaining habit state'; end if;
 if exists(select 1 from public.action_events where object_id='erase-me' or changes::text like '%Old routine%')
 or exists(select 1 from public.weekly_reviews where id='habit-review') then raise exception 'History survived purge'; end if;
 begin
  perform public.manor_command(gen_random_uuid(),'create_habit','{"id":"erase-me","name":"Resurrected","kind":"binary","expected_revision":0}');
  raise exception 'Recreated a purged habit';
 exception when no_data_found then if sqlerrm not like 'Record was permanently purged%' then raise; end if; end;
end $$;
reset role;
do $$
begin
 if exists(select 1 from manor_private.command_receipts where user_id=auth.uid() and
   (response::text like '%erase-me%' or response::text like '%Old routine%'))
 or exists(select 1 from manor_private.weekly_review_snapshots where user_id=auth.uid() and payload is not null)
 then raise exception 'A receipt or snapshot retained the habit'; end if;
 if not exists(select 1 from manor_private.workspace_changes where user_id=auth.uid() and object_type='habits'
  and object_key->>'id'='erase-me' and change='delete') then raise exception 'Missing mirror deletion'; end if;

 -- A backup may predate retirement. Its restored copy must still honor the deletion.
 perform set_config('manor.recovery_isolated','yes',true);
 perform public.manor_reconcile_recovery(jsonb_build_array(jsonb_build_object(
  'user_id',auth.uid(),'object_type','habits','object_id','keep-me','purged_at',now())));
 if exists(select 1 from public.habits where user_id=auth.uid()) then raise exception 'Restored a deleted habit'; end if;
end $$;
rollback;
