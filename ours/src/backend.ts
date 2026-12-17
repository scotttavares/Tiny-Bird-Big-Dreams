// The one seam between Ours and a server.
//
// Everything the app can't compute for itself goes through `Backend`. Today the
// only implementation is `LocalBackend`, which answers from seed data so the
// whole One Thing loop can be built and tested with no network and no account.
// `SupabaseBackend` lands behind the same interface; when it does, nothing above
// this file changes.
//
// Note where the gate lives: `answers()` returns `null` until you have answered,
// and that decision is made HERE, not in a screen. In the Supabase version the
// same decision is a row-level security policy, so a hostile client gets the
// same answer as a polite one.

import { canRead, today } from './gate';
import { DAILY_CIRCLE, ME, circles as seedCircles, othersFor, people as seedPeople, questionFor } from './seed';
import type { Answer, AnswerKind, Circle, ID, Person, Question } from './types';

export interface SubmitInput {
  questionId: ID;
  kind: AnswerKind;
  text?: string;
  seconds?: number;
}

export interface Backend {
  readonly kind: 'local' | 'supabase';
  me(): Promise<ID>;
  roster(): Promise<{ people: Person[]; circles: Circle[] }>;
  /** Who today's question goes to, you included. */
  audience(): Promise<Person[]>;
  question(date?: string): Promise<Question>;
  /**
   * Who has answered. Allowed before the gate opens — the count and the faces
   * are the point of the screen. What they said is `answers`.
   */
  status(questionId: ID): Promise<{ answeredIds: ID[] }>;
  /** The answers you're allowed to read, or null while the gate is shut. */
  answers(questionId: ID): Promise<Answer[] | null>;
  submit(input: SubmitInput): Promise<Answer>;
}

export class LocalBackend implements Backend {
  readonly kind = 'local' as const;

  /** Your own answers, keyed by question. A real server owns these. */
  private mine = new Map<ID, Answer>();

  /**
   * Local only: replay answers the device persisted, so a relaunch doesn't
   * reopen a day you already answered. The Supabase backend has no equivalent —
   * it reads them back from the server.
   */
  restore(answers: readonly Answer[]): void {
    for (const a of answers) if (a.personId === ME) this.mine.set(a.questionId, a);
  }

  /** Local only: drop everything you've answered, to match a store reset. */
  forget(): void {
    this.mine.clear();
  }

  async me(): Promise<ID> {
    return ME;
  }

  async roster(): Promise<{ people: Person[]; circles: Circle[] }> {
    return { people: seedPeople, circles: seedCircles };
  }

  async audience(): Promise<Person[]> {
    return seedPeople.filter((p) => p.id === ME || p.circles.includes(DAILY_CIRCLE));
  }

  async question(date: string = today()): Promise<Question> {
    return questionFor(date);
  }

  async status(questionId: ID): Promise<{ answeredIds: ID[] }> {
    const all = await this.allFor(questionId);
    return { answeredIds: all.map((a) => a.personId) };
  }

  async answers(questionId: ID): Promise<Answer[] | null> {
    const all = await this.allFor(questionId);
    if (!canRead(all, questionId, ME)) return null;
    return all;
  }

  async submit(input: SubmitInput): Promise<Answer> {
    const existing = this.mine.get(input.questionId);
    if (existing) return existing; // answering twice is a no-op, not an error
    const answer: Answer = {
      id: `${input.questionId}:${ME}`,
      questionId: input.questionId,
      personId: ME,
      kind: input.kind,
      ...(input.text !== undefined ? { text: input.text } : {}),
      ...(input.seconds !== undefined ? { seconds: input.seconds } : {}),
      at: new Date().toISOString(),
    };
    this.mine.set(input.questionId, answer);
    return answer;
  }

  /** Everyone's answers, gate ignored — private, so no screen can reach it. */
  private async allFor(questionId: ID): Promise<Answer[]> {
    const date = questionId.replace(/^q-/, '');
    const question = questionFor(date);
    const audience = await this.audience();
    const out = othersFor(question, audience);
    const mine = this.mine.get(questionId);
    return mine ? [mine, ...out] : out;
  }
}

/** Swapped for a Supabase client once the project exists. */
export const backend: Backend = new LocalBackend();
