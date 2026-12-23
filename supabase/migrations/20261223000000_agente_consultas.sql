-- Registro de consultas ao agente ambiental.
--
-- Serve só para o limite por hora da Edge Function. A pergunta e a resposta
-- não são guardadas: o app é usado por crianças, e o que não é guardado não
-- vaza nem precisa ser protegido.

create table if not exists public.agente_consultas (
  id         bigint generated always as identity primary key,
  user_id    uuid not null references auth.users (id) on delete cascade,
  criado_em  timestamptz not null default now()
);

-- A contagem filtra por usuário e janela de tempo; este índice é exatamente
-- essa consulta.
create index if not exists agente_consultas_user_tempo
  on public.agente_consultas (user_id, criado_em desc);

alter table public.agente_consultas enable row level security;

-- Cada pessoa só enxerga as próprias consultas. A Edge Function usa o token
-- do usuário, então ela passa por esta mesma regra — não há caminho em que
-- um usuário conte as consultas de outro.
create policy "cada um vê as suas"
  on public.agente_consultas for select
  using (auth.uid() = user_id);

create policy "cada um registra as suas"
  on public.agente_consultas for insert
  with check (auth.uid() = user_id);

-- Sem política de update ou delete: o histórico não deve ser editável pelo
-- cliente, senão o limite por hora seria contornável apagando as linhas.

-- Limpeza: o limite olha uma hora para trás, então nada com mais de um dia
-- tem utilidade. Rode periodicamente (pg_cron ou manualmente).
comment on table public.agente_consultas is
  'Consultas ao agente ambiental, só para limite de uso. Pode apagar linhas com mais de 1 dia.';
