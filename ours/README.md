# Ours

A daily question, answered by the people you'd actually call.

Everyone in the circle gets the same question at 9am. **Nobody reads an answer
until they've written one.** What comes back is filed to the person it's about
and to the year, which becomes a book. No feed, no likes, no streaks — miss a
day and nothing happens.

This is the MVP: the One Thing loop, end to end, running against a local
backend. The design it's built from is the [Ours design
library](https://claude.ai/artifact/BzXnThYbQ2jsrqoL1sD9no) — 16 boards and a
system; `src/theme.ts` is a direct port of its tokens.

## Running it

```bash
npm install
npm start          # then press i / a, or scan with Expo Go
npm run typecheck  # tsc, strict
npm run check      # the answer-gate's behaviour, against the real seed data
```

Expo SDK 52, React Native 0.76.9, TypeScript strict (+ `noUncheckedIndexedAccess`).

## How it's put together

```
App.tsx            fonts, splash, error boundary, and a 5-tab navigator
src/theme.ts       tokens ported from the design library — colours are contrast-checked
src/ui.tsx         T, Card, Avatar, Btn, Chip, TabBar, VeiledCard
src/Mark.tsx       the logo: three circles, one shared centre
src/gate.ts        THE RULE (below), as pure functions
src/backend.ts     the Backend interface + LocalBackend
src/seed.ts        the cast, 14 questions, and everyone's answer to each
src/store.ts       zustand + persist, and the hooks screens actually use
src/persist.ts     atomic file storage (write .tmp → rotate .bak → move)
src/screens/       Home · Today (the gate) · Answered (the reveal) · People ·
                   Person · Memories · Plans · Profile
```

### The gate

> You may read the answers to question Q only if you have answered Q.

`src/gate.ts` is the client's copy of that rule, and `Backend.answers()` is where
it's actually applied — it returns `null` until you're through, so the words are
not on the device. That's why Today draws **the shape of an answer** rather than
a blurred one: a blur would mean the text was already there.

`Backend.status()` is the deliberate exception. It returns *who* has answered
before the gate opens, because the faces and the count are the point of the
screen. Who, not what.

When Supabase lands, the same rule becomes a row-level security policy on
`answers`, and this file stays as the thing the UI reasons with. If the two ever
disagree, the server is right and `gate.ts` is the bug.

### The backend seam

Everything the app can't compute itself goes through `Backend` (`src/backend.ts`).
`LocalBackend` answers from seed data — no network, no account, deterministic, so
the reveal is the same every time you open it and the gate can be tested without
a server. `SupabaseBackend` goes behind the same interface; nothing above that
file changes.

`restore()` and `forget()` are marked local-only: a real server owns your
answers and reads them back itself.

## What works

- The full loop: Home → Today → answer → the reveal, with real text and a voice
  answer from the one person who has no smartphone
- One question per calendar day, 14 in rotation, each with an answer written for
  it in each person's voice
- Someone is left waiting every day, on purpose — the "nothing happens" promise
  needs something to point at
- Memories: every day you answered, reopenable; a day you *didn't* answer stays
  shut forever
- Export everything as plain text, free, from Profile
- Answers survive a relaunch (atomic writes, `.bak` fallback)

## What doesn't, yet

- **No accounts and no server.** Everything is on the phone, so "the others"
  are seeded, not real people.
- **Voice is read-only.** You can hear Gramps; you can't record.
- **Plans is a stub** and says so on screen.
- **Naming custodians** ("if something happens to me") needs accounts.
- Life Threads, Perfect Moment, Just Because and Closer AI are designed but not
  built.

## Before this ships

- [ ] **Replace every image in `assets/`.** They're placeholder avatars and stock
      lifted from the design library; licensing is unverified and the small ones
      are 50×50, which is visibly soft at 96pt.
- [ ] Trademark clearance on "Ours" — App Store crowding is all that's been
      checked. That needs a USPTO search and a lawyer, and a common word makes it
      harder, not easier.
- [ ] A real app icon and splash, drawn from `src/Mark.tsx`.
- [ ] `expo-doctor` can't reach `exp.host` or `api.expo.dev` from the build
      environment, so its config-schema and native-module checks haven't run.
