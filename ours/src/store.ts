import { useEffect, useMemo, useState } from 'react';
import { create } from 'zustand';
import { createJSONStorage, persist } from 'zustand/middleware';

import { LocalBackend, backend } from './backend';
import { gateState, today } from './gate';
import { fileStorage } from './persist';
import type { Answer, Circle, GateState, ID, Person, Question } from './types';

interface State {
  /** False until the persisted file has been read. Screens wait on this. */
  hydrated: boolean;
  loading: boolean;
  error: string | null;

  meId: ID;
  people: Person[];
  circles: Circle[];
  audience: Person[];

  question: Question | null;
  /** Who has answered today. Known before the gate opens; the content isn't. */
  answeredIds: ID[];
  /** What the backend let us read. Null means the gate is shut. */
  visible: Answer[] | null;

  /** Persisted: your own answers, every day you've answered. */
  myAnswers: Answer[];
  /** Persisted: when the question arrives, local hour. */
  questionHour: number;

  load: () => Promise<void>;
  answer: (text: string) => Promise<void>;
  reset: () => Promise<void>;
}

const initial = {
  hydrated: false,
  loading: false,
  error: null,
  meId: 'me',
  people: [] as Person[],
  circles: [] as Circle[],
  audience: [] as Person[],
  question: null as Question | null,
  answeredIds: [] as ID[],
  visible: null as Answer[] | null,
  myAnswers: [] as Answer[],
  questionHour: 9,
};

export const useStore = create<State>()(
  persist(
    (set, get) => ({
      ...initial,

      load: async () => {
        set({ loading: true, error: null });
        try {
          const [meId, { people, circles }, audience, question] = await Promise.all([
            backend.me(),
            backend.roster(),
            backend.audience(),
            backend.question(today()),
          ]);
          const [{ answeredIds }, visible] = await Promise.all([
            backend.status(question.id),
            backend.answers(question.id),
          ]);
          set({ meId, people, circles, audience, question, answeredIds, visible, loading: false });
        } catch (e) {
          set({ loading: false, error: e instanceof Error ? e.message : String(e) });
        }
      },

      answer: async (text: string) => {
        const { question } = get();
        const body = text.trim();
        if (!question || !body) return;
        set({ error: null });
        try {
          const mine = await backend.submit({ questionId: question.id, kind: 'text', text: body });
          const [{ answeredIds }, visible] = await Promise.all([
            backend.status(question.id),
            backend.answers(question.id),
          ]);
          const kept = get().myAnswers.filter((a) => a.questionId !== mine.questionId);
          set({ myAnswers: [...kept, mine], answeredIds, visible });
        } catch (e) {
          set({ error: e instanceof Error ? e.message : String(e) });
        }
      },

      /** Wipes your answers on this device. Export first — see Profile. */
      reset: async () => {
        set({ myAnswers: [], visible: null, answeredIds: [] });
        if (backend instanceof LocalBackend) backend.forget();
        await get().load();
      },
    }),
    {
      name: 'ours',
      version: 1,
      storage: createJSONStorage(() => fileStorage),
      partialize: (s) => ({ myAnswers: s.myAnswers, questionHour: s.questionHour }),
      onRehydrateStorage: () => (state) => {
        // Replay what the device remembers into the local backend, then fetch.
        // Order matters: restore before load, or today reopens as unanswered.
        if (state && backend instanceof LocalBackend) backend.restore(state.myAnswers);
        useStore.setState({ hydrated: true });
        void useStore.getState().load();
      },
    },
  ),
);

// --- selectors --------------------------------------------------------------
// Each one selects by reference and derives in useMemo. A selector that builds a
// new object every call makes zustand v5 re-render forever — don't do it.

/** Today's gate, or null before the question has loaded. */
export function useGate(): GateState | null {
  const question = useStore((s) => s.question);
  const audience = useStore((s) => s.audience);
  const answeredIds = useStore((s) => s.answeredIds);
  const myAnswers = useStore((s) => s.myAnswers);
  const meId = useStore((s) => s.meId);
  return useMemo(() => {
    if (!question) return null;
    const mine = myAnswers.find((a) => a.questionId === question.id);
    return gateState(question, audience, answeredIds, meId, mine);
  }, [question, audience, answeredIds, myAnswers, meId]);
}

export function usePerson(id: ID | undefined): Person | undefined {
  const people = useStore((s) => s.people);
  return useMemo(() => people.find((p) => p.id === id), [people, id]);
}

/**
 * One past day, fetched through the backend so the gate still applies — a day
 * you never answered stays shut, however old it is.
 */
export function useDay(questionId: ID | null): {
  question: Question | null;
  answers: Answer[] | null;
  answeredIds: ID[];
  loading: boolean;
} {
  const mineCount = useStore((s) => s.myAnswers.length);
  const [day, setDay] = useState<{
    question: Question | null;
    answers: Answer[] | null;
    answeredIds: ID[];
  }>({ question: null, answers: null, answeredIds: [] });
  const [loading, setLoading] = useState(false);

  useEffect(() => {
    if (!questionId) {
      setDay({ question: null, answers: null, answeredIds: [] });
      return;
    }
    let alive = true;
    setLoading(true);
    const date = questionId.replace(/^q-/, '');
    void (async () => {
      try {
        const question = await backend.question(date);
        const [{ answeredIds }, answers] = await Promise.all([
          backend.status(questionId),
          backend.answers(questionId),
        ]);
        if (alive) setDay({ question, answers, answeredIds });
      } finally {
        if (alive) setLoading(false);
      }
    })();
    return () => {
      alive = false;
    };
  }, [questionId, mineCount]);

  return { ...day, loading };
}

/** Every day you've answered, newest first — the Memories archive. */
export function useMyDays(): Answer[] {
  const myAnswers = useStore((s) => s.myAnswers);
  return useMemo(
    () => [...myAnswers].sort((a, b) => b.questionId.localeCompare(a.questionId)),
    [myAnswers],
  );
}
