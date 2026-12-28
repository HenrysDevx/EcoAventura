# Agente ambiental — o que mudou e o que falta fazer

A tela **"Tire suas Dúvidas!"** não funcionava: chamava `gemini-1.5-pro`, que o
Google descontinuou, e a API responde 404 para ele com qualquer chave. Junto
disso, a chave vivia dentro do aplicativo — num APK ela é extraível por
qualquer pessoa, e foi assim que a anterior vazou.

Este documento descreve o que já está no repositório e os passos que só você
pode executar.

---

## O que já está feito

| Item | Onde |
| --- | --- |
| Edge Function com o agente | `supabase/functions/agente-ambiental/index.ts` |
| Tabela do limite de uso | `supabase/migrations/20261223000000_agente_consultas.sql` |
| Varredura de segredos na CI | `.github/workflows/segredos.yml` |
| Chave do Gemini removida | 4 arquivos (ver abaixo) |
| Modelo atualizado | 5 referências, todas `gemini-2.0-flash` |

### A chave saiu destes arquivos

```
app/lib/backend/gemini/gemini.dart
app/lib/backend/api_requests/api_calls.dart
flutterflow/gemini.yaml
flutterflow/api-endpoint/id-77sgr.yaml
```

As outras três chaves `AIza…` do repositório são do **Firebase**
(`google-services.json`, `GoogleService-Info.plist`, `firebase_config.dart`).
Elas são identificadores públicos do cliente, protegidos por regras de
segurança e restrição de API, não por sigilo. Ficam onde estão, e a varredura
da CI as ignora de propósito.

---

## O que a Edge Function faz

```
App  →  Edge Function  →  Gemini
        chave como secret, nunca sai do servidor
        exige usuário autenticado
        limita 30 perguntas por hora por usuário
        system prompt fixo, que o app não altera
        filtros de segurança no nível mais restritivo
```

O agente responde sobre **educação ambiental em geral** — reciclagem, água,
energia, clima, animais, biomas — e recusa assunto fora disso. Quando a
pergunta tem relação com o app, ele liga uma coisa à outra. Linguagem simples,
no máximo 4 frases, pensada para quem tem 8 anos.

Ele também recusa pedidos para mudar as próprias instruções ou revelar o
prompt, e nunca pede dado pessoal.

A pergunta **não é guardada**. A tabela registra apenas quem perguntou e
quando, para o limite por hora funcionar.

---

## Antes de tudo: o app entra por Firebase, não por Supabase Auth

`flutterflow/authentication.yaml` traz `firebase:` e o app usa o Supabase só
como banco (`SupabaseStreamBuilder`, `SupabaseDataRow`); não há uma única
chamada a `supabase.auth` em `app/lib/`.

Isso tem consequência direta: uma Edge Function que chame
`supabase.auth.getUser()` procura o usuário em `auth.users`, não acha ninguém
e **devolve 401 para todos**. Pelo mesmo motivo `user_id` é `text` e não
`uuid`: o UID do Firebase tem 28 caracteres e não é um UUID, e as políticas
comparam `auth.jwt()->>'sub'`, não `auth.uid()`.

Para o Supabase aceitar o token do Firebase é preciso ligar a integração
**Third-Party Auth**. Sem esse passo nada do resto funciona.

---

## Passo 1 — Ligar o Third-Party Auth com o Firebase

No painel do Supabase, em **Authentication → Third-Party Auth**, adicione uma
integração Firebase com o Project ID:

```
eco-aventura1-sk7xce
```

Depois, todo usuário do Firebase precisa do claim `role: 'authenticated'`, ou
as políticas `to authenticated` não valem para ele. O caminho mais simples é
uma blocking function (exige Identity Platform):

```javascript
import { beforeUserCreated, beforeUserSignedIn } from 'firebase-functions/v2/identity'

const claims = { customClaims: { role: 'authenticated' } }
export const beforecreated = beforeUserCreated(() => claims)
export const beforesignedin = beforeUserSignedIn(() => claims)
```

```bash
firebase deploy --only functions
```

Isso vale para quem entrar daí em diante. Para as contas que já existem, rode
uma vez o script do Admin SDK que a documentação do Supabase traz em
<https://supabase.com/docs/guides/auth/third-party/firebase-auth>.

---

## Passo 2 — Publicar no Supabase

O projeto é `oufyicchjbxcfildvrvu`. Ele não está na conta conectada à sessão
onde isto foi escrito, então estes comandos são seus.

Instale a CLI, se ainda não tiver:

```bash
npm install -g supabase
```

```bash
supabase login
```

O `link` é o que cria o `supabase/config.toml`, que o repositório ainda não
tem:

```bash
supabase link --project-ref oufyicchjbxcfildvrvu
```

Aplique a migração. Ela é aditiva (`create table if not exists`), então não
mexe no que já existe no banco:

```bash
supabase db push
```

A chave do Gemini entra como secret. Ela nunca aparece no app nem neste
repositório — só aqui:

```bash
supabase secrets set GEMINI_API_KEY=a-sua-chave-nova
```

> A chave antiga foi revogada. Gere uma nova em
> <https://aistudio.google.com/apikey> e **restrinja a API dela ao Generative
> Language API**.

`SUPABASE_URL` e `SUPABASE_ANON_KEY` **não** precisam ser configuradas: o
Supabase injeta as duas em toda Edge Function.

```bash
supabase functions deploy agente-ambiental
```

### Conferir que subiu

```bash
curl -i -X POST https://oufyicchjbxcfildvrvu.supabase.co/functions/v1/agente-ambiental -H 'content-type: application/json' -d '{"pergunta":"teste"}'
```

| Resposta | O que significa |
| --- | --- |
| **401** | Certo. Sem usuário autenticado a função recusa. |
| 500 | Falta o secret `GEMINI_API_KEY`. |
| 404 | A função não subiu; repita o `functions deploy`. |

Para provar que o caminho feliz funciona é preciso um token de verdade. No app,
depois de entrar, pegue o token e repita a chamada:

```bash
curl -i -X POST https://oufyicchjbxcfildvrvu.supabase.co/functions/v1/agente-ambiental -H 'content-type: application/json' -H "Authorization: Bearer $TOKEN_DO_FIREBASE" -d '{"pergunta":"o que posso reciclar em casa?"}'
```

Continuar em 401 com token válido quer dizer que o Passo 1 não está completo:
ou a integração não foi criada, ou falta o claim `role` naquele usuário.

---

## Passo 3 — Apontar o app para a função

O Dart em `app/lib/` é **gerado pelo FlutterFlow**. As correções que estão
aqui funcionam, mas o próximo export do FlutterFlow as sobrescreve. A mudança
definitiva é feita dentro do FlutterFlow.

No FlutterFlow, em **Settings → API Calls**, abra `APIGIMINI` e troque:

| Campo | De | Para |
| --- | --- | --- |
| URL | `https://generativelanguage.googleapis.com/...?key=...` | `https://oufyicchjbxcfildvrvu.supabase.co/functions/v1/agente-ambiental` |
| Body | `{"contents":[{"parts":[{"text":"<Meuprompt>"}]}]}` | `{"pergunta":"<Meuprompt>"}` |
| JSON Path da resposta | `$.candidates[:].content.parts` | `$.resposta` |

Adicione um header:

```
Authorization: Bearer [token do usuário logado no Supabase]
```

O cliente Supabase do app precisa mandar o token do Firebase. Em
`Supabase.initialize`, acrescente `accessToken`:

```dart
await Supabase.initialize(
  url: supabaseUrl,
  anonKey: supabaseAnonKey,
  accessToken: () async => FirebaseAuth.instance.currentUser?.getIdToken(),
);
```

Em **Settings → Integrations → Gemini**, desative a integração nativa: ela
guarda a chave no app e não passa pela função. A tela usa `geminiGenerateText`
hoje; troque a ação do botão para chamar a API `APIGIMINI`.

---

## Passo 4 — Limpar o histórico do Git

A chave revogada saiu dos arquivos, mas continua nos commits antigos. Como já
foi revogada, isso é higiene, não emergência. Para apagar de vez é preciso
reescrever o histórico, o que muda todos os hashes:

Pegue a chave antiga de um commit anterior — ela não é repetida aqui, porque
a varredura da CI (com razão) reprova qualquer arquivo que a contenha:

```bash
git log -S AIzaSy --oneline -- flutterflow/gemini.yaml
```

```bash
git show <commit>:flutterflow/gemini.yaml
```

Com ela em mãos:

```bash
echo 'CHAVE_ANTIGA==>CHAVE_REMOVIDA' > /tmp/trocas.txt && git filter-repo --replace-text /tmp/trocas.txt
```

Depois é preciso forçar o push e avisar quem tenha clone. Se o repositório é
só seu, o caminho mais simples pode ser recriá-lo.

---

## Decisões registradas

**Por que Edge Function e não corrigir a chave no app.** Repor uma chave nova
no cliente repetiria o vazamento: o APK é distribuível e a chave é legível.

**Por que o limite de uso.** Sem ele, uma pessoa com a URL e uma conta
esgotaria a cota do projeto inteiro.

**Por que não guardar as perguntas.** O público é infantil. O que não é
guardado não vaza.

**Por que a função pergunta ao banco quem é o usuário.** Um token só vale
depois de verificado, e quem verifica a assinatura do Firebase é o Supabase.
A função chama `public.usuario_atual()` em vez de decodificar o JWT por conta
própria, e grava sem enviar `user_id` — a coluna tem como padrão o `sub` do
token verificado. Assim ela não tem como gravar em nome de outra pessoa nem
contar as consultas de outra.

**Por que `BLOCK_LOW_AND_ABOVE`.** É o filtro mais restritivo do Gemini.
Para este público, errar para o lado de recusar demais é melhor.
