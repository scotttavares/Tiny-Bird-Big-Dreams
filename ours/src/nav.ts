import type { TabKey } from './ui';
import type { ID } from './types';

/** Screens pushed on top of a tab. Tabs themselves are not routes. */
export type Route =
  | { k: 'today' }
  | { k: 'answered'; questionId: ID }
  | { k: 'person'; id: ID };

export interface Nav {
  push: (r: Route) => void;
  /** Swap the top of the stack — answering replaces Today with the reveal, so
   *  going back lands on Home rather than on the question you just answered. */
  replace: (r: Route) => void;
  pop: () => void;
  tab: (t: TabKey) => void;
}
