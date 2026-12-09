-- Diário de Bordo: tabelas e regras de acesso (rode uma vez no SQL Editor do Supabase)

create table if not exists public.gestores (
  user_id uuid primary key references auth.users(id) on delete cascade,
  nome text
);

create table if not exists public.motoristas (
  id text primary key,
  nome text not null,
  empresa text not null default '',
  login text unique,
  uid uuid,
  ordem int not null default 99,
  criado_em timestamptz not null default now()
);

create table if not exists public.segredos (
  motorista_id text primary key references public.motoristas(id) on delete cascade,
  pin text not null
);

create table if not exists public.vinculos (
  uid uuid primary key references auth.users(id) on delete cascade,
  motorista text not null references public.motoristas(id) on delete cascade,
  em timestamptz not null default now()
);

create table if not exists public.eventos (
  id text primary key,
  uid uuid not null references auth.users(id) on delete cascade,
  motorista text not null,
  t text not null,
  em text not null,
  placa text,
  km bigint,
  manual boolean not null default false,
  criado_em text,
  autor uuid
);
create index if not exists eventos_uid_em on public.eventos (uid, em desc);

create table if not exists public.lancamentos (
  id uuid primary key default gen_random_uuid(),
  motorista text not null,
  tipo text not null,
  data date not null,
  criado_em timestamptz not null default now()
);

create table if not exists public.rastreador (
  id text primary key,
  ras_inicio text not null default '',
  ras_fim text not null default ''
);

create table if not exists public.config (
  id text primary key,
  extra int not null default 2,
  regime text not null default '5x2'
);
insert into public.config (id) values ('regras') on conflict (id) do nothing;

-- Quem é gestor (função segura, evita laço nas regras)
create or replace function public.is_gestor() returns boolean
language sql security definer set search_path = public stable as $$
  select exists (select 1 from public.gestores where user_id = auth.uid())
$$;

alter table public.gestores    enable row level security;
alter table public.motoristas  enable row level security;
alter table public.segredos    enable row level security;
alter table public.vinculos    enable row level security;
alter table public.eventos     enable row level security;
alter table public.lancamentos enable row level security;
alter table public.rastreador  enable row level security;
alter table public.config      enable row level security;

drop policy if exists gestores_ler on public.gestores;
create policy gestores_ler on public.gestores for select to authenticated
  using (user_id = auth.uid());

drop policy if exists motoristas_ler on public.motoristas;
create policy motoristas_ler on public.motoristas for select to authenticated
  using (public.is_gestor() or id = (select v.motorista from public.vinculos v where v.uid = auth.uid()));
drop policy if exists motoristas_gestor on public.motoristas;
create policy motoristas_gestor on public.motoristas for all to authenticated
  using (public.is_gestor()) with check (public.is_gestor());

drop policy if exists segredos_gestor on public.segredos;
create policy segredos_gestor on public.segredos for all to authenticated
  using (public.is_gestor()) with check (public.is_gestor());

drop policy if exists vinculos_ler on public.vinculos;
create policy vinculos_ler on public.vinculos for select to authenticated
  using (public.is_gestor() or uid = auth.uid());
drop policy if exists vinculos_gestor on public.vinculos;
create policy vinculos_gestor on public.vinculos for all to authenticated
  using (public.is_gestor()) with check (public.is_gestor());

drop policy if exists eventos_ler on public.eventos;
create policy eventos_ler on public.eventos for select to authenticated
  using (public.is_gestor() or uid = auth.uid());
drop policy if exists eventos_inserir on public.eventos;
create policy eventos_inserir on public.eventos for insert to authenticated
  with check (public.is_gestor() or (uid = auth.uid() and autor = auth.uid()
    and exists (select 1 from public.vinculos v where v.uid = auth.uid())));
drop policy if exists eventos_atualizar on public.eventos;
create policy eventos_atualizar on public.eventos for update to authenticated
  using (public.is_gestor() or uid = auth.uid())
  with check (public.is_gestor() or (uid = auth.uid() and autor = auth.uid()));
drop policy if exists eventos_apagar on public.eventos;
create policy eventos_apagar on public.eventos for delete to authenticated
  using (public.is_gestor() or uid = auth.uid());

drop policy if exists lancamentos_gestor on public.lancamentos;
create policy lancamentos_gestor on public.lancamentos for all to authenticated
  using (public.is_gestor()) with check (public.is_gestor());

drop policy if exists rastreador_gestor on public.rastreador;
create policy rastreador_gestor on public.rastreador for all to authenticated
  using (public.is_gestor()) with check (public.is_gestor());

drop policy if exists config_ler on public.config;
create policy config_ler on public.config for select to authenticated using (true);
drop policy if exists config_gestor on public.config;
create policy config_gestor on public.config for all to authenticated
  using (public.is_gestor()) with check (public.is_gestor());

-- Gestão ao vivo (tempo real nos registros de jornada)
do $$ begin
  alter publication supabase_realtime add table public.eventos;
exception when duplicate_object then null; end $$;
