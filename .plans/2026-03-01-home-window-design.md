# Home Window Implementation Plan

**Goal:** Add a "Home" window to the macOS menu bar app with tabs for browsing transcriptions, memories, and settings, backed by new REST endpoints.

**Architecture:** New Hono REST routes for CRUD on transcriptions/facts with text search. macOS app gets a standard NSWindow with SwiftUI tabbed interface, an HTTP API client, and a "Home" menu item in the status bar dropdown.

**Tech Stack:** Hono (backend routes), Drizzle ORM (queries), SwiftUI + AppKit (macOS window/views)

---

### Task 1: Backend REST endpoints

**Goal:** Add GET/DELETE endpoints for transcriptions and memories with text search and pagination.

**Files:**
- Create: `src/routes/transcriptions.ts`
- Create: `src/routes/memories.ts`
- Modify: `src/index.ts`

**Steps:**

1. Create `src/routes/transcriptions.ts`:

```typescript
import { Hono } from "hono"
import { desc, like, sql } from "drizzle-orm"

import { db } from "../db"
import { transcriptions } from "../db/schema"

const route = new Hono<{ Bindings: Env }>()

route.get("/", async (c) => {
  const q = c.req.query("q")
  const limit = Math.min(Number(c.req.query("limit")) || 50, 100)
  const offset = Number(c.req.query("offset")) || 0

  const where = q ? like(transcriptions.text, `%${q}%`) : undefined

  const [data, [{ count }]] = await Promise.all([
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

  return c.json({ data, total: count })
})

route.delete("/:id", async (c) => {
  const id = Number(c.req.param("id"))
  const { eq } = await import("drizzle-orm")
  await db.delete(transcriptions).where(eq(transcriptions.id, id))
  return c.json({ ok: true })
})

export default route
```

2. Create `src/routes/memories.ts`:

```typescript
import { Hono } from "hono"
import { desc, eq, like, sql } from "drizzle-orm"
import { env } from "cloudflare:workers"

import { db } from "../db"
import { facts } from "../db/schema"

const route = new Hono<{ Bindings: Env }>()

route.get("/", async (c) => {
  const q = c.req.query("q")
  const limit = Math.min(Number(c.req.query("limit")) || 50, 100)
  const offset = Number(c.req.query("offset")) || 0

  const where = q ? like(facts.text, `%${q}%`) : undefined

  const [data, [{ count }]] = await Promise.all([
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

  return c.json({ data, total: count })
})

route.delete("/:id", async (c) => {
  const id = c.req.param("id")
  await db.delete(facts).where(eq(facts.id, id))
  await env.VECTORIZE!.deleteByIds([id])
  return c.json({ ok: true })
})

export default route
```

3. Modify `src/index.ts` — add the two new routes:

```typescript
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
```

**Verification:**

```bash
cd /Users/casparbreloh/Developer/Projects/memvo && bun run dev --env development
# In another terminal:
curl http://localhost:8787/transcriptions | jq .
curl http://localhost:8787/memories | jq .
curl "http://localhost:8787/transcriptions?q=hello" | jq .
```

Expected: JSON with `{ data: [...], total: N }` structure.

---

### Task 2: macOS APIClient and data models

**Goal:** Add an HTTP client that talks to the backend REST endpoints, with Codable models matching the JSON responses.

**Files:**
- Create: `macos/Sources/MacOS/APIClient.swift`

**Steps:**

1. Create `macos/Sources/MacOS/APIClient.swift`:

```swift
import Foundation

struct Transcription: Codable, Identifiable {
    let id: Int
    let text: String
    let createdAt: String
}

struct Memory: Codable, Identifiable {
    let id: String
    let text: String
    let createdAt: String
    let updatedAt: String
}

struct ListResponse<T: Codable>: Codable {
    let data: [T]
    let total: Int
}

final class APIClient {
    static let shared = APIClient()

    private let baseURL: String = {
        let ws = Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String ?? "ws://localhost:8787"
        return ws
            .replacingOccurrences(of: "wss://", with: "https://")
            .replacingOccurrences(of: "ws://", with: "http://")
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    func transcriptions(query: String = "", limit: Int = 50, offset: Int = 0) async throws -> ListResponse<Transcription> {
        var components = URLComponents(string: "\(baseURL)/transcriptions")!
        components.queryItems = [
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "offset", value: "\(offset)"),
        ]
        if !query.isEmpty {
            components.queryItems?.append(URLQueryItem(name: "q", value: query))
        }
        let (data, _) = try await URLSession.shared.data(from: components.url!)
        return try decoder.decode(ListResponse<Transcription>.self, from: data)
    }

    func deleteTranscription(_ id: Int) async throws {
        var request = URLRequest(url: URL(string: "\(baseURL)/transcriptions/\(id)")!)
        request.httpMethod = "DELETE"
        _ = try await URLSession.shared.data(for: request)
    }

    func memories(query: String = "", limit: Int = 50, offset: Int = 0) async throws -> ListResponse<Memory> {
        var components = URLComponents(string: "\(baseURL)/memories")!
        components.queryItems = [
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "offset", value: "\(offset)"),
        ]
        if !query.isEmpty {
            components.queryItems?.append(URLQueryItem(name: "q", value: query))
        }
        let (data, _) = try await URLSession.shared.data(from: components.url!)
        return try decoder.decode(ListResponse<Memory>.self, from: data)
    }

    func deleteMemory(_ id: String) async throws {
        var request = URLRequest(url: URL(string: "\(baseURL)/memories/\(id)")!)
        request.httpMethod = "DELETE"
        _ = try await URLSession.shared.data(for: request)
    }
}
```

**Verification:** Builds without errors:

```bash
cd /Users/casparbreloh/Developer/Projects/memvo/macos && swift build 2>&1 | tail -5
```

---

### Task 3: HomeWindow, HomeView, SettingsView, and AppDelegate wiring

**Goal:** Add a standard macOS window with a segmented tab picker (Transcriptions, Memories, Settings) and wire it to the menu bar "Home" item.

**Files:**
- Create: `macos/Sources/MacOS/HomeWindow.swift`
- Create: `macos/Sources/MacOS/HomeView.swift`
- Create: `macos/Sources/MacOS/SettingsView.swift`
- Modify: `macos/Sources/MacOS/AppDelegate.swift`

**Steps:**

1. Create `macos/Sources/MacOS/HomeWindow.swift`:

```swift
import AppKit
import SwiftUI

final class HomeWindow {
    private var window: NSWindow?

    func open() {
        if let window, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 500),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Memvo"
        window.center()
        window.contentView = NSHostingView(rootView: HomeView())
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
    }
}
```

2. Create `macos/Sources/MacOS/HomeView.swift`:

```swift
import SwiftUI

enum HomeTab: String, CaseIterable {
    case transcriptions = "Transcriptions"
    case memories = "Memories"
    case settings = "Settings"
}

struct HomeView: View {
    @State private var selectedTab = HomeTab.transcriptions

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $selectedTab) {
                ForEach(HomeTab.allCases, id: \.self) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding()

            Divider()

            Group {
                switch selectedTab {
                case .transcriptions:
                    TranscriptionsView()
                case .memories:
                    MemoriesView()
                case .settings:
                    SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
```

3. Create `macos/Sources/MacOS/SettingsView.swift`:

```swift
import SwiftUI

struct SettingsView: View {
    var body: some View {
        Text("No settings yet")
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
```

4. Modify `macos/Sources/MacOS/AppDelegate.swift` — add `homeWindow` property and "Home" menu item at the top:

Add property after existing properties:
```swift
private let homeWindow = HomeWindow()
```

In `applicationDidFinishLaunching`, insert before the `recordMenuItem` block:
```swift
let homeMenuItem = NSMenuItem(
    title: "Home",
    action: #selector(openHome),
    keyEquivalent: ""
)
homeMenuItem.target = self
menu.addItem(homeMenuItem)
menu.addItem(.separator())
```

Add method after `toggleRecording()`:
```swift
@objc private func openHome() {
    homeWindow.open()
}
```

The final menu order becomes: Home | --- | Start Transcription | --- | Quit memvo

**Verification:**

```bash
cd /Users/casparbreloh/Developer/Projects/memvo/macos && swift build 2>&1 | tail -5
```

Build succeeds. Run the app, click menu bar icon → "Home" opens a window with segmented tabs. Settings tab shows "No settings yet". Transcriptions and Memories tabs will show empty/placeholder until Task 4 and 5.

---

### Task 4: TranscriptionsView

**Goal:** Build the Transcriptions tab with search, expandable list rows, copy, and delete with confirmation.

**Files:**
- Create: `macos/Sources/MacOS/TranscriptionsView.swift`

**Steps:**

1. Create `macos/Sources/MacOS/TranscriptionsView.swift`:

```swift
import SwiftUI

struct TranscriptionsView: View {
    @State private var transcriptions: [Transcription] = []
    @State private var searchText = ""
    @State private var expandedId: Int?
    @State private var deleteTarget: Transcription?
    @State private var total = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search transcriptions...", text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .background(.quaternary.opacity(0.5))
            .cornerRadius(8)
            .padding(.horizontal)
            .padding(.vertical, 8)

            Divider()

            if transcriptions.isEmpty {
                ContentUnavailableView(
                    searchText.isEmpty ? "No transcriptions" : "No results",
                    systemImage: searchText.isEmpty ? "text.bubble" : "magnifyingglass",
                    description: Text(searchText.isEmpty ? "Your transcriptions will appear here." : "Try a different search term.")
                )
                .frame(maxHeight: .infinity)
            } else {
                List {
                    ForEach(transcriptions) { item in
                        TranscriptionRow(
                            item: item,
                            isExpanded: expandedId == item.id,
                            onToggle: {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    expandedId = expandedId == item.id ? nil : item.id
                                }
                            },
                            onDelete: { deleteTarget = item }
                        )
                    }

                    if transcriptions.count < total {
                        Button("Load more") { loadMore() }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                }
                .listStyle(.inset)
            }
        }
        .task(id: searchText) {
            try? await Task.sleep(for: .milliseconds(300))
            await load()
        }
        .alert("Delete transcription?", isPresented: .init(
            get: { deleteTarget != nil },
            set: { if !$0 { deleteTarget = nil } }
        )) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                guard let target = deleteTarget else { return }
                Task { await delete(target) }
            }
        } message: {
            Text("This cannot be undone.")
        }
    }

    private func load() async {
        do {
            let response = try await APIClient.shared.transcriptions(query: searchText)
            transcriptions = response.data
            total = response.total
        } catch {}
    }

    private func loadMore() {
        Task {
            do {
                let response = try await APIClient.shared.transcriptions(
                    query: searchText, offset: transcriptions.count
                )
                transcriptions.append(contentsOf: response.data)
            } catch {}
        }
    }

    private func delete(_ item: Transcription) async {
        do {
            try await APIClient.shared.deleteTranscription(item.id)
            transcriptions.removeAll { $0.id == item.id }
            total -= 1
        } catch {}
    }
}

private struct TranscriptionRow: View {
    let item: Transcription
    let isExpanded: Bool
    let onToggle: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(isExpanded ? item.text : String(item.text.prefix(100)) + (item.text.count > 100 ? "..." : ""))
                        .font(.body)
                        .lineLimit(isExpanded ? nil : 2)

                    Text(relativeTime(item.createdAt))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(perform: onToggle)
            }
        }
        .padding(.vertical, 2)
        .contextMenu {
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.text, forType: .string)
            }
            Divider()
            Button("Delete", role: .destructive, action: onDelete)
        }
    }
}

private func relativeTime(_ iso: String) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let date = formatter.date(from: iso)
        ?? ISO8601DateFormatter().date(from: iso)
        ?? Date()
    let relative = RelativeDateTimeFormatter()
    relative.unitsStyle = .abbreviated
    return relative.localizedString(for: date, relativeTo: Date())
}
```

**Verification:**

```bash
cd /Users/casparbreloh/Developer/Projects/memvo/macos && swift build 2>&1 | tail -5
```

Build succeeds. Run app with backend running, open Home → Transcriptions tab shows list with search, expand, copy, delete.

---

### Task 5: MemoriesView

**Goal:** Build the Memories tab with search, list of facts, copy, and delete with confirmation.

**Files:**
- Create: `macos/Sources/MacOS/MemoriesView.swift`

**Steps:**

1. Create `macos/Sources/MacOS/MemoriesView.swift`:

```swift
import SwiftUI

struct MemoriesView: View {
    @State private var memories: [Memory] = []
    @State private var searchText = ""
    @State private var deleteTarget: Memory?
    @State private var total = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search memories...", text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .background(.quaternary.opacity(0.5))
            .cornerRadius(8)
            .padding(.horizontal)
            .padding(.vertical, 8)

            Divider()

            if memories.isEmpty {
                ContentUnavailableView(
                    searchText.isEmpty ? "No memories" : "No results",
                    systemImage: searchText.isEmpty ? "brain" : "magnifyingglass",
                    description: Text(searchText.isEmpty ? "Facts extracted from your transcriptions will appear here." : "Try a different search term.")
                )
                .frame(maxHeight: .infinity)
            } else {
                List {
                    ForEach(memories) { item in
                        MemoryRow(item: item, onDelete: { deleteTarget = item })
                    }

                    if memories.count < total {
                        Button("Load more") { loadMore() }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                }
                .listStyle(.inset)
            }
        }
        .task(id: searchText) {
            try? await Task.sleep(for: .milliseconds(300))
            await load()
        }
        .alert("Delete memory?", isPresented: .init(
            get: { deleteTarget != nil },
            set: { if !$0 { deleteTarget = nil } }
        )) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                guard let target = deleteTarget else { return }
                Task { await delete(target) }
            }
        } message: {
            Text("This cannot be undone.")
        }
    }

    private func load() async {
        do {
            let response = try await APIClient.shared.memories(query: searchText)
            memories = response.data
            total = response.total
        } catch {}
    }

    private func loadMore() {
        Task {
            do {
                let response = try await APIClient.shared.memories(
                    query: searchText, offset: memories.count
                )
                memories.append(contentsOf: response.data)
            } catch {}
        }
    }

    private func delete(_ item: Memory) async {
        do {
            try await APIClient.shared.deleteMemory(item.id)
            memories.removeAll { $0.id == item.id }
            total -= 1
        } catch {}
    }
}

private struct MemoryRow: View {
    let item: Memory
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.text)
                .font(.body)

            Text(relativeTime(item.updatedAt))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contextMenu {
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(item.text, forType: .string)
            }
            Divider()
            Button("Delete", role: .destructive, action: onDelete)
        }
    }
}

private func relativeTime(_ iso: String) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let date = formatter.date(from: iso)
        ?? ISO8601DateFormatter().date(from: iso)
        ?? Date()
    let relative = RelativeDateTimeFormatter()
    relative.unitsStyle = .abbreviated
    return relative.localizedString(for: date, relativeTo: Date())
}
```

**Verification:**

```bash
cd /Users/casparbreloh/Developer/Projects/memvo/macos && swift build 2>&1 | tail -5
```

Build succeeds. Run app with backend, open Home → Memories tab shows facts with search, copy, delete.
