# Roadmap — Agente de IA no app

> **Resolvido em 23/12/2026.** A implementação e os passos de publicação
> estão em [`AGENTE-AMBIENTAL.md`](AGENTE-AMBIENTAL.md). Este documento fica
> como registro do diagnóstico.

Registro da análise feita em 29/11/2026, para retomar depois.

## Estado hoje: a integração não funciona

A tela **"Tire suas Dúvidas!"** chama o Gemini por este caminho:

```
duvidaspage_widget.dart:268
  → geminiGenerateText()
  → lib/backend/gemini/gemini.dart:15 → model: 'gemini-1.5-pro'
```

`gemini-1.5-pro` e `gemini-1.5-flash` **foram descontinuados pelo Google**. A API
responde 404 para eles, então a chamada falha com qualquer chave.

O app tem **duas integrações paralelas**, e usa justamente a quebrada:

| Arquivo | Modelo | A tela usa? | Situação |
| --- | --- | --- | --- |
| `lib/backend/gemini/gemini.dart:15` | `gemini-1.5-pro` | **sim** | descontinuado |
| `lib/backend/gemini/gemini.dart:35` | `gemini-1.5-pro` | não | descontinuado |
| `lib/backend/gemini/gemini.dart:72` | `gemini-1.5-flash` | não | descontinuado |
| `lib/backend/api_requests/api_calls.dart:60` | `gemini-2.0-flash` | não | atual |

A existência do caminho REST com `gemini-2.0-flash` sugere que alguém já esbarrou
na descontinuação e começou a migrar, sem concluir.

## O problema de fundo

A chave da API vivia **dentro do aplicativo**. Num APK ela é extraível por
qualquer pessoa, mesmo ofuscada — foi o que causou o vazamento de 29/11/2026
(chave já revogada). Repor uma chave nova no cliente repetiria o incidente.

Trocar só o nome do modelo faz voltar a funcionar, mas não resolve isso.

## Arquitetura proposta

```
App  →  Supabase Edge Function  →  Gemini API
         guarda a chave como secret
         valida o usuário autenticado
         limita requisições por usuário
         injeta o contexto educativo
```

Ganhos:

- **Chave nunca sai do servidor** — não vai no APK nem no repositório
- **Controle de custo** — limite por usuário impede esgotar a cota
- **Agente de verdade** — *system prompt* com o conteúdo do app (zonas, missões,
  minijogos), em vez de chat genérico
- **Segurança para 8+** — `safetySettings` fixos e recusa de assunto fora de
  educação ambiental; hoje não existe nenhum filtro
- **Trocar de modelo sem republicar o app** na loja

## Passos

1. Corrigir o modelo e consolidar as duas integrações numa só
2. Escrever a Edge Function com system prompt, limite de requisições e filtros
3. Apontar o app para a função e remover a chave do código
4. `.env.example` e varredura de segredos na CI
5. Limpar as chaves antigas do histórico do repositório

## Decisão pendente

O agente deve responder **livremente sobre meio ambiente** ou **só sobre o
conteúdo do app**? O segundo é mais seguro para criança e mais barato; o
primeiro é mais útil para educador. Isso define o system prompt e os limites.

## Nota de infraestrutura

O projeto Supabase do EcoAventura é `oufyicchjbxcfildvrvu`. Ele não está na conta
Supabase conectada à sessão onde esta análise foi feita, então o deploy da função
precisa ser feito pelo proprietário ou com o projeto conectado.
