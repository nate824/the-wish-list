-- Draw a name (Nate, 2026-12-02). Givers no longer browse: each giver is dealt one random wish,
-- like pulling a name out of a hat.
--
--   * One active draw per giver. It sticks for draw_hours (24h) so refreshing doesn't reshuffle.
--   * redraws_per_draw (1) lets a giver put a name back once. The expiry is NOT reset on a redraw.
--   * Never deals your own wish, or one you've already given to, or one that's fully covered.
--   * Once you give to your drawn wish (or it fills), your next visit deals a fresh name.
--   * Fairness: weighted random. Weight grows with days waiting, shrinks as the wish fills, and
--     gets a small, capped boost from the wisher's giving score. Every open wish has a chance.
--   * Direct links to a wish still work, so wishers can share their own wish.

alter table public.app_settings
  add column if not exists draw_hours int not null default 24,
  add column if not exists redraws_per_draw int not null default 1;

create table if not exists public.draws (
  user_id uuid primary key references auth.users on delete cascade,
  wish_id uuid references public.wishes on delete set null,
  drawn_at timestamptz not null default now(),
  expires_at timestamptz not null,
  redraws_left int not null default 0
);

alter table public.draws enable row level security;
create policy "own draw read" on public.draws for select using (user_id = auth.uid());

-- Money a giver has actually put toward a wish (or is holding a live pledge on).
create or replace function public.has_given_to(p_user uuid, p_wish uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from purchases
    where buyer_id = p_user and wish_id = p_wish
      and status in ('verified', 'review', 'pledged', 'charging'));
$$;

-- Picks one wish for p_user, skipping p_skip. Null when the hat is empty.
-- Weighted random sampling: order by -ln(u) / weight, take the first.
create or replace function public.pick_wish(p_user uuid, p_skip uuid)
returns uuid language sql volatile security definer set search_path = public as $$
  select w.id
  from wishes w join profiles p on p.user_id = w.user_id
  where w.status = 'open'
    and w.user_id <> p_user
    and w.id is distinct from p_skip
    and w.collected_usd_cents + w.pledged_usd_cents < w.price_usd_cents
    and not public.has_given_to(p_user, w.id)
  order by -ln(greatest(random(), 1e-12)) / (
      (1 + extract(epoch from now() - w.created_at) / 86400.0)                                  -- days waiting
    * (1 - 0.5 * (w.collected_usd_cents + w.pledged_usd_cents)::numeric / w.price_usd_cents)    -- less funded first
    * (1 + 0.1 * least(coalesce(p.giving_score, 0), 10))                                        -- givers get up to 2x
  )
  limit 1;
$$;

-- Returns the caller's current draw, dealing a new one when needed.
-- p_redraw = true puts the current name back and deals another (uses a redraw).
create or replace function public.draw_wish(p_redraw boolean default false)
returns json language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  s app_settings%rowtype;
  d draws%rowtype;
  w wishes%rowtype;
  still_good boolean := false;
  new_wish uuid;
begin
  if uid is null then raise exception 'Sign in first'; end if;
  select * into s from app_settings;

  perform public.expire_stale_pledges();

  select * into d from draws where user_id = uid for update;
  if found and d.wish_id is not null and d.expires_at > now() then
    select * into w from wishes where id = d.wish_id;
    still_good := found and w.status = 'open'
      and w.collected_usd_cents + w.pledged_usd_cents < w.price_usd_cents
      and not public.has_given_to(uid, w.id);
  end if;

  if p_redraw then
    if not still_good then
      -- Nothing to put back; just deal a fresh draw below.
      null;
    elsif d.redraws_left <= 0 then
      raise exception 'NO_REDRAWS: you''ve used your redraw. Give to this wish, or wait until %', d.expires_at;
    else
      new_wish := public.pick_wish(uid, d.wish_id);
      if new_wish is null then
        raise exception 'EMPTY: there''s no other wish in the hat right now';
      end if;
      update draws set wish_id = new_wish, drawn_at = now(), redraws_left = d.redraws_left - 1
        where user_id = uid returning * into d;
      return json_build_object('wish_id', d.wish_id, 'expires_at', d.expires_at, 'redraws_left', d.redraws_left);
    end if;
  end if;

  if still_good then
    return json_build_object('wish_id', d.wish_id, 'expires_at', d.expires_at, 'redraws_left', d.redraws_left);
  end if;

  -- Fresh draw: first time, expired, given to, or the wish filled.
  new_wish := public.pick_wish(uid, null);
  if new_wish is null then
    delete from draws where user_id = uid;
    return json_build_object('wish_id', null, 'expires_at', null, 'redraws_left', 0);
  end if;
  insert into draws (user_id, wish_id, drawn_at, expires_at, redraws_left)
    values (uid, new_wish, now(), now() + make_interval(hours => s.draw_hours), s.redraws_per_draw)
    on conflict (user_id) do update
      set wish_id = excluded.wish_id, drawn_at = excluded.drawn_at,
          expires_at = excluded.expires_at, redraws_left = excluded.redraws_left
    returning * into d;
  return json_build_object('wish_id', d.wish_id, 'expires_at', d.expires_at, 'redraws_left', d.redraws_left);
end $$;

revoke execute on function public.has_given_to(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.pick_wish(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.draw_wish(boolean) from public, anon;
grant execute on function public.draw_wish(boolean) to authenticated;
