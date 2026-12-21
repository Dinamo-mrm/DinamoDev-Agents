-- Dungeon combat v1: deterministic, server-authoritative turn resolution.
begin;
alter table game.dungeon_encounters add column if not exists hp integer not null default 100 check (hp between 0 and 10000);
alter table game.dungeon_encounters add column if not exists attack_power integer not null default 10 check (attack_power between 1 and 1000);
alter table game.dungeon_encounters add column if not exists defense integer not null default 2 check (defense between 0 and 1000);
alter table game.dungeon_encounters add column if not exists defeated_at timestamptz;
create table if not exists game.dungeon_combat_state (
 expedition_id uuid primary key references game.dungeon_expeditions(id) on delete restrict,
 turn_no integer not null default 0 check (turn_no >= 0),
 party_hp integer not null default 100 check (party_hp between 0 and 10000),
 enemy_hp integer not null default 100 check (enemy_hp between 0 and 10000),
 status text not null default 'active' check (status in ('active','won','lost')),
 last_action text, updated_at timestamptz not null default now()
);
create table if not exists game.dungeon_combat_events (
 id uuid primary key default gen_random_uuid(),
 expedition_id uuid not null references game.dungeon_expeditions(id) on delete restrict,
 turn_no integer not null, actor text not null check (actor in ('party','guardian','system')),
 action text not null, damage integer not null default 0 check (damage >= 0),
 party_hp_after integer not null, enemy_hp_after integer not null, created_at timestamptz not null default now(),
 unique(expedition_id,turn_no,actor)
);
alter table game.dungeon_combat_state enable row level security;
alter table game.dungeon_combat_events enable row level security;
revoke all on game.dungeon_combat_state,game.dungeon_combat_events from public,anon,authenticated;
create or replace function game.play_dungeon_combat_turn(p_user_id uuid,p_expedition_id uuid,p_action text)
returns jsonb language plpgsql security definer set search_path='' as $fn$
declare v_exp game.dungeon_expeditions%rowtype; v_state game.dungeon_combat_state%rowtype;
 v_guild_owner uuid; v_party_power integer; v_party_damage integer; v_enemy_damage integer;
 v_party_hp integer; v_enemy_hp integer; v_turn integer; v_status text;
begin
 if p_action not in ('attack','defend','skill') then raise exception using errcode='22023',message='invalid_combat_action'; end if;
 select * into v_exp from game.dungeon_expeditions where id=p_expedition_id for update;
 if not found then raise exception using errcode='P0002',message='expedition_not_found'; end if;
 select owner_id into v_guild_owner from game.guilds where id=v_exp.guild_id;
 if v_guild_owner is distinct from p_user_id then raise exception using errcode='P0001',message='guild_not_owned'; end if;
 if v_exp.status<>'active' then raise exception using errcode='P0001',message='expedition_not_active'; end if;
 insert into game.dungeon_combat_state(expedition_id,party_hp,enemy_hp)
 values(p_expedition_id,100,coalesce((select threat_score*3 from game.dungeon_encounters where expedition_id=p_expedition_id order by encounter_no limit 1),100))
 on conflict(expedition_id) do nothing;
 select * into v_state from game.dungeon_combat_state where expedition_id=p_expedition_id for update;
 if v_state.status<>'active' then return jsonb_build_object('status',v_state.status,'turn',v_state.turn_no,'partyHp',v_state.party_hp,'enemyHp',v_state.enemy_hp); end if;
 select coalesce(sum(case rank when 'E' then 8 when 'D' then 12 when 'C' then 16 when 'B' then 20 when 'A' then 25 else 30 end),8)
 into v_party_power from game.agent_units where guild_id=v_exp.guild_id and id=any(v_exp.party_agent_ids);
 v_turn:=v_state.turn_no+1;
 v_party_damage:=greatest(1,v_party_power+case p_action when 'skill' then 12 when 'defend' then -4 else 0 end);
 v_enemy_damage:=greatest(1,10+v_exp.dungeon_rank::text collate "C" is null::integer);
 v_enemy_damage:=10+(case v_exp.dungeon_rank when 'E' then 0 when 'D' then 2 when 'C' then 4 when 'B' then 6 when 'A' then 8 else 12 end);
 v_enemy_hp:=greatest(0,v_state.enemy_hp-v_party_damage);
 v_party_hp:=greatest(0,v_state.party_hp-case when p_action='defend' then greatest(1,v_enemy_damage/2) else v_enemy_damage end);
 v_status:=case when v_enemy_hp=0 then 'won' when v_party_hp=0 or v_turn>=12 then 'lost' else 'active' end;
 update game.dungeon_combat_state set turn_no=v_turn,party_hp=v_party_hp,enemy_hp=v_enemy_hp,status=v_status,last_action=p_action,updated_at=now() where expedition_id=p_expedition_id;
 insert into game.dungeon_combat_events(expedition_id,turn_no,actor,action,damage,party_hp_after,enemy_hp_after)
 values(p_expedition_id,v_turn,'party',p_action,v_party_damage,v_party_hp,v_enemy_hp),
 (p_expedition_id,v_turn,'guardian','strike',case when p_action='defend' then greatest(1,v_enemy_damage/2) else v_enemy_damage end,v_party_hp,v_enemy_hp);
 if v_status<>'active' then
  update game.dungeon_expeditions set status=case when v_status='won' then 'succeeded' else 'failed' end,resolved_at=now(),
   reward_resource_code=case when v_status='won' then case when dungeon_rank in ('A','S') then 'crystal' else 'iron' end else null end,
   reward_quantity=case when v_status='won' then (case dungeon_rank when 'E' then 2 when 'D' then 4 when 'C' then 6 when 'B' then 8 when 'A' then 10 else 12 end+cardinality(party_agent_ids)) else 0 end
  where id=p_expedition_id;
  update game.agent_units set status='idle' where guild_id=v_exp.guild_id and id=any(v_exp.party_agent_ids) and status='working';
  if v_status='won' then
   insert into game.inventory(guild_id,resource_code,quantity) select v_exp.guild_id,
    case when v_exp.dungeon_rank in ('A','S') then 'crystal' else 'iron' end,
    (case v_exp.dungeon_rank when 'E' then 2 when 'D' then 4 when 'C' then 6 when 'B' then 8 when 'A' then 10 else 12 end+cardinality(v_exp.party_agent_ids))
   on conflict(guild_id,resource_code) do update set quantity=game.inventory.quantity+excluded.quantity,updated_at=now();
   insert into game.ledger_entries(guild_id,event_type,resource_code,delta,reference_id,idempotency_key,metadata)
   values(v_exp.guild_id,'dungeon_combat_reward',case when v_exp.dungeon_rank in ('A','S') then 'crystal' else 'iron' end,
    (case v_exp.dungeon_rank when 'E' then 2 when 'D' then 4 when 'C' then 6 when 'B' then 8 when 'A' then 10 else 12 end+cardinality(v_exp.party_agent_ids)),
    p_expedition_id,'dungeon-combat-reward:'||p_expedition_id::text,jsonb_build_object('turns',v_turn,'action',p_action));
  end if;
 end if;
 return jsonb_build_object('status',v_status,'turn',v_turn,'partyHp',v_party_hp,'enemyHp',v_enemy_hp,'partyDamage',v_party_damage,'enemyDamage',v_enemy_damage);
end; $fn$;
revoke all on function game.play_dungeon_combat_turn(uuid,uuid,text) from public,anon,authenticated;
grant execute on function game.play_dungeon_combat_turn(uuid,uuid,text) to service_role;
commit;