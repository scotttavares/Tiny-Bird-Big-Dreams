// The answer-gate. One rule, one place:
//
//   You may read the answers to question Q only if you have answered Q.
//
// This file is the client's copy. It exists so the UI can veil the cards and
// count the faces without a round trip — it is NOT the enforcement. When the
// Supabase backend lands, the same rule goes in a row-level security policy on
// `answers`, and `Backend.answers()` returns nothing until the gate opens. If
// those two ever disagree, the server is right and this file is the bug.

import type { Answer, GateState, ID, Person, Question } from './types';

/** Has this person answered this question? */
export function hasAnswered(answers: readonly Answer[], questionId: ID, personId: ID): boolean {
  return answers.some((a) => a.questionId === questionId && a.personId === personId);
}

/** May this viewer read the answers to this question? */
export function canRead(answers: readonly Answer[], questionId: ID, viewerId: ID): boolean {
  return hasAnswered(answers, questionId, viewerId);
}

/**
 * The answers a viewer is allowed to see, or `null` while the gate is shut.
 * `null` and `[]` mean different things: shut, versus open-but-nobody-else-yet.
 */
export function visibleAnswers(
  answers: readonly Answer[],
  questionId: ID,
  viewerId: ID,
): Answer[] | null {
  if (!canRead(answers, questionId, viewerId)) return null;
  return answers.filter((a) => a.questionId === questionId);
}

/**
 * Everything Today and Answered need to render, derived, never stored.
 *
 * `answeredIds` is WHO has answered, which the backend will tell you before the
 * gate opens — that's the warmth signal the whole screen hangs on. What they
 * said is a different question, and `visibleAnswers` is the one that guards it.
 */
export function gateState(
  question: Question,
  people: readonly Person[],
  answeredIds: readonly ID[],
  viewerId: ID,
  mine?: Answer,
): GateState {
  const done = new Set(answeredIds);
  return {
    question,
    total: people.length,
    answered: done.size,
    waiting: people.filter((p) => !done.has(p.id)),
    open: done.has(viewerId),
    ...(mine ? { mine } : {}),
  };
}

/** The people who have answered, in roster order. */
export function answeredPeople(
  people: readonly Person[],
  answeredIds: readonly ID[],
): Person[] {
  const done = new Set(answeredIds);
  return people.filter((p) => done.has(p.id));
}

/** Local calendar date as YYYY-MM-DD. The question turns over at local midnight. */
export function today(now: Date = new Date()): string {
  const y = now.getFullYear();
  const m = `${now.getMonth() + 1}`.padStart(2, '0');
  const d = `${now.getDate()}`.padStart(2, '0');
  return `${y}-${m}-${d}`;
}

/** "Tuesday" / "Tuesday, 14 March" for a YYYY-MM-DD string. */
export function prettyDate(date: string, withDay = false): string {
  const parts = date.split('-').map(Number);
  const [y, m, d] = [parts[0] ?? 1970, parts[1] ?? 1, parts[2] ?? 1];
  const dt = new Date(y, m - 1, d);
  const weekday = dt.toLocaleDateString(undefined, { weekday: 'long' });
  if (!withDay) return weekday;
  return `${weekday}, ${dt.toLocaleDateString(undefined, { day: 'numeric', month: 'long' })}`;
}
