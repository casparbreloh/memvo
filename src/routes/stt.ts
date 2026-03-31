import { Hono } from "hono"

const stt = new Hono<{ Bindings: Env }>()

stt.get("/", async (c) => {
  if (c.req.header("Upgrade") !== "websocket") {
    return c.text("Expected WebSocket", 426)
  }
  const id = c.env.STT_SESSION!.newUniqueId()
  const stub = c.env.STT_SESSION!.get(id)
  return stub.fetch(c.req.raw)
})

export default stt
