import { Hono } from "hono"
import { desc, eq, like, sql } from "drizzle-orm"
import { env } from "cloudflare:workers"

import { db } from "../db"
import { facts } from "../db/schema"

const route = new Hono<{ Bindings: Env }>()

route.get("/", async (c) => {
  const q = c.req.query("q")
  const limit = Math.max(1, Math.min(Number(c.req.query("limit")) || 50, 100))
  const offset = Math.max(0, Number(c.req.query("offset")) || 0)

  const where = q ? like(facts.text, `%${q}%`) : undefined

  const [data, countResult] = await Promise.all([
    db
      .select()
      .from(facts)
      .where(where)
      .orderBy(desc(facts.createdAt))
      .limit(limit)
      .offset(offset),
    db
      .select({ count: sql<number>`count(*)` })
      .from(facts)
      .where(where),
  ])

  return c.json({ data, total: countResult[0]?.count ?? 0 })
})

route.delete("/:id", async (c) => {
  const id = c.req.param("id")
  await db.delete(facts).where(eq(facts.id, id))
  await env.VECTORIZE!.deleteByIds([id])
  return c.json({ ok: true })
})

export default route
