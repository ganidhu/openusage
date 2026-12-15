-- TokenCentral sync backend. All access goes through the tokencentral-sync edge function with the
-- service role; anon and authenticated roles get nothing.

create table if not exists public.devices (
  user_id text not null,
  device_id text not null,
  name text,
  platform text,
  app_version text,
  last_seen_at timestamptz not null default now(),
  primary key (user_id, device_id)
);

create table if not exists public.accounts (
  user_id text not null,
  account_key text not null,
  device_id text not null,
  provider_kind text not null,
  display_name text not null,
  plan text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, account_key)
);

create index if not exists accounts_user_id_idx on public.accounts (user_id);

create table if not exists public.snapshots (
  user_id text not null,
  account_key text not null,
  lines jsonb not null,
  refreshed_at timestamptz not null,
  updated_at timestamptz not null default now(),
  primary key (user_id, account_key),
  foreign key (user_id, account_key) references public.accounts (user_id, account_key) on delete cascade
);

create table if not exists public.usage_days (
  user_id text not null,
  account_key text not null,
  day date not null,
  totals jsonb not null,
  by_model jsonb,
  primary key (user_id, account_key, day),
  foreign key (user_id, account_key) references public.accounts (user_id, account_key) on delete cascade
);

create index if not exists usage_days_user_day_idx on public.usage_days (user_id, day);

alter table public.devices enable row level security;
alter table public.accounts enable row level security;
alter table public.snapshots enable row level security;
alter table public.usage_days enable row level security;

alter table public.devices force row level security;
alter table public.accounts force row level security;
alter table public.snapshots force row level security;
alter table public.usage_days force row level security;

revoke all on table public.devices from public, anon, authenticated;
revoke all on table public.accounts from public, anon, authenticated;
revoke all on table public.snapshots from public, anon, authenticated;
revoke all on table public.usage_days from public, anon, authenticated;

grant all on table public.devices to service_role;
grant all on table public.accounts to service_role;
grant all on table public.snapshots to service_role;
grant all on table public.usage_days to service_role;
