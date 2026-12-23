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

## Passo 1 — Publicar no Supabase

O projeto é `oufyicchjbxcfildvrvu`. Ele não está na conta conectada à sessão
onde isto foi escrito, então estes comandos são seus.

```bash
supabase link --project-ref oufyicchjbxcfildvrvu
```

```bash
supabase db push
```

```bash
supabase secrets set GEMINI_API_KEY=a-sua-chave-nova
```

```bash
supabase functions deploy agente-ambiental
```

> A chave antiga foi revogada. Gere uma nova em
> <https://aistudio.google.com/apikey> e **restrinja a API dela ao Generative
> Language API**. Nunca a coloque no app nem neste repositório — ela vai só
> no `secrets set` acima.

Confira que subiu:

```bash
curl -i -X POST https://oufyicchjbxcfildvrvu.supabase.co/functions/v1/agente-ambiental -H 'content-type: application/json' -d '{"pergunta":"teste"}'
```

Deve responder **401**. Isso é o esperado: sem usuário autenticado, a função
recusa. Se responder 500, falta o secret.

---

## Passo 2 — Apontar o app para a função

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

Em **Settings → Integrations → Gemini**, desative a integração nativa: ela
guarda a chave no app e não passa pela função. A tela usa `geminiGenerateText`
hoje; troque a ação do botão para chamar a API `APIGIMINI`.

---

## Passo 3 — Limpar o histórico do Git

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

**Por que `BLOCK_LOW_AND_ABOVE`.** É o filtro mais restritivo do Gemini.
Para este público, errar para o lado de recusar demais é melhor.
