// Design tokens, ported straight from the Ours design library (project/ours.css).
// Every colour pair below was contrast-checked against ivory by hand; the ratios
// in the comments are the measured values, so don't nudge a hex without redoing
// the maths.

export const color = {
  ivory: '#FBF9F6',
  ivory2: '#F3F0F8',
  surface: '#FFFFFF',
  hairline: '#E7E3EE',

  ink: '#2B2733', //      13.9:1 on ivory
  ink2: '#6A6477', //      5.4:1 on ivory
  inkLine: '#9A94A8', //   2.8:1 — NON-TEXT only (rules, dividers, inactive glyphs)

  lav: '#5B4BC4', //       6.2:1
  lavDeep: '#46389B',
  blue: '#3E6FA8', //      4.9:1
  amber: '#A8620C', //     4.5:1
  rose: '#B03A62', //      5.5:1
  sage: '#3F7A5E', //      4.8:1

  lavWash: '#F0EDFB',
  blueWash: '#ECF1F8',
  amberWash: '#FAF1E4',
  roseWash: '#FAEDF1',
  sageWash: '#ECF4EF',

  white: '#FFFFFF',
} as const;

export type Tone = 'lav' | 'blue' | 'amber' | 'rose' | 'sage';

/** Accent + wash pair for a tone, for chips, icons and person placeholders. */
export const tone: Record<Tone, { fg: string; wash: string }> = {
  lav: { fg: color.lav, wash: color.lavWash },
  blue: { fg: color.blue, wash: color.blueWash },
  amber: { fg: color.amber, wash: color.amberWash },
  rose: { fg: color.rose, wash: color.roseWash },
  sage: { fg: color.sage, wash: color.sageWash },
};

/** --g-key: the one gradient that carries an action. */
export const keyGradient = [color.lav, color.blue] as const;

/** The dark payoff card on Our Story. White is 5.66:1 at the lightest stop. */
export const yearGradient = ['#3A2E84', '#4D3EAE', '#6A55C4'] as const;

export const radius = { sm: 10, md: 14, lg: 20, xl: 28 } as const;

/** Elevation, flattened for React Native (iOS shadow + Android elevation). */
export const shadow = {
  e1: {
    shadowColor: '#2B2733',
    shadowOpacity: 0.05,
    shadowRadius: 10,
    shadowOffset: { width: 0, height: 2 },
    elevation: 1,
  },
  e2: {
    shadowColor: '#2B2733',
    shadowOpacity: 0.08,
    shadowRadius: 18,
    shadowOffset: { width: 0, height: 6 },
    elevation: 3,
  },
  key: {
    shadowColor: '#46389B',
    shadowOpacity: 0.24,
    shadowRadius: 16,
    shadowOffset: { width: 0, height: 6 },
    elevation: 4,
  },
} as const;

// --- type -------------------------------------------------------------------
// Fonts load at boot; until they do (or if they fail) we fall back to the system
// face rather than blocking or crashing. `T` in ui.tsx reads `fontsOk` at render
// time, which is why no fontFamily appears in any StyleSheet.

export let fontsOk = false;
export function markFonts(ok: boolean): void {
  fontsOk = ok;
}

export const family = {
  display: 'Fraunces_600SemiBold',
  ui: 'HankenGrotesk_400Regular',
  uiMed: 'HankenGrotesk_500Medium',
  uiSemi: 'HankenGrotesk_600SemiBold',
} as const;

export type Variant = 'd1' | 'd2' | 'd3' | 'pt' | 'sh' | 'h1' | 'bd' | 'sm' | 'mt';

/** Which face each variant wants. Display = Fraunces, everything else = Hanken. */
export const variantFamily: Record<Variant, keyof typeof family> = {
  d1: 'display',
  d2: 'display',
  d3: 'display',
  pt: 'uiMed',
  sh: 'uiSemi',
  h1: 'uiSemi',
  bd: 'ui',
  sm: 'ui',
  mt: 'uiSemi',
};

/** Size/leading/tracking per variant, matching the library's scale exactly. */
export const text: Record<Variant, { fontSize: number; lineHeight: number; letterSpacing: number }> = {
  d1: { fontSize: 30, lineHeight: 34, letterSpacing: -0.5 },
  d2: { fontSize: 24, lineHeight: 29, letterSpacing: -0.4 },
  d3: { fontSize: 19, lineHeight: 25, letterSpacing: -0.2 },
  pt: { fontSize: 24, lineHeight: 28, letterSpacing: -0.3 },
  sh: { fontSize: 19, lineHeight: 24, letterSpacing: -0.2 },
  h1: { fontSize: 17, lineHeight: 22, letterSpacing: -0.1 },
  bd: { fontSize: 15, lineHeight: 21, letterSpacing: 0 },
  sm: { fontSize: 13, lineHeight: 18, letterSpacing: 0 },
  mt: { fontSize: 11, lineHeight: 14, letterSpacing: 0.6 },
};

export const space = { xs: 4, sm: 8, md: 12, lg: 16, xl: 20, xxl: 28 } as const;

/** Gutter used by every screen, so nothing drifts off the 20px grid. */
export const GUTTER = 20;
