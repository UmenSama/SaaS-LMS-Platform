# Mentora v1 — Baseline (what existed before the revamp)

> **Purpose of this document.** This is a frozen record of the project *as it was* at commit
> `11cfffe` on `main` (18 Aug 2025), before the v2 revamp started (Dec 2026). Use it to answer the
> interview question *"What was already there, and what did you change?"*
>
> - Target architecture: [ARCHITECTURE.md](./ARCHITECTURE.md)
> - Why each change was made: [DECISIONS.md](./DECISIONS.md)

---

## 1. One-paragraph summary

Mentora v1 is a Next.js 15 SaaS app where signed-in users create **"companions"**: AI voice tutors
configured with a subject, topic, voice, speaking style, and session length. Starting a session
opens a real-time **voice call in the browser** through **Vapi**, which runs the whole AI pipeline
(speech-to-text → GPT-4 → text-to-speech). Users can browse and search a public companion library,
see their history on a "My Journey" page, and upgrade through **Clerk Billing** to create more
companions. Data lives in **Supabase Postgres**, auth is **Clerk**, and errors go to **Sentry**.

**The key limitation that motivates v2:** the app has *no AI logic of its own and no memory*. The
conversation happens entirely inside Vapi; transcripts exist only in React state and are lost when
the page closes. The database records only *that* a session happened, never *what was said*.

---

## 2. Origin and timeline

The project started from a public tutorial-style template (the README assets in `public/readme/`
are from JavaScript Mastery). Be upfront about this in interviews: v1 was a learning build; v2 is
your own design.

| Date (2025) | Milestone | Commit / PR |
|---|---|---|
| 20 Jul | `create-next-app` scaffold | `0551a28` |
| 21–22 Jul | Navbar, companion card UI, home page | `665bbe7`, `a0c4aee`, `185b14c` |
| 23 Jul | Companion builder form (zod + shadcn) | `633ded5` |
| 23 Jul | Clerk auth | `aece8a0` (PR #1, branch `auth/clerk`) |
| 23 Jul | Clerk billing | `36563ad` (PR #2, branch `clerk/billing`) |
| 1 Aug | Supabase integration + bug fixes | `31c7743` (PR #4) |
| 2 Aug | Companion library (list, search, filter) | `c5c7501`, `6c10c60` |
| 2–3 Aug | Vapi voice companion component | `0ad2d77`, `f0a9aa8`, `009dfaa` |
| 3 Aug | Sentry monitoring | `ca455ea` |
| 4 Aug | Session tracking | `cc094fb` |
| 5 Aug | My Journey (profile) page | `2af3a31` |
| 7 Aug | Subscription limit checks | `a7f438e` |
| 7–12 Aug | Bookmark feature (server side only — see §9) | `c52a1fe`, `11aab2d` |
| 15 Aug | Refactor + comments in `companion.actions.ts` | `11e6f70` |
| 18 Aug | Auto-end call after duration; more subjects | `11cfffe` |

Branches on GitHub: `main`, `ai-companion-component`, `auth/clerk`, `clerk/billing` (all merged or
behind `main`). The repo was later renamed `saas-app` → `SaaS-LMS-Platform`.

---

## 3. Tech stack (exact versions from `package.json`)

| Layer | Technology | Version | Role in v1 |
|---|---|---|---|
| Framework | Next.js (App Router, Turbopack dev) | 15.4.2 | Pages, Server Components, Server Actions |
| UI runtime | React | 19.1.0 | |
| Language | TypeScript | ^5 | |
| Styling | Tailwind CSS v4 + `tw-animate-css` | ^4 | Utility classes + custom classes in `globals.css` |
| Components | shadcn/ui (Radix: accordion, label, select, slot) | — | Form, Select, Table, Accordion, Button |
| Forms | react-hook-form + `@hookform/resolvers` + zod | 7.60 / 5.1 / 4.0.5 | Companion builder validation |
| Auth & billing | `@clerk/nextjs` | ^6.25.4 | Sign-in, user button, `PricingTable`, plan/feature checks |
| Database | `@supabase/supabase-js` | ^2.53.0 | Postgres access from the server |
| Voice AI | `@vapi-ai/web` | ^2.3.8 | Browser voice calls |
| Animation | `lottie-react` | ^2.4.1 | "Speaking" soundwave animation |
| Monitoring | `@sentry/nextjs` | ^10.0.0 | Errors, traces, session replay |
| Unused | `openai` | ^5.11.0 | **Not imported anywhere**; breaks `npm install` (peer conflict with zod 4) |

AI services used *through Vapi* (configured in `lib/utils.ts → configureAssistant`):

| Stage | Provider | Model / setting |
|---|---|---|
| Speech-to-text | Deepgram | `nova-3`, English |
| LLM | OpenAI | `gpt-4` |
| Text-to-speech | ElevenLabs | voice IDs from `constants.voices`, stability 0.4, similarity 0.8 |

---

## 4. Folder structure

```
app/
  layout.tsx                 Root layout: ClerkProvider + Navbar, Bricolage Grotesque font
  page.tsx                   Home: 3 "popular" companions + recent sessions + CTA
  companions/page.tsx        Library: search + subject filter (URL query params)
  companions/new/page.tsx    Builder form, gated by plan limits
  companions/[id]/page.tsx   Live voice session page
  my-journey/page.tsx        Profile: stats, recent sessions, my companions
  subscription/page.tsx      Clerk <PricingTable />
  bookmarks/page.tsx         EMPTY FILE
  sign-in/[[...sign-in]]/    Clerk <SignIn /> catch-all route
  global-error.tsx           Sentry-reporting error boundary
  sentry-example-page/, api/sentry-example-api/   Sentry wizard leftovers
components/
  CompanionComponent.tsx     The voice session (client component, Vapi events)
  CompanionForm.tsx          Builder form (react-hook-form + zod)
  CompanionCard.tsx          Card in grids
  CompanionsList.tsx         Table of sessions/companions
  SearchInput.tsx            Debounced search → ?topic=
  SubjectFilter.tsx          Select → ?subject=
  Navbar.tsx, NavItems.tsx, Cta.tsx, UniverseButton.tsx
  BookmarkButton.tsx         EMPTY FILE
  ui/                        shadcn primitives
lib/
  actions/companion.actions.ts   All data access ("use server")
  supabase.ts                Supabase client factory using Clerk token
  vapi.sdk.ts                Singleton Vapi client (public web token)
  utils.ts                   cn(), getSubjectColor(), configureAssistant()
constants/index.ts           subjects, colours, voice IDs, mock recentSessions
types/index.d.ts, vapi.d.ts  Global ambient types
database/migrations/create_bookmarks_table.sql   EMPTY FILE
middleware.ts                clerkMiddleware() on all routes
instrumentation*.ts, sentry.*.config.ts           Sentry setup
```

---

## 5. Routes and what each one does

| Route | Type | Auth | Data loaded | Notes |
|---|---|---|---|---|
| `/` | Server Component | Public | `getAllCompanions({limit:3})`, `getRecentSessions(10)` | "Recent sessions" shows **all users'** sessions |
| `/companions` | Server Component | Public | `getAllCompanions({subject, topic})` | Filters come from URL search params |
| `/companions/new` | Server Component | Redirects to `/sign-in` if signed out | `newCompanionPermissions()` | Shows form or "limit reached" upsell |
| `/companions/[id]` | Server Component + client child | Redirects if signed out | `getCompanion(id)`, `currentUser()` | Crashes on an unknown id (see §9) |
| `/my-journey` | Server Component | Redirects if signed out | `getUserCompanions`, `getUserSessions` | Stats + accordions |
| `/subscription` | Server Component | Public | — | Clerk-hosted pricing table |
| `/bookmarks` | — | — | — | Empty file; not functional |
| `/sign-in/[[...sign-in]]` | Clerk | Public | — | Optional catch-all for Clerk's multi-step UI |

**Rendering model.** Pages are async **React Server Components**. They call functions from
`lib/actions/companion.actions.ts` directly on the server (no REST API layer). Interactive parts
(`CompanionComponent`, `CompanionForm`, `SearchInput`, `SubjectFilter`, `NavItems`) are
**Client Components** (`'use client'`). Search and filter state lives in the **URL**
(`?topic=&subject=`), so results are shareable and the server re-renders on navigation.

---

## 6. Authentication, authorisation, and billing

### 6.1 Clerk
- `middleware.ts` runs `clerkMiddleware()` on every non-static route. It is **not configured to
  protect any route**; it only makes the session available. Protection is done page by page with
  `auth()` / `currentUser()` + `redirect('/sign-in')`.
- `ClerkProvider` wraps the app in `layout.tsx` (brand colour `#fe5933`).
- `Navbar` shows `<SignInButton>` or `<UserButton>` via `<SignedOut>` / `<SignedIn>`.

### 6.2 Clerk → Supabase
`lib/supabase.ts` creates a **new Supabase client per call** with the public anon key and an
`accessToken()` callback that returns the **Clerk session token** (`(await auth()).getToken()`).
This is Supabase's *third-party auth* integration with Clerk: Supabase can verify the Clerk JWT and
expose its claims to Postgres (`auth.jwt()->>'sub'` = Clerk user id).

**Important caveat:** the SQL schema and any Row Level Security (RLS) policies are **not in the
repo**; they were created by hand in the Supabase dashboard. So whether RLS was enabled cannot be
verified from code. v2 fixes this by versioning migrations and policies.

### 6.3 Billing and limits
- `/subscription` renders Clerk's `<PricingTable />` (Clerk Billing, Stripe underneath).
- `newCompanionPermissions()` uses Clerk's `has()`:
  - `has({ plan: 'pro' })` → unlimited
  - `has({ feature: '3_companion_limit' })` → 3
  - `has({ feature: '10_companion_limit' })` → 10
  - otherwise limit = 0 (cannot create any)
- It counts the user's companions by fetching ids (`data.length`), not with a `count` query.
- Limits are checked **only on the page render**, not inside `createCompanion` itself, so the
  server action does not re-check the limit.

---

## 7. Data model (inferred from queries)

The schema is not in the repo, so this is reconstructed from `companion.actions.ts`.

```mermaid
erDiagram
  companions ||--o{ session_history : "has sessions"
  companions ||--o{ bookmarks : "bookmarked as"
  companions {
    uuid id PK
    text name
    text subject
    text topic
    text voice
    text style
    int duration "minutes"
    text author "Clerk user id"
    timestamptz created_at
  }
  session_history {
    uuid id PK
    uuid companion_id FK
    text user_id "Clerk user id"
    timestamptz created_at
  }
  bookmarks {
    uuid companion_id FK
    text user_id "Clerk user id"
  }
```

Notice what is **missing**: no transcript, no messages, no summary, no notion of what the learner
knows. `session_history` is only "user X opened companion Y at time T."

### Server-side data functions (`lib/actions/companion.actions.ts`)

| Function | What it does | Notes |
|---|---|---|
| `createCompanion(formData)` | Inserts a companion with `author = userId` | No limit re-check |
| `getAllCompanions({limit,page,subject,topic})` | Filtered, paginated list | `ilike` + `.or()` built with string interpolation |
| `getCompanion(id)` | One companion | Returns `undefined` on error and logs |
| `addToSessionHistory(companionId)` | Records a session at call end | Called from the browser at `call-end` |
| `getRecentSessions(limit)` | Latest sessions **across all users** | Joins `companions:companion_id (*)` |
| `getUserSessions(userId, limit)` | One user's sessions | Takes `userId` as a parameter |
| `getUserCompanions(userId)` | Companions authored by a user | Takes `userId` as a parameter |
| `newCompanionPermissions()` | Plan/feature gate | See §6.3 |
| `addBookmark`, `removeBookmark`, `getBookmarkedCompanions` | Bookmark CRUD + `revalidatePath` | No UI uses them |

---

## 8. The voice session (how v1's AI actually works)

```mermaid
sequenceDiagram
  autonumber
  actor U as User (browser)
  participant P as /companions/[id] (Server Component)
  participant C as CompanionComponent (client)
  participant V as Vapi cloud
  participant DG as Deepgram STT
  participant OA as OpenAI gpt-4
  participant EL as ElevenLabs TTS
  participant S as Server action
  participant DB as Supabase

  U->>P: open session page
  P->>DB: getCompanion(id)
  P-->>C: render with companion props + user name/image
  U->>C: click "Start Session"
  C->>V: vapi.start(configureAssistant(voice, style), {variableValues: subject, topic, style})
  Note over C,V: Assistant config (prompt, models, voice) is built IN THE BROWSER
  loop real-time conversation
    U->>V: microphone audio (WebRTC)
    V->>DG: transcribe
    V->>OA: system prompt + conversation so far
    OA-->>V: reply text
    V->>EL: synthesise
    V-->>U: speaker audio
    V-->>C: "message" events (final transcripts), speech-start/end
    C->>C: prepend transcript to React state (lost on unload)
  end
  Note over C: setTimeout(duration minutes) then vapi.stop()
  V-->>C: call-end
  C->>S: addToSessionHistory(companionId)
  S->>DB: insert session_history(companion_id, user_id)
```

Details worth knowing for interviews:
- **Prompt templating.** The system prompt contains `{{ topic }}`, `{{ subject }}`, `{{ style }}`;
  Vapi fills them from `variableValues`. The prompt tells the model to teach in small parts, check
  understanding, keep replies short, and avoid special characters (because output is spoken).
- **Events used.** `call-start` (start the duration timer), `call-end` (save history, clear timer),
  `message` (final transcripts only, partials ignored), `speech-start`/`speech-end` (drive the
  Lottie animation), `error` (console only).
- **Duration.** Enforced client-side with `setTimeout`; closing the tab or editing JS bypasses it.
- **Mute.** `vapi.isMuted()` / `vapi.setMuted()`.
- **Singleton.** `lib/vapi.sdk.ts` creates one `Vapi` instance with the public web token. Event
  listeners are added and removed in a `useEffect` cleanup to avoid leaks.

---

## 9. Known issues in v1 (found during the Dec 2026 review)

These are the "before" for the "what did you improve?" story.

### Build and tooling
1. **`npm install` fails** on a clean clone: unused `openai@5` wants `zod@^3`, project uses `zod@4`.
2. **Type check fails**: `lib/utils.ts:57-58` (`clientMessages: []`, `serverMessages: []` don't
   match Vapi's types). A `@ts-expect-error` hides another mismatch on `vapi.start`.
3. **Lint fails** (4 errors: unescaped `'` in JSX, bare `@ts-expect-error`) plus unused imports,
   so `next build` would fail.
4. The Sentry wizard error log and example page/API are committed.

### Functional bugs
5. **Voice style never applies.** The form's style values are `"Formal"`/`"Casual"`, but
   `constants.voices` uses keys `formal`/`casual`. The lookup returns `undefined`, so every
   companion falls back to the `"sarah"` voice.
6. **Missing subject icons.** `finance`, `philosophy`, `psychology`, `politics`, `health`,
   `other` have no SVG in `public/icons/` → broken images.
7. **Unknown companion id crashes** `/companions/[id]`: it destructures `companion` before checking
   it exists.
8. **Bookmarks are half-built**: server functions exist; page, button, and SQL migration are empty
   files; cards show a static bookmark icon.
9. `types/index.d.ts` `Subject` enum and the `Companion` type (refers to Appwrite `Models`) are
   out of date with the real data.
10. Empty `README_run_instructions.md` and `BOOKMARK_SETUP.md`; README clone URL is wrong.
11. CTA copy talks about "your child", which doesn't match the product.

### Architecture and security weaknesses
12. **No memory.** Transcripts are never stored; nothing carries over between sessions.
13. **Assistant config is client-side.** Prompt, model, and voice are assembled in the browser and
    sent to Vapi with a public token, so a user could alter the prompt or pick a pricier model.
14. **Schema and RLS not versioned.** Security depends on dashboard settings that can't be
    reviewed in code.
15. **Identity passed as a parameter.** `getUserSessions(userId)` / `getUserCompanions(userId)`
    trust the caller's `userId` instead of reading it from the session. Safe when called only from
    Server Components, but a risky pattern for anything exported from a `"use server"` file.
16. **Filter string interpolation.** User search text is interpolated into a PostgREST `.or()`
    filter; commas or parentheses in input can change the filter.
17. **Limits not enforced on write.** `createCompanion` doesn't re-check the plan limit.
18. **Duration enforced only in the browser.**
19. **Sentry sampling at 100%** traces (`tracesSampleRate: 1`) — fine in dev, costly in production.
20. **Home page shows everyone's recent sessions**, which leaks other users' activity.

---

## 10. Interview cheat sheet — explaining v1 confidently

**"Walk me through the architecture."**
> A Next.js 15 App Router monolith. Pages are Server Components that call server-only data
> functions which query Supabase Postgres. Clerk handles auth and billing, and its session token is
> passed to Supabase so the database knows who the user is. The voice tutor is a client component
> that starts a Vapi web call; Vapi orchestrates Deepgram, GPT-4, and ElevenLabs in real time.

**"Why Server Components + Server Actions instead of an API?"**
> Data fetching happens on the server next to the database, secrets never reach the browser, and
> there's no separate API layer to maintain. Mutations are server actions, and `revalidatePath`
> refreshes cached pages.

**"How does search work?"**
> State lives in URL params. `SearchInput` debounces 300 ms, then `router.push`es `?topic=`; the
> server re-renders the library with an `ilike` query on topic or name.

**"What were v1's limitations?"**
> No memory: the AI was stateless across sessions, transcripts were lost, and the app had no
> AI logic of its own, so I couldn't add follow-up questions, quizzes, or personalisation. That
> drove the v2 redesign. (Then point to ARCHITECTURE.md.)
