-- Mi nevera: base de datos en Supabase
set client_min_messages = warning; -- oculta avisos sin importancia al ejecutarlo
-- Pega todo este archivo en Supabase → SQL Editor → New query → Run.
-- Se puede ejecutar más de una vez sin romper nada.
--
-- Cada cuenta solo puede ver y cambiar sus propias filas (Row Level Security).
-- Cada fila guarda el registro completo de la web en «datos» (JSON) y, para
-- poder leerlo cómodamente en el Table Editor, el nombre y la fecha aparte.

-- ---------- tablas ----------
create table if not exists public.alimentos (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null,
  datos jsonb not null,
  nombre text generated always as (datos->>'name') stored,
  caduca text generated always as (datos->>'date') stored,
  lugar text generated always as (coalesce(datos->>'place', 'nevera')) stored,
  actualizado timestamptz not null default now(),
  primary key (user_id, id)
);

create table if not exists public.historial (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null,
  datos jsonb not null,
  nombre text generated always as (datos->>'name') stored,
  motivo text generated always as (datos->>'why') stored,
  actualizado timestamptz not null default now(),
  primary key (user_id, id)
);

create table if not exists public.compra (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null,
  datos jsonb not null,
  nombre text generated always as (datos->>'name') stored,
  actualizado timestamptz not null default now(),
  primary key (user_id, id)
);

-- datos de cada código de barras (los de Open Food Facts y los que pones a mano)
create table if not exists public.productos (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null, -- el código de barras
  datos jsonb not null,
  nombre text generated always as (datos->>'name') stored,
  actualizado timestamptz not null default now(),
  primary key (user_id, id)
);

-- ajustes y duraciones aprendidas (filas «ajustes» y «duraciones»)
create table if not exists public.ajustes (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  id text not null,
  datos jsonb not null,
  actualizado timestamptz not null default now(),
  primary key (user_id, id)
);

-- ---------- fecha de última modificación automática ----------
create or replace function public.tocar_actualizado() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.actualizado := now();
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['alimentos','historial','compra','productos','ajustes'] loop
    execute format('drop trigger if exists tocar_actualizado on public.%I', t);
    execute format('create trigger tocar_actualizado before update on public.%I for each row execute function public.tocar_actualizado()', t);
  end loop;
end $$;

-- ---------- seguridad: cada cuenta solo ve lo suyo ----------
do $$
declare t text;
begin
  foreach t in array array['alimentos','historial','compra','productos','ajustes'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "solo lo mio" on public.%I', t);
    execute format('create policy "solo lo mio" on public.%I for all to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id)', t);
    execute format('revoke all on public.%I from anon', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end $$;

-- ---------- fotos: carpeta privada por cuenta (fotos/<id de la cuenta>/<foto>.jpg) ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('fotos', 'fotos', false, 1048576, array['image/jpeg'])
on conflict (id) do update set public = false, file_size_limit = 1048576, allowed_mime_types = array['image/jpeg'];

drop policy if exists "fotos: ver las mias" on storage.objects;
drop policy if exists "fotos: subir las mias" on storage.objects;
drop policy if exists "fotos: cambiar las mias" on storage.objects;
drop policy if exists "fotos: borrar las mias" on storage.objects;

create policy "fotos: ver las mias" on storage.objects for select to authenticated
  using (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "fotos: subir las mias" on storage.objects for insert to authenticated
  with check (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "fotos: cambiar las mias" on storage.objects for update to authenticated
  using (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "fotos: borrar las mias" on storage.objects for delete to authenticated
  using (bucket_id = 'fotos' and (storage.foldername(name))[1] = (select auth.uid())::text);
