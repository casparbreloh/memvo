import { Hono } from "hono"
import { desc, eq, like, sql } from "drizzle-orm"

import { db } from "../db"
import { transcriptions } from "../db/schema"

const route = new Hono<{ Bindings: Env }>()

route.get("/", async (c) => {
  const q = c.req.query("q")
  const limit = Math.max(1, Math.min(Number(c.req.query("limit")) || 50, 100))
  const offset = Math.max(0, Number(c.req.query("offset")) || 0)

  const where = q ? like(transcriptions.text, `%${q}%`) : undefined

  const [data, countResult] = await Promise.all([
    db
      .select()
      .from(transcriptions)
      .where(where)
      .orderBy(desc(transcriptions.createdAt))
      .limit(limit)
      .offset(offset),
    db
      .select({ count: sql<number>`count(*)` })
      .from(transcriptions)
      .where(where),
  ])

  return c.json({ data, total: countResult[0]?.count ?? 0 })
})

route.delete("/:id", async (c) => {
  const id = Number(c.req.param("id"))
  await db.delete(transcriptions).where(eq(transcriptions.id, id))
  return c.json({ ok: true })
})

export default route
