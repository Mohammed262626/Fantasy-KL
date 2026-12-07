-- Public bridge views for the push tables.
--
-- Edge functions reach the database through PostgREST, which only exposes the
-- `public` schema (see config.toml). push-send was querying `app.*` directly and
-- silently getting nothing back, so results/deadline/broadcast never sent.
-- These thin security_invoker views mirror the tables into the REST surface;
-- RLS on the underlying app tables still applies to non-service callers.

create or replace view public.device_tokens
  with (security_invoker = true) as select * from app.device_tokens;

create or replace view public.push_marks
  with (security_invoker = true) as select * from app.push_marks;

grant select, insert, update, delete on public.device_tokens to service_role;
grant select, insert, update, delete on public.push_marks to service_role;
grant select, insert, update, delete on public.device_tokens to authenticated;
