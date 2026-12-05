/// SQL skript pro vlastní Supabase projekt (kopie supabase/setup.sql).
const cloudSetupSql = r'''
-- Musicore: tabulky pro synchronizaci knihovny a playlistů.
-- Spusť jednou v Supabase: SQL Editor -> New query -> vlož -> Run.
-- Každý uživatel vidí jen svoje řádky (Row Level Security).

create table if not exists public.library_tracks (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  track_key text not null,
  source_id text,
  title text not null,
  artist text not null,
  album text,
  genre text,
  duration_ms integer,
  deleted boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (user_id, track_key)
);
alter table public.library_tracks enable row level security;
drop policy if exists "own tracks select" on public.library_tracks;
drop policy if exists "own tracks insert" on public.library_tracks;
drop policy if exists "own tracks update" on public.library_tracks;
drop policy if exists "own tracks delete" on public.library_tracks;
create policy "own tracks select" on public.library_tracks
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "own tracks insert" on public.library_tracks
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "own tracks update" on public.library_tracks
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "own tracks delete" on public.library_tracks
  for delete to authenticated using ((select auth.uid()) = user_id);
create index if not exists library_tracks_user_updated on public.library_tracks (user_id, updated_at);
revoke all on public.library_tracks from anon;

create table if not exists public.playlists (
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  id text not null,
  name text not null,
  auto_name boolean not null default false,
  items jsonb not null default '[]'::jsonb,
  deleted boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (user_id, id)
);
alter table public.playlists enable row level security;
drop policy if exists "own playlists select" on public.playlists;
drop policy if exists "own playlists insert" on public.playlists;
drop policy if exists "own playlists update" on public.playlists;
drop policy if exists "own playlists delete" on public.playlists;
create policy "own playlists select" on public.playlists
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "own playlists insert" on public.playlists
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "own playlists update" on public.playlists
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "own playlists delete" on public.playlists
  for delete to authenticated using ((select auth.uid()) = user_id);
revoke all on public.playlists from anon;
''';

/// Převede zadání na adresu projektu: přijme celou URL i jen ID projektu.
String? normalizeSupabaseUrl(String input) {
  var s = input.trim();
  if (s.isEmpty) return null;
  if (!s.contains('.') && !s.contains('/') && !s.contains(':')) {
    s = 'https://$s.supabase.co';
  }
  if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'https://$s';
  final u = Uri.tryParse(s);
  if (u == null || u.host.isEmpty) return null;
  return '${u.scheme}://${u.host}${u.hasPort ? ':${u.port}' : ''}';
}
