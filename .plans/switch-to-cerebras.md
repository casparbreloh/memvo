# Switch from Workers AI to Cerebras via Cloudflare AI Gateway

## Context

Currently using Cloudflare Workers AI (`workers-ai-provider`) for all LLM calls. Switching text generation to Cerebras for faster inference, proxied through Cloudflare AI Gateway for observability/caching. Embeddings and STT stay on Workers AI (Cerebras doesn't offer these).

## What Changes

| Call site | Current | After |
|-----------|---------|-------|
| `memory.ts` — extract facts | Workers AI Llama 70B | Cerebras via AI Gateway |
| `memory.ts` — AUDN decision | Workers AI Llama 70B | Cerebras via AI Gateway |
| `stt-session.ts` — transcript cleanup | Workers AI Llama 70B | Cerebras via AI Gateway |
| `memory.ts` — embeddings | Workers AI BGE | **No change** |
| `stt-session.ts` — STT (Deepgram) | Workers AI direct binding | **No change** |

## Prerequisites (manual)

1. **Create AI Gateway** in Cloudflare dashboard (AI > AI Gateway), slug: `memvo`
2. **Get Cerebras API key** from [cloud.cerebras.ai](https://cloud.cerebras.ai)
3. **Add secret**: `wrangler secret put CEREBRAS_API_KEY` (both dev/prod envs) — Cerebras is not supported by Unified Billing, so BYO key is required
4. **Choose model** from Cerebras dashboard (e.g. `llama3.1-8b`, `llama-4-scout-17b-16e`, etc.)

## Implementation Steps

### 1. Install `@ai-sdk/cerebras`
```
bun add @ai-sdk/cerebras
```
Keep `workers-ai-provider` — still needed for embeddings.

### 2. Create `src/lib/ai.ts` — provider factory
Centralized factory that creates both providers from `Env`:
- Cerebras provider with `baseURL` pointing to AI Gateway: `https://gateway.ai.cloudflare.com/v1/${accountId}/memvo/cerebras`
- Workers AI provider from the `AI` binding (for embeddings only)
- Export a model constant (TBD based on what's available)

### 3. Update `src/lib/memory.ts`
- Change `processMemories` signature: `(transcript, ai: Ai, vectorize)` → `(transcript, env: Env, vectorize)`
- Create providers from `env` instead of just Workers AI from `ai` binding
- `extractMemories` and `audnDecide`: swap `workersai("@cf/meta/llama-3.3-70b-instruct-fp8-fast")` → `cerebras(MODEL)`
- Embeddings stay on `workersai.textEmbeddingModel(...)` — unchanged

### 4. Update `src/durable-objects/stt-session.ts`
- `enhance()`: swap to Cerebras provider
- `transcribe()`: update `processMemories` call from `(text, this.env.AI!, ...)` → `(text, this.env, ...)`
- `speechToText()`: **untouched** (direct `env.AI.run()`)

### 5. Regenerate types
Run `bun run cf-typegen` to pick up `CEREBRAS_API_KEY` in Env interface.

## Files Modified
- `package.json` — add `@ai-sdk/cerebras`
- `src/lib/ai.ts` — **new** provider factory
- `src/lib/memory.ts` — swap text gen to Cerebras, change function signature
- `src/durable-objects/stt-session.ts` — swap enhance() to Cerebras, update processMemories call
- `wrangler.json` — no changes (AI binding stays)

## Verification
1. `bun run dev` — ensure it starts without import/type errors
2. Record a voice memo → check STT still works (Workers AI path unchanged)
3. Check transcript cleanup uses Cerebras (AI Gateway dashboard shows requests)
4. Check memory extraction pipeline works with structured output from Cerebras
5. Verify embeddings still generate and vectorize queries still return results
