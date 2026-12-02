-- Give to get (Nate, 2026-12-02). Like Secret Santa: you draw a name and give before your own wish
-- goes in the hat. Run after 0010_draw.sql.
--
--   * Every gift you make unlocks one wish post. Any rail, any amount from the $5 minimum up.
--   * Counts: verified crypto/card money, and card pledges from the moment they're made (a pledge
--     that later expires because the wish didn't fill still counts; that isn't the giver's fault).
--     Doesn't count: unpaid invoices, rejected or declined payments, anything held for review.
--   * Founding members (first 100) post without giving, so the hat isn't empty at launch.
--   * Wishes posted before this migration don't use up a credit.
--   * The 3-open-wishes cap still applies on top.

alter table public.wishes
  add column if not exists used_gift_credit boolean not null default false;

-- Gift credits the user has earned minus the ones spent on posts.
create or replace function public.gift_credits(p_user uuid)
returns int language sql stable security definer set search_path = public as $$
  select (select count(*) from purchases
            where buyer_id = p_user and status in ('verified', 'pledged', 'charging', 'expired'))::int
       - (select count(*) from wishes where user_id = p_user and used_gift_credit)::int;
$$;

create or replace function public.post_wish(
  p_title text,
  p_description text,
  p_price_usd_cents int,
  p_is_anonymous boolean,
  p_btc_address text,
  p_lightning_address text,
  p_accepts_stripe boolean
) returns uuid language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  s app_settings%rowtype;
  founding boolean;
  new_id uuid;
begin
  if uid is null then raise exception 'Sign in first'; end if;
  select * into s from app_settings;
  -- Serialize this user's posts so two tabs can't spend one credit twice.
  select is_founding_member into founding from profiles where user_id = uid for update;
  if p_price_usd_cents < s.min_wish_price_cents then
    raise exception 'Minimum wish price is $%', s.min_wish_price_cents / 100;
  end if;
  if p_price_usd_cents > s.max_wish_price_cents then
    raise exception 'PRICE_CAP: wishes can be up to $% for now', s.max_wish_price_cents / 100;
  end if;
  if (select count(*) from wishes where user_id = uid and status = 'open') >= s.max_open_wishes then
    raise exception 'OPEN_LIMIT: you can have % open wishes at a time', s.max_open_wishes;
  end if;
  if not coalesce(founding, false) and public.gift_credits(uid) <= 0 then
    raise exception 'GIVE_FIRST: draw a name and give to it first, even $%. Each gift unlocks one wish', s.min_contribution_cents / 100;
  end if;

  insert into wishes (user_id, title, description, price_usd_cents, is_anonymous,
                      btc_address, lightning_address, accepts_stripe, status, used_gift_credit)
  values (uid, p_title, nullif(p_description, ''), p_price_usd_cents, p_is_anonymous,
          nullif(p_btc_address, ''), nullif(p_lightning_address, ''),
          coalesce(p_accepts_stripe, false), 'open', not coalesce(founding, false))
  returning id into new_id;
  return new_id;
end $$;

create or replace function public.can_post_wish()
returns boolean language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and (
    coalesce((select is_founding_member from profiles where user_id = auth.uid()), false)
    or public.gift_credits(auth.uid()) > 0);
$$;

revoke execute on function public.gift_credits(uuid) from public, anon, authenticated;
grant execute on function public.can_post_wish() to authenticated;
