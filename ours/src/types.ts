import type { ImageSourcePropType } from 'react-native';
import type { Tone } from './theme';

export type ID = string;

/** A person in your circles. `me` is a Person too — same shape, no special case. */
export interface Person {
  id: ID;
  name: string;
  /** "Sister", "Mom", "Oldest friend" — shown under the name, never inferred. */
  relation: string;
  initials: string;
  tone: Tone;
  face?: ImageSourcePropType;
  /**
   * No smartphone. Ours phones them at 9, reads them the question, records the
   * answer, and reads back what everyone else said. They never see an app.
   */
  phoneOnly?: boolean;
  circles: ID[];
}

/** A filter over People. Not an audience boundary — see the note on the board. */
export interface Circle {
  id: ID;
  name: string;
}

export interface Question {
  id: ID;
  /** YYYY-MM-DD, local. One question per day, same question for everyone. */
  date: string;
  text: string;
  /** Who it's about, when it's about someone. Files the answers to their page. */
  aboutId?: ID;
}

export type AnswerKind = 'text' | 'voice';

export interface Answer {
  id: ID;
  questionId: ID;
  personId: ID;
  kind: AnswerKind;
  text?: string;
  /** Voice only: length in seconds, and what it says. */
  seconds?: number;
  transcript?: string;
  /** Answered down the phone, by someone who never had the app. */
  byPhone?: boolean;
  /** ISO timestamp. */
  at: string;
}

/** What Today needs to draw itself: who's in, who's out, and whether you're through. */
export interface GateState {
  question: Question;
  /** Everyone the question went to, you included. */
  total: number;
  answered: number;
  /** People who haven't answered yet. Nothing happens to them. */
  waiting: Person[];
  /** You have answered, so you may read the rest. */
  open: boolean;
  /** Your own answer, once it exists. */
  mine?: Answer;
}
