-- Registro de consultas ao agente ambiental.
--
-- Serve só para o limite por hora da Edge Function. A pergunta e a resposta
-- não são guardadas: o app é usado por crianças, e o que não é guardado não
-- vaza nem precisa ser protegido.
--
-- O app entra por FIREBASE AUTH, não por Supabase Auth (ver
-- flutterflow/authentication.yaml). O Supabase aqui é banco, não login. Por
-- isso:
--   * user_id é TEXT, não uuid: o UID do Firebase tem 28 caracteres e não é
--     um UUID; declarar uuid faria todo insert estourar.
--   * não há referência a auth.users: usuário do Firebase não tem linha lá.
--   * as políticas comparam auth.jwt()->>'sub', não auth.uid(), que tenta
--     converter o sub para uuid e falha.
-- Isso exige a integração Third-Party Auth com o Firebase ligada no projeto;
-- ver docs/AGENTE-AMBIENTAL.md.

create table if not exists public.agente_consultas (
  id         bigint generated always as identity primary key,
  -- Preenchido pelo próprio banco a partir do token verificado. A Edge
  -- Function não envia este campo e portanto não tem como forjá-lo.
  user_id    text not null default (auth.jwt() ->> 'sub'),
  criado_em  timestamptz not null default now()
);

-- A contagem filtra por usuário e janela de tempo; este índice é exatamente
-- essa consulta.
create index if not exists agente_consultas_user_tempo
  on public.agente_consultas (user_id, criado_em desc);

alter table public.agente_consultas enable row level security;

-- Cada pessoa só enxerga e só grava as próprias consultas. A Edge Function
-- usa o token do usuário, então ela passa por esta mesma regra: não há
-- caminho em que alguém conte ou crie consulta de outro.
drop policy if exists "cada um vê as suas" on public.agente_consultas;
create policy "cada um vê as suas"
  on public.agente_consultas for select
  to authenticated
  using ((select auth.jwt() ->> 'sub') = user_id);

drop policy if exists "cada um registra as suas" on public.agente_consultas;
create policy "cada um registra as suas"
  on public.agente_consultas for insert
  to authenticated
  with check ((select auth.jwt() ->> 'sub') = user_id);

-- Sem política de update ou delete: o histórico não deve ser editável pelo
-- cliente, senão o limite por hora seria contornável apagando as linhas.

-- O Firebase assina os tokens de TODOS os projetos com a mesma chave. Na
-- plataforma hospedada o Supabase já recusa projeto não registrado, mas esta
-- política restritiva fecha a porta também se o projeto for auto-hospedado
-- um dia. Restritiva não concede nada: só limita o que as de cima concedem.
drop policy if exists "só deste projeto Firebase" on public.agente_consultas;
create policy "só deste projeto Firebase"
  on public.agente_consultas
  as restrictive
  to authenticated
  using (
    (auth.jwt() ->> 'iss') = 'https://securetoken.google.com/eco-aventura1-sk7xce'
    and (auth.jwt() ->> 'aud') = 'eco-aventura1-sk7xce'
  );

-- Quem é o usuário do token, segundo o banco. A Edge Function usa isto para
-- saber se há alguém autenticado: ela não decodifica o JWT por conta própria,
-- porque um token só é confiável depois de verificado, e quem verifica é o
-- Supabase.
create or replace function public.usuario_atual()
  returns text
  language sql
  stable
  security invoker
  set search_path = ''
  return (auth.jwt() ->> 'sub');

grant execute on function public.usuario_atual() to authenticated;

comment on table public.agente_consultas is
  'Consultas ao agente ambiental, só para limite de uso. user_id é UID do Firebase. Pode apagar linhas com mais de 1 dia.';
