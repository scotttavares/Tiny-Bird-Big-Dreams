import Feather from '@expo/vector-icons/Feather';
import { LinearGradient } from 'expo-linear-gradient';
import type { ReactNode } from 'react';
import {
  Image,
  Pressable,
  type StyleProp,
  StyleSheet,
  Text,
  type TextStyle,
  View,
  type ViewStyle,
} from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

import {
  GUTTER,
  type Tone,
  type Variant,
  color,
  family,
  fontsOk,
  keyGradient,
  radius,
  shadow,
  text as scale,
  tone as toneMap,
  variantFamily,
} from './theme';
import type { Person } from './types';

// --- text -------------------------------------------------------------------

export function T({
  v = 'bd',
  c,
  dim,
  center,
  upper,
  style,
  children,
  numberOfLines,
}: {
  v?: Variant;
  c?: string;
  dim?: boolean;
  center?: boolean;
  upper?: boolean;
  style?: StyleProp<TextStyle>;
  children?: ReactNode;
  numberOfLines?: number;
}) {
  // fontFamily is applied here, not in a StyleSheet, so a failed font load
  // degrades to the system face instead of rendering nothing.
  const fam = fontsOk ? family[variantFamily[v]] : undefined;
  return (
    <Text
      numberOfLines={numberOfLines}
      style={[
        scale[v],
        { color: c ?? (dim ? color.ink2 : color.ink) },
        fam ? { fontFamily: fam } : null,
        center ? { textAlign: 'center' } : null,
        upper || v === 'mt' ? { textTransform: 'uppercase' } : null,
        style,
      ]}
    >
      {children}
    </Text>
  );
}

export function Eyebrow({ children, c }: { children: ReactNode; c?: string }) {
  return (
    <T v="mt" c={c ?? color.ink2} style={st.eyebrow}>
      {children}
    </T>
  );
}

// --- surfaces ---------------------------------------------------------------

export function Card({
  children,
  style,
  lift,
  wash,
}: {
  children: ReactNode;
  style?: StyleProp<ViewStyle>;
  lift?: boolean;
  wash?: string;
}) {
  return (
    <View
      style={[
        st.card,
        wash ? { backgroundColor: wash, borderColor: 'transparent' } : null,
        lift ? shadow.e2 : shadow.e1,
        style,
      ]}
    >
      {children}
    </View>
  );
}

export function Hairline({ style }: { style?: StyleProp<ViewStyle> }) {
  return <View style={[st.hairline, style]} />;
}

export function Section({
  title,
  more,
  onMore,
}: {
  title: string;
  more?: string;
  onMore?: () => void;
}) {
  return (
    <View style={st.section}>
      <Eyebrow>{title}</Eyebrow>
      {more ? (
        <Pressable onPress={onMore} hitSlop={10}>
          <T v="sm" c={color.lav}>
            {more}
          </T>
        </Pressable>
      ) : null}
    </View>
  );
}

// --- people -----------------------------------------------------------------

/**
 * The line under a name. People call their mother "Mom" and file her under
 * "Mom", so the subtitle would read back the name it sits beneath — drop it
 * rather than print it twice.
 */
export function sub(name: string, relation: string): string {
  return relation.trim().toLowerCase() === name.trim().toLowerCase() ? '' : relation;
}

/** Name with its subtitle, or just the name when the subtitle repeats it. */
export function NameLine({
  name,
  relation,
  v = 'h1',
}: {
  name: string;
  relation: string;
  v?: Variant;
}) {
  const s = sub(name, relation);
  return (
    <View>
      <T v={v}>{name}</T>
      {s ? (
        <T v="sm" dim>
          {s}
        </T>
      ) : null}
    </View>
  );
}

export function Avatar({
  person,
  size = 44,
  ring,
  dim,
}: {
  person: Person;
  size?: number;
  ring?: boolean;
  dim?: boolean;
}) {
  const t = toneMap[person.tone as Tone];
  const box: ViewStyle = {
    width: size,
    height: size,
    borderRadius: size / 2,
    backgroundColor: t.wash,
    alignItems: 'center',
    justifyContent: 'center',
    overflow: 'hidden',
  };
  return (
    <View
      style={[
        ring ? { padding: 2, borderRadius: (size + 4) / 2, backgroundColor: color.surface } : null,
        dim ? { opacity: 0.45 } : null,
      ]}
    >
      <View style={box}>
        {person.face ? (
          <Image source={person.face} style={{ width: size, height: size }} resizeMode="cover" />
        ) : (
          <T v={size >= 56 ? 'sh' : 'sm'} c={t.fg}>
            {person.initials}
          </T>
        )}
      </View>
    </View>
  );
}

/** Overlapping faces, as on Welcome and Home. */
export function FaceStack({
  people,
  size = 32,
  max = 6,
}: {
  people: readonly Person[];
  size?: number;
  max?: number;
}) {
  const shown = people.slice(0, max);
  return (
    <View style={st.row}>
      {shown.map((p, i) => (
        <View key={p.id} style={i === 0 ? null : { marginLeft: -size * 0.3 }}>
          <Avatar person={p} size={size} ring />
        </View>
      ))}
    </View>
  );
}

// --- actions ----------------------------------------------------------------

export function Btn({
  label,
  onPress,
  kind = 'key',
  disabled,
  style,
}: {
  label: string;
  onPress?: () => void;
  kind?: 'key' | 'quiet' | 'sm';
  disabled?: boolean;
  style?: StyleProp<ViewStyle>;
}) {
  const height = kind === 'sm' ? 38 : 48;
  const inner = (
    <T v={kind === 'sm' ? 'sm' : 'h1'} c={kind === 'key' ? color.white : color.ink} center>
      {label}
    </T>
  );
  if (kind === 'key') {
    return (
      <Pressable onPress={disabled ? undefined : onPress} style={[{ opacity: disabled ? 0.45 : 1 }, style]}>
        <LinearGradient
          colors={[...keyGradient]}
          start={{ x: 0, y: 0 }}
          end={{ x: 1, y: 1 }}
          style={[st.btn, { height }, disabled ? null : shadow.key]}
        >
          {inner}
        </LinearGradient>
      </Pressable>
    );
  }
  return (
    <Pressable
      onPress={disabled ? undefined : onPress}
      style={[st.btn, st.btnQuiet, { height, opacity: disabled ? 0.45 : 1 }, style]}
    >
      {inner}
    </Pressable>
  );
}

export function Chip({ label, on, onPress }: { label: string; on?: boolean; onPress?: () => void }) {
  return (
    <Pressable
      onPress={onPress}
      style={[st.chip, on ? { backgroundColor: color.lav, borderColor: color.lav } : null]}
    >
      <T v="sm" c={on ? color.white : color.ink2}>
        {label}
      </T>
    </Pressable>
  );
}

// --- the gate's placeholder ---------------------------------------------------

/**
 * A card for an answer you aren't allowed to read yet.
 *
 * The library mocked this as a blurred card, but a blur means the words are
 * already on the device. They aren't, and shouldn't be: the backend withholds
 * them until you answer. So this draws the shape of an answer and nothing else.
 */
export function VeiledCard({ person, bars = 2 }: { person: Person; bars?: number }) {
  const widths = ['92%', '74%', '58%'];
  return (
    <Card style={st.veil}>
      <View style={[st.row, { marginBottom: 10 }]}>
        <Avatar person={person} size={32} dim />
        <View style={{ marginLeft: 10 }}>
          <T v="h1" dim>
            {person.name}
          </T>
        </View>
      </View>
      {Array.from({ length: bars }).map((_, i) => (
        <View key={i} style={[st.bar, { width: widths[i % widths.length] as ViewStyle['width'] }]} />
      ))}
    </Card>
  );
}

// --- chrome -------------------------------------------------------------------

export type TabKey = 'home' | 'people' | 'memories' | 'plans' | 'profile';

const TABS: { key: TabKey; label: string; icon: keyof typeof Feather.glyphMap }[] = [
  { key: 'home', label: 'Home', icon: 'home' },
  { key: 'people', label: 'People', icon: 'users' },
  { key: 'memories', label: 'Memories', icon: 'book-open' },
  { key: 'plans', label: 'Plans', icon: 'calendar' },
  { key: 'profile', label: 'Profile', icon: 'user' },
];

export function TabBar({ active, onPick }: { active: TabKey; onPick: (k: TabKey) => void }) {
  const insets = useSafeAreaInsets();
  return (
    <View style={[st.tabbar, { paddingBottom: Math.max(insets.bottom, 10) }]}>
      {TABS.map((t) => {
        const on = t.key === active;
        return (
          <Pressable key={t.key} style={st.tab} onPress={() => onPick(t.key)} hitSlop={6}>
            <Feather name={t.icon} size={21} color={on ? color.lav : color.inkLine} />
            <T v="mt" c={on ? color.lav : color.ink2} style={{ marginTop: 3 }}>
              {t.label}
            </T>
          </Pressable>
        );
      })}
    </View>
  );
}

/** Back row for a pushed screen. */
export function TopBar({ title, onBack }: { title?: string; onBack?: () => void }) {
  const insets = useSafeAreaInsets();
  return (
    <View style={[st.topbar, { paddingTop: insets.top + 6 }]}>
      {onBack ? (
        <Pressable onPress={onBack} hitSlop={12} style={st.back}>
          <Feather name="chevron-left" size={22} color={color.ink} />
        </Pressable>
      ) : (
        <View style={st.back} />
      )}
      <T v="h1" center style={{ flex: 1 }} numberOfLines={1}>
        {title ?? ''}
      </T>
      <View style={st.back} />
    </View>
  );
}

/** Ivory page. `dawn` adds the soft lavender wash from the library's --g-dawn. */
export function Screen({ children, dawn }: { children: ReactNode; dawn?: boolean }) {
  return (
    <View style={st.screen}>
      {dawn ? (
        <LinearGradient
          colors={[color.ivory, '#FAF7F7', color.ivory2]}
          locations={[0, 0.58, 1]}
          style={StyleSheet.absoluteFill}
        />
      ) : null}
      {children}
    </View>
  );
}

export const st = StyleSheet.create({
  screen: { flex: 1, backgroundColor: color.ivory },
  row: { flexDirection: 'row', alignItems: 'center' },
  card: {
    backgroundColor: color.surface,
    borderRadius: radius.lg,
    borderWidth: StyleSheet.hairlineWidth,
    borderColor: color.hairline,
    padding: 16,
  },
  hairline: { height: StyleSheet.hairlineWidth, backgroundColor: color.hairline },
  section: {
    flexDirection: 'row',
    alignItems: 'baseline',
    justifyContent: 'space-between',
    paddingHorizontal: GUTTER,
    paddingTop: 18,
    paddingBottom: 10,
  },
  eyebrow: { letterSpacing: 0.6 },
  btn: {
    borderRadius: radius.md,
    alignItems: 'center',
    justifyContent: 'center',
    paddingHorizontal: 18,
  },
  btnQuiet: {
    backgroundColor: color.surface,
    borderWidth: StyleSheet.hairlineWidth,
    borderColor: color.hairline,
  },
  chip: {
    height: 34,
    paddingHorizontal: 14,
    borderRadius: 17,
    backgroundColor: color.surface,
    borderWidth: StyleSheet.hairlineWidth,
    borderColor: color.hairline,
    alignItems: 'center',
    justifyContent: 'center',
    marginRight: 8,
  },
  veil: { backgroundColor: '#FCFBFE' },
  bar: { height: 9, borderRadius: 5, backgroundColor: color.hairline, marginBottom: 8 },
  tabbar: {
    flexDirection: 'row',
    paddingTop: 9,
    backgroundColor: 'rgba(255,255,255,0.94)',
    borderTopWidth: StyleSheet.hairlineWidth,
    borderTopColor: color.hairline,
  },
  tab: { flex: 1, alignItems: 'center' },
  topbar: {
    flexDirection: 'row',
    alignItems: 'center',
    paddingHorizontal: 8,
    paddingBottom: 8,
  },
  back: { width: 36, height: 36, alignItems: 'center', justifyContent: 'center' },
});
