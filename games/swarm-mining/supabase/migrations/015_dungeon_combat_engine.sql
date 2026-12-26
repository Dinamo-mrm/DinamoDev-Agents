-- M1 turn-based dungeon combat. All combat outcomes are calculated in SQL.
begin;

create table if not exists game.dungeon_combat_state (
  expedition_id uuid primary key references game.dungeon_expeditions(id) on delete restrict,
  enemy_hp integer not null check (enemy_hp >= 0),
  enemy_max_hp integer not null check (enemy_max_hp > 0),
  party_hp integer not null check (party_hp >= 0),
  party_max_hp integer not null check (party_max_hp > 0),
  turn_no integer not null default 0 check (turn_no >= 0),
  defending boolean not null default false,
  combat_status text not null default 'active' check (combat_status in ('active','victory','defeat')),
  updated_at timestamptz not null default now()
);
create table if not exists game.dungeon_combat_turns (
  id uuid primary key default gen_random_uuid(),
  expedition_id uuid not null references game.dungeon_expeditions(id) on delete restrict,
  turn_no integer not null,
  action text not null check (action in ('attack','defend','skill')),
  idempotency_key text not null unique,
  player_damage integer not null default 0,
  enemy_damage integer not null default 0,
  enemy_hp_after integer not null,
  party_hp_after integer not null,
  created_at timestamptz not null default now(),
  unique(expedition_id,turn_no)
);
alter table game.dungeon_combat_state enable row level security;
alter table game.dungeon_combat_turns enable row level security;
revoke all on game.dungeon_combat_state,game.dungeon_combat_turns from public,anon,authenticated;

create or replace function game.initialize_dungeon_combat()
returns trigger language plpgsql security definer set search_path=''
as $fn$
declare
 v_rank integer;
 v_party integer;
begin
 v_rank:=case new.enemy_rank when 'E' then 1 when 'D' then 2 when 'C' then 3 when 'B' then 4 when 'A' then 5 else 6 end;
 select coalesce(sum(case rank when 'E' then 1 when 'D' then 2 when 'C' then 3 when 'B' then 4 when 'A' then 5 else 6 end),0)
 into v_party from game.agent_units
 where id=any((select party_agent_ids from game.dungeon_expeditions where id=new.expedition_id));
 v_party:=greatest(v_party*30,60);
 insert into game.dungeon_combat_state(expedition_id,enemy_hp,enemy_max_hp,party_hp,party_max_hp)
 values(new.expedition_id,60*v_rank,60*v_rank,v_party,v_party)
 on conflict(expedition_id) do nothing;
 return new;
end;
$fn$;
drop trigger if exists trg_initialize_dungeon_combat on game.dungeon_encounters;
create trigger trg_initialize_dungeon_combat after insert on game.dungeon_encounters
for each row execute function game.initialize_dungeon_combat();

create or replace function game.play_dungeon_combat_turn(
 p_user_id uuid,p_expedition_id uuid,p_action text,p_idempotency_key text
) returns jsonb
language plpgsql security definer set search_path=''
as $fn$
declare
 v_exp game.dungeon_expeditions%rowtype;
 v_state game.dungeon_combat_state%rowtype;
 v_attack integer;
 v_enemy_attack integer;
 v_reward integer;
 v_resource text;
 v_party_rank integer;
 v_existing game.dungeon_combat_turns%rowtype;
begin
 if p_idempotency_key is null or length(p_idempotency_key)<16 or length(p_idempotency_key)>128 then
  raise exception using errcode='22023',message='idempotency_key_required';
 end if;
 select * into v_existing from game.dungeon_combat_turns where idempotency_key=p_idempotency_key;
 if found then
  select * into v_state from game.dungeon_combat_state where expedition_id=v_existing.expedition_id;
  return jsonb_build_object('replayed',true,'status',v_state.combat_status,'enemyHp',v_state.enemy_hp,'partyHp',v_state.party_hp,'turn',v_existing.turn_no,'playerDamage',v_existing.player_damage,'enemyDamage',v_existing.enemy_damage);
 end if;
 if p_action not in ('attack','defend','skill') then
  raise exception using errcode='22023',message='invalid_combat_action';
 end if;
 select e.* into v_exp from game.dungeon_expeditions e
 join game.guilds g on g.id=e.guild_id
 where e.id=p_expedition_id and g.owner_id=p_user_id for update of e;
 if not found then raise exception using errcode='P0001',message='expedition_not_found_or_not_owned'; end if;
 select * into v_state from game.dungeon_combat_state
 where expedition_id=p_expedition_id for update;
 if not found then raise exception using errcode='P0001',message='combat_state_not_initialized'; end if;
 if v_state.combat_status<>'active' then
  return jsonb_build_object('replayed',true,'status',v_state.combat_status,'enemyHp',v_state.enemy_hp,'partyHp',v_state.party_hp,'turn',v_state.turn_no);
 end if;
 if v_exp.status<>'active' then raise exception using errcode='P0001',message='expedition_not_active'; end if;
 select coalesce(sum(case rank when 'E' then 1 when 'D' then 2 when 'C' then 3 when 'B' then 4 when 'A' then 5 else 6 end),0)
 into v_party_rank from game.agent_units where id=any(v_exp.party_agent_ids) and guild_id=v_exp.guild_id;
 if p_action='skill' and mod(v_state.turn_no,3)<>0 then
  raise exception using errcode='P0001',message='skill_cooldown_active';
 end if;
 v_attack:=case p_action when 'attack' then greatest(8,v_party_rank*5) when 'skill' then greatest(15,v_party_rank*8) else 0 end;
 v_attack:=least(v_state.enemy_hp,v_attack);
 v_enemy_attack:=case when p_action='defend' then 2 else 8 end;
 if v_state.enemy_hp-v_attack>0 then
  v_enemy_attack:=least(v_state.party_hp,greatest(1,v_enemy_attack+(case when v_exp.dungeon_rank in ('A','S') then 8 when v_exp.dungeon_rank in ('C','B') then 4 else 0 end)));
 else v_enemy_attack:=0;
 end if;
 update game.dungeon_combat_state set
  enemy_hp=enemy_hp-v_attack,party_hp=party_hp-v_enemy_attack,
  turn_no=turn_no+1,defending=(p_action='defend'),
  combat_status=case when enemy_hp-v_attack<=0 then 'victory' when party_hp-v_enemy_attack<=0 then 'defeat' else 'active' end,
  updated_at=now()
 where expedition_id=p_expedition_id returning * into v_state;
 insert into game.dungeon_combat_turns(expedition_id,turn_no,action,idempotency_key,player_damage,enemy_damage,enemy_hp_after,party_hp_after)
 values(p_expedition_id,v_state.turn_no,p_action,p_idempotency_key,v_attack,v_enemy_attack,v_state.enemy_hp,v_state.party_hp);
 if v_state.combat_status='victory' then
  v_resource:=case when v_exp.dungeon_rank in ('A','S') then 'crystal' else 'iron' end;
  v_reward:=(case v_exp.dungeon_rank when 'E' then 2 when 'D' then 4 when 'C' then 6 when 'B' then 8 when 'A' then 10 else 12 end)+cardinality(v_exp.party_agent_ids);
  update game.dungeon_expeditions set status='succeeded',resolved_at=now(),reward_resource_code=v_resource,reward_quantity=v_reward
  where id=p_expedition_id;
  insert into game.inventory(guild_id,resource_code,quantity) values(v_exp.guild_id,v_resource,v_reward)
  on conflict(guild_id,resource_code) do update set quantity=game.inventory.quantity+excluded.quantity,updated_at=now();
  insert into game.ledger_entries(guild_id,event_type,resource_code,delta,reference_id,idempotency_key,metadata)
  values(v_exp.guild_id,'dungeon_reward',v_resource,v_reward,p_expedition_id,'dungeon-reward:'||p_expedition_id::text,
   jsonb_build_object('rank',v_exp.dungeon_rank,'combatTurns',v_state.turn_no));
  update game.dungeon_encounters set defeated=true where expedition_id=p_expedition_id;
  update game.agent_units set status='idle' where id=any(v_exp.party_agent_ids) and guild_id=v_exp.guild_id and status='working';
 elsif v_state.combat_status='defeat' then
  update game.dungeon_expeditions set status='failed',resolved_at=now() where id=p_expedition_id;
  update game.agent_units set status='idle' where id=any(v_exp.party_agent_ids) and guild_id=v_exp.guild_id and status='working';
 end if;
 return jsonb_build_object('replayed',false,'status',v_state.combat_status,
  'enemyHp',v_state.enemy_hp,'enemyMaxHp',v_state.enemy_max_hp,
  'partyHp',v_state.party_hp,'partyMaxHp',v_state.party_max_hp,
  'turn',v_state.turn_no,'playerDamage',v_attack,'enemyDamage',v_enemy_attack,
  'rewardResourceCode',case when v_state.combat_status='victory' then v_resource else null end,
  'rewardQuantity',case when v_state.combat_status='victory' then v_reward else 0 end);
end;
$fn$;
revoke all on function game.play_dungeon_combat_turn(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function game.play_dungeon_combat_turn(uuid,uuid,text) to service_role;
commit;
