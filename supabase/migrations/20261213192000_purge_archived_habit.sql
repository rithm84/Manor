-- Live deletion and isolated recovery share the same erasure path. Inserting the
-- tombstone invalidates frozen weekly inputs before any source rows disappear.
create function manor_private.erase_habit(owner_id uuid, habit_key text)
returns void language plpgsql security invoker set search_path='' as $$
declare review_key text;
begin
 for review_key in
  select distinct review_id from manor_private.review_sources
  where user_id=owner_id and object_id=habit_key
   and object_type in ('habits','habit_lifecycle','habit_entries','habit_freeze_intents')
 loop
  delete from public.weekly_reviews where user_id=owner_id and id=review_key;
  update public.action_events set changes='{"purged":true}',provenance=null,object_id=null,scrubbed_at=now()
   where user_id=owner_id and object_type='weekly_reviews' and object_id=review_key;
  update manor_private.command_receipts set response=jsonb_build_object('command_id',command_id,'operation',operation,'purged',true)
   where user_id=owner_id and operation='save_weekly_review' and response->'record'->>'id'=review_key;
 end loop;

 -- Lifecycle, entries, freeze intents and usage cascade. Delete their history
 -- after the cascades so that the delete events themselves cannot retain values.
 delete from public.habits where user_id=owner_id and id=habit_key;
 delete from public.action_events where user_id=owner_id and object_id=habit_key
  and object_type in ('habits','habit_lifecycle','habit_entries','habit_freeze_intents','habit_freeze_usage');

 -- Freeze and reorder commands return the entire habit state in their receipts.
 update manor_private.command_receipts
 set response=jsonb_build_object('command_id',command_id,'operation',operation,'purged',true)
 where user_id=owner_id and (
  (operation in ('create_habit','update_habit','set_habit_status') and response->'record'->>'id'=habit_key)
  or (operation in ('log_habit','clear_habit_entry') and response->'record'->>'habit_id'=habit_key)
  or (operation in ('apply_habit_freeze','clear_habit_freeze','reorder_habits')
      and response->'record'->'habits' @> jsonb_build_array(jsonb_build_object('id',habit_key)))
 );
end $$;
revoke all on function manor_private.erase_habit(uuid,text) from public,anon,authenticated;
grant execute on function manor_private.erase_habit(uuid,text) to manor_commands;

create function manor_private.purge_habit_command(p jsonb)
returns jsonb language plpgsql security invoker set search_path='' as $$
declare h public.habits;
begin
 if auth.jwt()->>'client_id' is not null then
  raise exception using errcode='42501', message='Only you can delete an archived habit in Manor';
 end if;
 select * into h from public.habits where user_id=auth.uid() and id=p->>'id' for update;
 if not found then raise exception using errcode='P0002',message='Habit is unavailable'; end if;
 perform manor_private.require_revision(h.revision,(p->>'expected_revision')::bigint,to_jsonb(h));
 if (select status from public.habit_lifecycle
     where user_id=auth.uid() and habit_id=h.id and date<=manor_private.today()
     order by date desc limit 1) is distinct from 'retired' then
  raise exception using errcode='22023', message='Archive this habit before deleting it permanently';
 end if;

 insert into manor_private.purge_tombstones(user_id,object_type,object_id) values(auth.uid(),'habits',h.id);
 perform manor_private.erase_habit(auth.uid(),h.id);
 -- Wake other clients without retaining an identifier or a copy of the habit.
 insert into public.action_events(user_id,command_id,actor,operation,object_type,changes,scrubbed_at)
 values(auth.uid(),current_setting('manor.command_id')::uuid,'user','purge_habit','habits','{"purged":true}',now());
 return jsonb_build_object('purged',true);
end $$;
revoke all on function manor_private.purge_habit_command(jsonb) from public,anon,authenticated;
grant execute on function manor_private.purge_habit_command(jsonb) to manor_commands;

CREATE OR REPLACE FUNCTION manor_private.command(p_command_id uuid, p_operation text, p_input jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare receipt manor_private.command_receipts; fingerprint text; result jsonb;
begin
 if auth.uid() is null then raise exception using errcode='42501',message='Sign in before using Manor'; end if;
 if auth.jwt()->>'client_id' is not null and not manor_private.mcp_allowed(true) then raise exception using errcode='42501',message='This agent is not authorized to write'; end if;
 if p_command_id is null or p_operation is null or jsonb_typeof(p_input) is distinct from 'object' or octet_length(p_input::text)>13000000 then raise exception 'Command requires an ID, operation, and bounded object input'; end if;
 perform pg_advisory_xact_lock(hashtextextended(auth.uid()::text,0));
 fingerprint:=encode(sha256(convert_to(p_operation||p_input::text,'UTF8')),'hex');
 select * into receipt from manor_private.command_receipts where user_id=auth.uid() and command_id=p_command_id;
 if found then
  if receipt.input_hash<>fingerprint then raise exception using errcode='22023',message='Command ID was already used with different input'; end if;
  if receipt.response->>'purged'='true' then raise exception using errcode='P0002',message='Command result was purged'; end if;
  return receipt.response||jsonb_build_object('replayed',true);
 end if;
 if exists(select 1 from manor_private.purge_tombstones where user_id=auth.uid() and object_id=p_input->>'id') then raise exception using errcode='P0002',message='Record was permanently purged and cannot be restored'; end if;
 perform set_config('manor.command_id',p_command_id::text,true);
 perform set_config('manor.actor',case when auth.jwt()->>'client_id' is null then 'user' else 'codex' end,true);
 perform set_config('manor.operation',p_operation,true);
 perform set_config('manor.provenance',coalesce((p_input->'provenance')::text,''),true);
 if p_operation='save_weekly_review' then result:=manor_private.weekly_review_command(p_input);
 elsif p_operation in ('import_note','duplicate_note','duplicate_note_blocks','remove_empty_note_folder','edit_note_media') then result:=manor_private.notes_tool_command(p_operation,p_input);
 elsif p_operation in ('update_preferences','retry_background_run') then result:=manor_private.workspace_tool_command(p_operation,p_input);
 elsif p_operation in ('link_records','unlink_records') then result:=manor_private.related_tool_command(p_operation,p_input);
 elsif p_operation='correct_mood_focus_history' then
  result:=manor_private.mood_focus_history_command(p_input);
 elsif p_operation in ('apply_leetcode_freeze','clear_leetcode_freeze') then
  raise exception using errcode='22023',message='Practice streaks and freezes have been removed';
 elsif p_operation in ('merge_problem_duplicates','unmerge_problem_duplicate') then
  result:=manor_private.problem_duplicate_command(p_operation,p_input);
 elsif p_operation in ('save_problem','import_problems','save_problem_view','delete_problem_view','save_problem_draft') then
  result:=manor_private.problem_library_command(p_operation,p_input);
 elsif p_operation=any(array['start_pomodoro_session','pause_pomodoro_session','resume_pomodoro_session','end_pomodoro_session','update_pomodoro_session','delete_pomodoro_session','log_pomodoro_session','save_pomodoro_settings']) then result:=manor_private.pomodoro_command(p_operation,p_input);
 elsif p_operation='queue_embedding' then result:=manor_private.queue_embedding(p_input);
 elsif p_operation='edit_note_blocks' then result:=manor_private.edit_note_blocks(p_input);
 elsif p_operation=any(array['create_recurring_task','convert_task_to_series','skip_task_occurrence','update_future_task_occurrences']) then result:=manor_private.recurrence_command(p_operation,p_input);
 elsif p_operation=any(array['add_job_listing','touch_note','move_note_block','move_note_blocks','remove_capture']) then result:=manor_private.extra_command(p_operation,p_input);
 elsif p_operation=any(array['allocate_file','remove_resume']) then result:=manor_private.files_command(p_operation,p_input);
 elsif p_operation=any(array['apply_habit_freeze','clear_habit_freeze','reorder_habits']) then result:=manor_private.streak_command(p_operation,p_input);
 elsif p_operation=any(array['save_profile','create_context','update_context','remove_context','create_task','update_task','trash_task','restore_task','save_scratch_block','delete_scratch_block','save_task_view','delete_task_view']) then result:=manor_private.home_command(p_operation,p_input);
 elsif p_operation='purge_habit' then result:=manor_private.purge_habit_command(p_input);
 elsif p_operation='purge_note' then result:=manor_private.purge_note_command(p_input);
 elsif p_operation=any(array['create_note_folder','update_note_folder','remove_note_folder','create_note','update_note','move_note','archive_note','trash_note','restore_note','restore_note_version','propose_note_edits','resolve_note_suggestions']) then result:=manor_private.notes_command(p_operation,p_input);
 elsif p_operation=any(array['log_daily_ratings','create_attempt','update_attempt','delete_attempt','save_mistake','delete_mistake','create_application','update_application','change_application_stage','trash_application','restore_application','create_habit','update_habit','set_habit_status','log_habit','clear_habit_entry','save_capture','save_weekly_review']) then result:=manor_private.domain_command(p_operation,p_input);
 else raise exception using errcode='22023',message='Unsupported Manor operation: '||p_operation;
 end if;
 result:=jsonb_build_object('command_id',p_command_id,'operation',p_operation,'record',result,'replayed',false);
 insert into manor_private.command_receipts(user_id,command_id,operation,input_hash,response) values(auth.uid(),p_command_id,p_operation,fingerprint,result);
 return result;
end $function$;

create or replace function public.manor_reconcile_recovery(p_ledger jsonb) returns integer language plpgsql security definer set search_path='' as $$
declare item record; removed int:=0; review_key text;
begin
 if current_setting('manor.recovery_isolated',true) is distinct from 'yes' then raise exception 'Enable the isolated recovery session guard first'; end if;
 for item in select * from jsonb_to_recordset(p_ledger) as e(user_id uuid,object_type text,object_id text,purged_at timestamptz,series_id text,occurrence_date date,parent_folder_id text) loop
  insert into manor_private.purge_tombstones(user_id,object_type,object_id,purged_at,series_id,occurrence_date,parent_folder_id) values(item.user_id,item.object_type,item.object_id,item.purged_at,item.series_id,item.occurrence_date,item.parent_folder_id) on conflict do nothing;
  perform set_config('manor.command_id',gen_random_uuid()::text,true);
  perform set_config('manor.operation','recovery_purge',true);
  if item.object_type='habits' then
   perform manor_private.erase_habit(item.user_id,item.object_id);
   removed:=removed+1;
   continue;
  end if;
  for review_key in select review_id from manor_private.review_sources where user_id=item.user_id and object_type=item.object_type and object_id=item.object_id loop
   delete from public.weekly_reviews where user_id=item.user_id and id=review_key;
   update public.action_events set changes='{}',provenance=null,object_id=null,scrubbed_at=now() where user_id=item.user_id and object_type='weekly_reviews' and object_id=review_key;
   update manor_private.command_receipts set response=jsonb_build_object('purged',true) where user_id=item.user_id and response->'record'->>'id'=review_key;
  end loop;
  if item.object_type='tasks' then delete from public.tasks where user_id=item.user_id and id=item.object_id;
  elsif item.object_type='job_roles' then delete from public.job_roles where user_id=item.user_id and id=item.object_id;
  elsif item.object_type='leetcode_attempts' then delete from public.leetcode_attempts where user_id=item.user_id and id=item.object_id;
  elsif item.object_type='leetcode_notes' then delete from public.leetcode_notes where user_id=item.user_id and id=item.object_id;
  elsif item.object_type='note_folders' then
   update public.note_pages set folder_id=case when exists(select 1 from public.note_folders f where f.user_id=item.user_id and f.id=item.parent_folder_id) then item.parent_folder_id end where user_id=item.user_id and folder_id=item.object_id;
   update public.note_folders set parent_folder_id=case when exists(select 1 from public.note_folders f where f.user_id=item.user_id and f.id=item.parent_folder_id) then item.parent_folder_id end where user_id=item.user_id and parent_folder_id=item.object_id;
   delete from public.note_folders where user_id=item.user_id and id=item.object_id;
  elsif item.object_type='note_pages' then
   update public.file_objects set status='purging',name='Deleted file' where user_id=item.user_id and purpose='note' and parent_id=item.object_id;
   delete from public.note_pages where user_id=item.user_id and id=item.object_id;
  elsif item.object_type='kb_entries' then
   update public.file_objects set status='purging',name='Deleted file' where user_id=item.user_id and purpose='capture' and parent_id=item.object_id;
   delete from public.kb_entries where user_id=item.user_id and id=item.object_id::uuid;
  elsif item.object_type='file_objects' then
   update public.job_roles set resume_id=null where user_id=item.user_id and resume_id=item.object_id::uuid;
   delete from public.resumes where user_id=item.user_id and id=item.object_id::uuid;
   delete from public.note_attachments where user_id=item.user_id and id=item.object_id::uuid;
   update public.profiles set settings=settings-'avatar_file_id' where user_id=item.user_id and settings->>'avatar_file_id'=item.object_id;
   update public.kb_entries set screenshot_path=null where user_id=item.user_id and screenshot_path=(select storage_path from public.file_objects where user_id=item.user_id and id=item.object_id::uuid);
   update public.file_objects set status='purging',name='Deleted file' where user_id=item.user_id and id=item.object_id::uuid;
   update public.action_events set changes='{}',provenance=null,object_id=null,scrubbed_at=now() where user_id=item.user_id and object_type in ('resumes','note_attachments','file_objects') and object_id=item.object_id;
  else raise exception 'Unsupported recovery tombstone type: %',item.object_type;
  end if;
  update public.action_events set changes=jsonb_build_object('purged',true),provenance=null,object_id=null,scrubbed_at=now() where user_id=item.user_id and ((object_type=item.object_type and object_id=item.object_id) or (object_type='scratch_blocks' and (changes->'task_id'->>'before'=item.object_id or changes->'task_id'->>'after'=item.object_id)) or (object_type='note_suggestions' and changes::text like '%'||item.object_id||'%'));
  update manor_private.command_receipts set response=jsonb_build_object('command_id',command_id,'operation',operation,'purged',true) where user_id=item.user_id and response::text like '%'||to_jsonb(item.object_id)::text||'%';
  removed:=removed+1;
 end loop;
 return removed;
end $$;
