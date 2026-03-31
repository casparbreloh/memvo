import { generateText } from "ai"
import { DurableObject } from "cloudflare:workers"
import { createWorkersAI } from "workers-ai-provider"

import { db } from "../db"
import { transcriptions } from "../db/schema"
import { processMemories } from "../lib/memory"
import { pcmToWav } from "../lib/pcm-to-wav"
import { TRANSCRIPT_CLEANUP } from "../lib/prompts"

export class SttSession extends DurableObject<Env> {
  private chunks: ArrayBuffer[] = []

  async fetch(_request: Request): Promise<Response> {
    const pair = new WebSocketPair()
    this.ctx.acceptWebSocket(pair[1])
    return new Response(null, { status: 101, webSocket: pair[0] })
  }

  async webSocketMessage(ws: WebSocket, message: string | ArrayBuffer) {
    if (message instanceof ArrayBuffer) {
      this.chunks.push(message)
      return
    }

    const data = JSON.parse(message)
    if (data.type === "stop") {
      await this.transcribe(ws)
    }
  }

  async webSocketClose() {
    this.chunks = []
  }

  async webSocketError() {
    this.chunks = []
  }

  private flushChunks(): ArrayBuffer {
    const total = this.chunks.reduce((sum, c) => sum + c.byteLength, 0)
    const buffer = new Uint8Array(total)
    let offset = 0
    for (const chunk of this.chunks) {
      buffer.set(new Uint8Array(chunk), offset)
      offset += chunk.byteLength
    }
    this.chunks = []
    return buffer.buffer
  }

  private async speechToText(audio: ArrayBuffer): Promise<string> {
    const wav = pcmToWav(audio)
    const blob = new Blob([wav], { type: "audio/wav" })

    const result = (await this.env.AI!.run(
      "@cf/deepgram/nova-3" as keyof AiModels,
      {
        audio: { body: blob.stream() as object, contentType: "audio/wav" },
        detect_language: true,
      } as object,
    )) as { results?: { channels?: { alternatives?: { transcript?: string }[] }[] } }

    return result.results?.channels?.[0]?.alternatives?.[0]?.transcript ?? ""
  }

  private async enhance(text: string): Promise<string> {
    if (!text.trim()) return text

    const workersai = createWorkersAI({ binding: this.env.AI! })
    const { text: cleaned } = await generateText({
      model: workersai("@cf/meta/llama-3.3-70b-instruct-fp8-fast"),
      system: TRANSCRIPT_CLEANUP,
      prompt: text,
    })

    return cleaned.trim() || text
  }

  private async save(text: string) {
    await db.insert(transcriptions).values({ text })
  }

  private async transcribe(ws: WebSocket) {
    const audio = this.flushChunks()

    if (audio.byteLength === 0) {
      ws.send(JSON.stringify({ type: "transcript", text: "" }))
      return
    }

    const raw = await this.speechToText(audio)
    const text = await this.enhance(raw)
    await this.save(text)

    ws.send(JSON.stringify({ type: "transcript", text }))

    this.ctx.waitUntil(processMemories(text, this.env.AI!, this.env.VECTORIZE!))
  }
}
