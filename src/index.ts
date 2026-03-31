import { Hono } from "hono"

import health from "./routes/health"
import memories from "./routes/memories"
import stt from "./routes/stt"
import transcriptions from "./routes/transcriptions"

export { SttSession } from "./durable-objects/stt-session"

const app = new Hono<{ Bindings: Env }>()

app.route("/health", health)
app.route("/stt", stt)
app.route("/transcriptions", transcriptions)
app.route("/memories", memories)

export default app
