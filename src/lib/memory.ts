import { embed, generateText, Output } from "ai"
import { eq, inArray } from "drizzle-orm"
import { createWorkersAI } from "workers-ai-provider"
import { z } from "zod"

import { db } from "../db"
import { facts } from "../db/schema"
import { MEMORY_EXTRACTION, MEMORY_UPDATE } from "./prompts"

const extractionSchema = z.object({
  facts: z.array(z.string()),
})

const audnSchema = z.object({
  action: z.enum(["ADD", "UPDATE", "DELETE", "NOOP"]),
  id: z.string().optional(),
  text: z.string().optional(),
})

export async function processMemories(transcript: string, ai: Ai, vectorize: VectorizeIndex) {
  if (!transcript.trim()) return

  const workersai = createWorkersAI({ binding: ai })

  const extractedFacts = await extractMemories(transcript, workersai)
  if (extractedFacts.length === 0) return

  for (const fact of extractedFacts) {
    const { embedding } = await embed({
      model: workersai.textEmbeddingModel("@cf/baai/bge-base-en-v1.5"),
      value: fact,
    })

    const similar = await vectorize.query(embedding, {
      topK: 5,
      returnMetadata: "all",
    })

    const existingIds = similar.matches.map((m) => m.id)
    const existing =
      existingIds.length > 0
        ? await db.select().from(facts).where(inArray(facts.id, existingIds))
        : []

    const decision = await audnDecide(fact, existing, workersai)
    await executeDecision(decision, embedding, vectorize)
  }
}

type WorkersAI = ReturnType<typeof createWorkersAI>

async function extractMemories(transcript: string, workersai: WorkersAI): Promise<string[]> {
  const { output } = await generateText({
    model: workersai("@cf/meta/llama-3.3-70b-instruct-fp8-fast"),
    output: Output.object({ schema: extractionSchema }),
    system: MEMORY_EXTRACTION,
    prompt: transcript,
  })

  return output?.facts ?? []
}

type ExistingMemory = { id: string; text: string }

async function audnDecide(
  fact: string,
  existing: ExistingMemory[],
  workersai: WorkersAI,
): Promise<z.infer<typeof audnSchema>> {
  if (existing.length === 0) {
    return { action: "ADD", text: fact }
  }

  const existingContext = existing.map((m) => `[${m.id}] ${m.text}`).join("\n")

  const { output } = await generateText({
    model: workersai("@cf/meta/llama-3.3-70b-instruct-fp8-fast"),
    output: Output.object({ schema: audnSchema }),
    system: MEMORY_UPDATE,
    prompt: `New fact: ${fact}\n\nExisting memories:\n${existingContext}`,
  })

  return output ?? { action: "NOOP" }
}

async function executeDecision(
  decision: z.infer<typeof audnSchema>,
  embedding: number[],
  vectorize: VectorizeIndex,
) {
  switch (decision.action) {
    case "ADD": {
      if (!decision.text) break
      const id = crypto.randomUUID()
      await db.insert(facts).values({ id, text: decision.text })
      await vectorize.upsert([{ id, values: embedding }])
      break
    }
    case "UPDATE": {
      if (!decision.id || !decision.text) break
      await db
        .update(facts)
        .set({ text: decision.text, updatedAt: new Date().toISOString() })
        .where(eq(facts.id, decision.id))
      await vectorize.upsert([{ id: decision.id, values: embedding }])
      break
    }
    case "DELETE": {
      if (!decision.id) break
      await db.delete(facts).where(eq(facts.id, decision.id))
      await vectorize.deleteByIds([decision.id])
      break
    }
  }
}
