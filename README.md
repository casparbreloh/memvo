# memvo

Voice-memo memory app. Record on macOS, transcribe and embed on Cloudflare Workers, retrieve later by meaning.

- **macOS client** (`macos/`) — Swift, captures audio and streams it to the worker
- **Worker** (`src/`) — Hono on Cloudflare Workers; D1 (Drizzle) for memos, Vectorize for embeddings, a Durable Object for streaming STT sessions, Workers AI for transcription + embedding

## Run

```sh
cp .env.example .env.local         # CLOUDFLARE_ACCOUNT_ID, API_TOKEN, D1 ID
bun install
bun run dev                        # wrangler dev + macOS app in parallel
```

## Scripts

| Command                | Purpose                                       |
|------------------------|-----------------------------------------------|
| `bun run check`        | format + lint + typecheck (TS and Swift)      |
| `bun run db:generate`  | generate Drizzle migrations                   |
| `bun run db:migrate`   | apply D1 migrations (dev)                     |
| `bun run deploy`       | apply prod migrations and deploy the worker   |
