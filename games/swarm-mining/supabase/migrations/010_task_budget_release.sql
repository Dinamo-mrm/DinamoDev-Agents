-- M1 task budget accounting: release reservations for cancelled or failed work.
begin;

alter table game.agent_tasks
  add column if not exists budget_released boolean not null default false,
  add column if not exists budget_consumed boolean not null default false;

create or replace function game.release_agent_task_budget_on_terminal()
returns trigger
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_gold numeric(20,8);
  v_energy numeric(20,8);
  v_usage_date date;
begin
  if new.status not in ('failed','cancelled')
     or old.status in ('failed','cancelled')
     or new.budget_released then
    return new;
  end if;

  v_gold := coalesce((new.resource_budget->>'gold')::numeric,0);
  v_energy := coalesce((new.resource_budget->>'energy')::numeric,0);
  v_usage_date := (new.created_at at time zone 'utc')::date;

  if not new.budget_consumed then
    update game.guild_daily_task_usage
       set reserved_gold=greatest(0,reserved_gold-v_gold),
           reserved_energy=greatest(0,reserved_energy-v_energy),
           updated_at=now()
     where guild_id=new.guild_id and usage_date=v_usage_date;
  end if;

  update game.agent_tasks set budget_released=true where id=new.id;
  new.budget_released := true;
  return new;
end;
$fn$;

drop trigger if exists trg_release_agent_task_budget on game.agent_tasks;
create trigger trg_release_agent_task_budget
after update of status on game.agent_tasks
for each row
when (new.status in ('failed','cancelled') and old.status not in ('failed','cancelled'))
execute function game.release_agent_task_budget_on_terminal();

revoke all on function game.release_agent_task_budget_on_terminal() from public,anon,authenticated;
grant execute on function game.release_agent_task_budget_on_terminal() to service_role;

commit;
