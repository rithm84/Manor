-- Run on staging after migrations. All changes roll back.
begin;
insert into auth.users(id,aud,role,email,created_at,updated_at) values
 ('77777777-7777-4777-8777-777777777771','authenticated','authenticated','trash-blocks@example.invalid',now(),now());
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"77777777-7777-4777-8777-777777777771","role":"authenticated"}',true);
do $$
declare cmd uuid:=gen_random_uuid();
begin
 perform public.manor_command(gen_random_uuid(),'save_profile','{"name":"Blocks test","timezone":"America/Los_Angeles","settings":{},"expected_revision":0}');
 perform public.manor_command(gen_random_uuid(),'create_context','{"id":"blocks-context","name":"Work","color":"plum","icon":"house","expected_revision":0}');
 perform public.manor_command(gen_random_uuid(),'create_task',jsonb_build_object('id','blocks-task','title','Scheduled task','context_id','blocks-context','status','Not started','due',current_date,'expected_revision',0));
 perform public.manor_command(gen_random_uuid(),'create_task',jsonb_build_object('id','blocks-keep','title','Other task','context_id','blocks-context','status','Not started','due',current_date,'expected_revision',0));
 perform public.manor_command(gen_random_uuid(),'save_scratch_block',jsonb_build_object('id','block-a','task_id','blocks-task','date',current_date,'start_time','18:30','end_time','19:30','portion','full task','expected_revision',0));
 perform public.manor_command(gen_random_uuid(),'save_scratch_block',jsonb_build_object('id','block-b','task_id','blocks-task','date',current_date,'start_time','20:00','end_time','20:30','portion','full task','expected_revision',0));
 perform public.manor_command(gen_random_uuid(),'save_scratch_block',jsonb_build_object('id','block-keep','task_id','blocks-keep','date',current_date,'start_time','21:00','end_time','21:30','portion','full task','expected_revision',0));
 perform public.manor_command(gen_random_uuid(),'save_scratch_block',jsonb_build_object('id','block-free','date',current_date,'start_time','22:00','end_time','22:30','portion','Reading','expected_revision',0));

 perform public.manor_command(cmd,'trash_task','{"id":"blocks-task","expected_revision":1}');
 perform set_config('test.trash_command',cmd::text,true);
 if exists(select 1 from public.scratch_blocks where task_id='blocks-task') then raise exception 'Trashed task kept its blocks'; end if;
 if (select count(*) from public.scratch_blocks where id in ('block-keep','block-free'))<>2 then raise exception 'Trash removed unrelated blocks'; end if;

 perform public.manor_command(gen_random_uuid(),'restore_task','{"id":"blocks-task","expected_revision":2}');
 if exists(select 1 from public.scratch_blocks where task_id='blocks-task') then raise exception 'Restore brought blocks back'; end if;
end $$;
reset role;
do $$
declare cmd uuid:=current_setting('test.trash_command')::uuid;
 owner uuid:='77777777-7777-4777-8777-777777777771';
begin
 if (select count(*) from public.action_events where user_id=owner and command_id=cmd and object_type='scratch_blocks')<>2
 then raise exception 'Block removal was not recorded with the trash command'; end if;
 if (select count(*) from manor_private.workspace_changes where user_id=owner and object_type='scratch_blocks' and change='delete'
     and object_key->>'id' in ('block-a','block-b'))<>2
 then raise exception 'Block removal did not reach the change feed'; end if;
end $$;
rollback;
