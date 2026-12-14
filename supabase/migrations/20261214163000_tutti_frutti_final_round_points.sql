-- Expose the final-round subtotal from the stored per-answer scores.
create or replace function public.get_tutti_frutti_final_result(target_session_id uuid)
returns jsonb language plpgsql stable security definer set search_path = ''
as $$
declare
  v_actor_id uuid;
  v_room_id uuid;
  v_room_code text;
  v_room_status text;
  v_finished_at timestamptz;
  v_round_count integer;
  v_existing_round_count integer;
  v_scored_round_count integer;
  v_min_round_number integer;
  v_max_round_number integer;
  v_totals jsonb;
  v_winner_ids uuid[];
  v_can_return boolean;
begin
  select players.id into v_actor_id
  from public.players as players
  where players.auth_user_id = auth.uid();
  if v_actor_id is null then
    raise exception 'Se necesita una identidad autenticada.' using errcode = 'P0031';
  end if;

  select sessions.room_id, sessions.finished_at, games.round_count,
    rooms.join_code, rooms.status
    into v_room_id, v_finished_at, v_round_count, v_room_code, v_room_status
  from public.room_sessions as sessions
  join public.tutti_frutti_sessions as games on games.id = sessions.id
  join public.rooms as rooms on rooms.id = sessions.room_id
  where sessions.id = target_session_id
    and sessions.game_type = 'tutti_frutti';
  if v_room_id is null or v_finished_at is null or not exists (
    select 1 from public.room_session_participants as roster
    where roster.session_id = target_session_id and roster.player_id = v_actor_id
  ) then
    raise exception 'El resultado final no esta disponible para tu cuenta.' using errcode = 'P0032';
  end if;

  select count(*), count(*) filter (where rounds.scored_at is not null),
    min(rounds.round_number), max(rounds.round_number)
    into v_existing_round_count, v_scored_round_count, v_min_round_number, v_max_round_number
  from public.tutti_frutti_rounds as rounds
  where rounds.session_id = target_session_id;
  if v_existing_round_count <> v_round_count
    or v_scored_round_count <> v_round_count
    or v_min_round_number <> 1
    or v_max_round_number <> v_round_count then
    raise exception 'El resultado final es inconsistente.' using errcode = 'P0056';
  end if;

  with final_round as (
    select rounds.id
    from public.tutti_frutti_rounds as rounds
    where rounds.session_id = target_session_id
      and rounds.round_number = v_round_count
      and rounds.scored_at is not null
  ), expected_answers as (
    select count(*)::integer as category_count
    from public.tutti_frutti_session_categories as categories
    where categories.session_id = target_session_id
  ), last_round_points as (
    select roster.player_id,
      case
        when count(answers.category_position) = expected_answers.category_count
          and count(answers.awarded_points) = expected_answers.category_count
        then sum(answers.awarded_points)::integer
        else null
      end as points
    from public.room_session_participants as roster
    cross join expected_answers
    left join final_round on true
    left join public.tutti_frutti_answers as answers
      on answers.session_id = target_session_id
      and answers.round_id = final_round.id
      and answers.player_id = roster.player_id
    where roster.session_id = target_session_id
    group by roster.player_id, expected_answers.category_count
  ), session_points as (
    select roster.player_id, players.nickname,
      coalesce(sum(answers.awarded_points), 0)::integer as total_points,
      last_round_points.points as last_round_points
    from public.room_session_participants as roster
    join public.players on players.id = roster.player_id
    left join public.tutti_frutti_rounds as rounds
      on rounds.session_id = roster.session_id and rounds.scored_at is not null
    left join public.tutti_frutti_answers as answers
      on answers.session_id = rounds.session_id and answers.round_id = rounds.id
        and answers.player_id = roster.player_id
    join last_round_points on last_round_points.player_id = roster.player_id
    where roster.session_id = target_session_id
    group by roster.player_id, players.nickname, last_round_points.points
  ), ranked as (
    select session_points.*,
      rank() over (order by session_points.total_points desc)::integer as standing
    from session_points
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'playerId', ranked.player_id,
      'nickname', ranked.nickname,
      'totalPoints', ranked.total_points,
      'lastRoundPoints', ranked.last_round_points,
      'rank', ranked.standing
    ) order by ranked.standing, lower(ranked.nickname), ranked.player_id), '[]'::jsonb),
    coalesce(array_agg(ranked.player_id order by lower(ranked.nickname), ranked.player_id)
      filter (where ranked.standing = 1), '{}'::uuid[])
    into v_totals, v_winner_ids
  from ranked;

  v_can_return := v_room_status in ('lobby', 'playing') and exists (
    select 1 from public.room_participants as participants
    where participants.room_id = v_room_id and participants.player_id = v_actor_id
  );

  return jsonb_build_object(
    'roomId', v_room_id,
    'roomCode', case when v_can_return then v_room_code else null end,
    'sessionId', target_session_id,
    'finishedAt', v_finished_at,
    'serverNow', clock_timestamp(),
    'roundCount', v_round_count,
    'totals', v_totals,
    'winnerPlayerIds', to_jsonb(v_winner_ids),
    'isTie', cardinality(v_winner_ids) > 1,
    'canReturnToRoom', v_can_return
  );
end;
$$;

revoke all on function public.get_tutti_frutti_final_result(uuid) from public, anon;
grant execute on function public.get_tutti_frutti_final_result(uuid) to authenticated;
