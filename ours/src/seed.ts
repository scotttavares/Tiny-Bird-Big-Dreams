// The cast and the question bank.
//
// This is demo data standing in for a server. The faces are the same placeholder
// avatars the design library uses — real faces, low resolution, to be swapped for
// the user's own or properly-licensed stock before anything ships.

import type { Answer, Circle, ID, Person, Question } from './types';

export const ME: ID = 'me';

/** The circle the daily question goes to. One question, one audience, every day. */
export const DAILY_CIRCLE: ID = 'family';

export const circles: Circle[] = [
  { id: 'family', name: 'Family' },
  { id: 'cousins', name: 'The cousins' },
  { id: 'oldest', name: 'Oldest friends' },
];

export const people: Person[] = [
  {
    id: ME,
    name: 'Sam',
    relation: 'You',
    initials: 'S',
    tone: 'lav',
    face: require('../assets/faces/dev.jpg'),
    circles: ['family'],
  },
  {
    id: 'sarah',
    name: 'Sarah',
    relation: 'Sister',
    initials: 'S',
    tone: 'rose',
    face: require('../assets/faces/sarah.jpg'),
    circles: ['family'],
  },
  {
    id: 'mom',
    name: 'Mom',
    relation: 'Mom',
    initials: 'M',
    tone: 'amber',
    face: require('../assets/faces/mom.jpg'),
    circles: ['family'],
  },
  {
    id: 'dad',
    name: 'Dad',
    relation: 'Dad',
    initials: 'D',
    tone: 'blue',
    face: require('../assets/faces/dad.jpg'),
    circles: ['family'],
  },
  {
    id: 'gramps',
    name: 'Gramps',
    relation: 'Grandad · answers by phone',
    initials: 'G',
    tone: 'sage',
    face: require('../assets/faces/gramps.jpg'),
    phoneOnly: true,
    circles: ['family'],
  },
  {
    id: 'rosa',
    name: 'Aunt Rosa',
    relation: 'Aunt',
    initials: 'R',
    tone: 'rose',
    face: require('../assets/faces/rosa.jpg'),
    circles: ['family'],
  },
  {
    id: 'jordan',
    name: 'Jordan',
    relation: 'Cousin',
    initials: 'J',
    tone: 'blue',
    face: require('../assets/faces/jordan.jpg'),
    circles: ['cousins'],
  },
  {
    id: 'priya',
    name: 'Priya',
    relation: 'Oldest friend',
    initials: 'P',
    tone: 'lav',
    face: require('../assets/faces/priya.jpg'),
    circles: ['oldest'],
  },
];

/** 9am, every day, the same question for everyone. */
export const QUESTIONS: { text: string; aboutId?: ID }[] = [
  { text: "What's the first thing you remember about Dad?", aboutId: 'dad' },
  { text: 'What did our house smell like?' },
  { text: 'Who taught you something you still use every week?' },
  { text: 'What rule did we have that nobody else had?' },
  { text: 'Where were you happiest, as a kid?' },
  { text: 'What is the worst meal we ever ate together?' },
  { text: 'What did Nana always say?' },
  { text: 'What song sounds like this family?' },
  { text: "What were you scared of then that you aren't now?" },
  { text: 'Who here are you most like?' },
  { text: "What's a day you'd live again exactly as it was?" },
  { text: 'What did you want to be, at eight?' },
  { text: 'What is the kindest thing anyone here has done for you?' },
  { text: "What's a story about Mom you've never told her?", aboutId: 'mom' },
];

/** Stable 32-bit hash. Same question id always yields the same demo day. */
export function hash(s: string): number {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}

/** Days since the epoch, so the question advances once per calendar day. */
function dayIndex(date: string): number {
  const p = date.split('-').map(Number);
  const dt = Date.UTC(p[0] ?? 1970, (p[1] ?? 1) - 1, p[2] ?? 1);
  return Math.floor(dt / 86400000);
}

/** Which question a date gets. Also indexes everyone's answer to it. */
export function questionIndex(date: string): number {
  return ((dayIndex(date) % QUESTIONS.length) + QUESTIONS.length) % QUESTIONS.length;
}

export function questionFor(date: string): Question {
  const i = questionIndex(date);
  const q = QUESTIONS[i] ?? { text: QUESTIONS[0]?.text ?? '' };
  return { id: `q-${date}`, date, text: q.text, ...(q.aboutId ? { aboutId: q.aboutId } : {}) };
}

// --- the others' answers ----------------------------------------------------
// One line per person per question, in their own voice, in question order —
// not picked at random, so a day's reveal actually reads like an answer to the
// day's question. Only the Family circle is in the daily audience, so they get
// all fourteen; the others keep a short set in case the audience widens.

const LINES: Record<ID, string[]> = {
  sarah: [
    'His hands. Always a splinter in one of them.',
    'Toast and sawdust. Not a bad combination, actually.',
    'Mom. How to end a phone call without being rude.',
    'Shoes off at the door. Even in the garden. Especially in the garden.',
    "The back step at Nana's, with a bowl of something.",
    "That hotel in Wales. Dad called it beige with ambition.",
    "“You'll know when you know.” Never once elaborated.",
    'Whatever was on when Dad was driving. So: Fleetwood Mac.',
    "The dark upstairs. Now I'd pay for an hour of it.",
    'Mom, unfortunately. Same sigh and everything.',
    'The day the car broke down and we walked the last four miles.',
    'A vet. Then I met an actual animal.',
    'Rosa drove six hours to sit in a hospital corridor with me.',
    'She cried at my school play and told everyone it was hay fever.',
  ],
  mom: [
    'He was so quiet I thought he was angry. He was just listening.',
    'Bread on Sunday. The rest of the week, whatever we could manage.',
    'My mother. How to apologise properly. Took me forty years.',
    "No television until the table was cleared. I'd do it again.",
    'My grandmother\u2019s kitchen. I was allowed to be useless there.',
    'The Christmas I tried goose. We ate crisps at eleven at night.',
    '“Don\u2019t make a fuss.” She made a fuss about everything.',
    'The one your father hums and can never name.',
    'Driving. Then I drove you all everywhere for twenty years.',
    "My mother, more every year. I've stopped fighting it.",
    'An ordinary Tuesday when you were four and nothing happened.',
    'A teacher. I got two of you instead, which was harder.',
    'Your father sat up with me every night for a month and never mentioned it.',
    "I nearly didn't go to the dance where I met your father. Rosa made me.",
  ],
  dad: [
    'My own father, doing the same thing. Funny how that goes.',
    'Rain on the porch, and whatever your mother was burning.',
    'Your grandmother. Everything useful I know came from her.',
    'We answered the phone by the second ring. No idea why.',
    'The lake. Specifically the walk down to it.',
    "The goose. Let's not.",
    '“It\u2019ll keep.” She was usually right.',
    'Anything with a decent bass line and no words.',
    'Being wrong in front of people. Still working on that one.',
    'Gramps. Same silences, same jokes, thirty years apart.',
    'The day we moved in. Nothing worked and nobody minded.',
    "A pilot. I've since been on a plane.",
    "Your mother married me. That's the headline.",
    'She sold her car the year you started school. Never told you why.',
  ],
  rosa: [
    'He carried me on his shoulders at the lake and I have never felt taller.',
    'Lemons. There was always a bowl of them going soft.',
    'My brother. He taught me to drive in a car park on a Sunday.',
    'Everybody ate together or nobody ate. No exceptions, no excuses.',
    "The front seat of my father's van, going anywhere.",
    'Whatever your mother served the year she discovered aubergine.',
    "“Sit down, you're making me tired.” Every single visit.",
    'The one Nana played when she thought the house was empty.',
    'Thunder. Now I open the window for it.',
    'Your mother. We both talk through the whole film.',
    "Your parents' wedding. I have never danced like that since.",
    "A singer. I'm told I still think so.",
    'Sarah called me every Sunday for a year after Nana died.',
    "She saved every one of your drawings. There's a box. I've seen it.",
  ],
  jordan: [
    'He fixed my bike without saying a word about how I broke it.',
    'Chlorine, somehow, all year round.',
    'How to lose at cards and still be good company.',
    'Birthdays started at breakfast.',
  ],
  priya: [
    'Your dad called me “kid” until I was thirty.',
    'Your house smelled like somebody was always baking for somebody else.',
    'He taught me to parallel park. I still hear him.',
    'You had to say where you were going. Out loud. To the room.',
  ],
};

/** Gramps has no smartphone — Ours phones him at 9 and records what he says. */
const GRAMPS_VOICE: { seconds: number; transcript: string }[] = [
  { seconds: 41, transcript: 'He was a terrible singer and he never once stopped singing.' },
  { seconds: 34, transcript: "Don't rush it. Bread knows." },
  { seconds: 38, transcript: 'My father. How to sharpen a knife and how to leave an argument.' },
  { seconds: 28, transcript: 'We had one good chair and it was nobody\u2019s.' },
  { seconds: 52, transcript: 'I remember the walk down to the water more than the water.' },
  { seconds: 31, transcript: "There was a fish. That's all I'll say about the fish." },
  { seconds: 44, transcript: 'She\u2019d say, well, we\u2019re all still here. And we were.' },
  { seconds: 36, transcript: "Whatever they played at the dances. I couldn't tell you a name." },
  { seconds: 47, transcript: 'The sea. I got into it at seventy-one and I was fine.' },
  { seconds: 33, transcript: "My brother. Though he'd have hated hearing that." },
  { seconds: 55, transcript: 'The day the three of them were small and all asleep at once.' },
  { seconds: 39, transcript: 'I wanted to drive a train. I drove a bus. Close enough.' },
  { seconds: 42, transcript: 'Your grandmother put up with me. That covers most of it.' },
  { seconds: 49, transcript: 'She wrote to me every week the year I was in hospital. Every week.' },
];

function at(date: string, minute: number): string {
  return `${date}T09:${`${minute % 60}`.padStart(2, '0')}:00.000Z`;
}

/**
 * Everyone else's answers for a question. Deterministic, so the reveal is the
 * same whenever you open it — and so the gate can be tested without a server.
 * Who gets left waiting rotates with the question, because somebody missing a
 * day is the point, not an accident.
 */
export function othersFor(question: Question, audience: readonly Person[]): Answer[] {
  const others = audience.filter((p) => p.id !== ME);
  if (!others.length) return [];
  const qi = questionIndex(question.date);
  const waitingId = others[hash(question.id) % others.length]?.id;

  const out: Answer[] = [];
  others.forEach((p, i) => {
    if (p.id === waitingId) return; // left waiting today, and nothing happens
    if (p.phoneOnly) {
      const v = GRAMPS_VOICE[qi % GRAMPS_VOICE.length];
      if (v) {
        out.push({
          id: `${question.id}:${p.id}`,
          questionId: question.id,
          personId: p.id,
          kind: 'voice',
          seconds: v.seconds,
          transcript: v.transcript,
          byPhone: true,
          at: at(question.date, 12 + i * 9),
        });
      }
      return;
    }
    const lines = LINES[p.id] ?? [];
    const line = lines.length ? lines[qi % lines.length] : undefined;
    if (line) {
      out.push({
        id: `${question.id}:${p.id}`,
        questionId: question.id,
        personId: p.id,
        kind: 'text',
        text: line,
        at: at(question.date, 7 + i * 11),
      });
    }
  });
  return out;
}
