-- A task moved to Trash takes its time blocks with it, whichever path trashed it (the app, Alfred, or an agent).
-- The blocks are deleted in the same transaction as the trash, so the action history and the workspace change feed
-- record them under the same command. Restoring the task does not bring the blocks back.
create function manor_private.remove_trashed_task_blocks() returns trigger language plpgsql security definer set search_path='' as $$
begin
 delete from public.scratch_blocks where user_id=new.user_id and task_id=new.id;
 return null;
end $$;

revoke all on function manor_private.remove_trashed_task_blocks() from public,anon,authenticated,manor_commands;

create trigger remove_blocks_on_trash after update of deleted_at on public.tasks for each row
 when (old.deleted_at is null and new.deleted_at is not null)
 execute function manor_private.remove_trashed_task_blocks();
