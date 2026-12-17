import Feather from '@expo/vector-icons/Feather';
import { useMemo, useState } from 'react';
import {
  KeyboardAvoidingView,
  Platform,
  Pressable,
  ScrollView,
  TextInput,
  View,
} from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

import { answeredPeople, prettyDate } from '../gate';
import type { Nav } from '../nav';
import { useGate, useStore } from '../store';
import { GUTTER, color, family, fontsOk, radius } from '../theme';
import { Avatar, Btn, Card, Eyebrow, T, TopBar, VeiledCard, st } from '../ui';

/** "Mom", "Mom and Dad", "Mom, Dad and Rosa". */
function names(people: readonly { name: string }[]): string {
  const n = people.map((p) => p.name);
  if (n.length <= 1) return n[0] ?? '';
  return `${n.slice(0, -1).join(', ')} and ${n[n.length - 1]}`;
}

export function Today({ nav }: { nav: Nav }) {
  const insets = useSafeAreaInsets();
  const gate = useGate();
  const audience = useStore((s) => s.audience);
  const answeredIds = useStore((s) => s.answeredIds);
  const answer = useStore((s) => s.answer);
  const meId = useStore((s) => s.meId);
  const [draft, setDraft] = useState('');
  const [sending, setSending] = useState(false);

  const others = useMemo(
    () => answeredPeople(audience, answeredIds).filter((p) => p.id !== meId),
    [audience, answeredIds, meId],
  );
  // You're obviously one of the people who hasn't answered — that's why you're
  // on this screen. Naming yourself in the waiting list reads as a scold.
  const othersWaiting = useMemo(
    () => (gate ? gate.waiting.filter((p) => p.id !== meId) : []),
    [gate, meId],
  );

  if (!gate) return <View style={st.screen} />;

  const send = async () => {
    setSending(true);
    try {
      await answer(draft);
      setDraft('');
      nav.replace({ k: 'answered', questionId: gate.question.id });
    } finally {
      setSending(false);
    }
  };

  return (
    <KeyboardAvoidingView
      style={{ flex: 1 }}
      behavior={Platform.OS === 'ios' ? 'padding' : undefined}
      keyboardVerticalOffset={0}
    >
      <TopBar onBack={nav.pop} title="One thing" />
      <ScrollView
        style={{ flex: 1 }}
        contentContainerStyle={{ paddingBottom: 24 }}
        keyboardShouldPersistTaps="handled"
        showsVerticalScrollIndicator={false}
      >
        <View style={{ paddingHorizontal: GUTTER, paddingTop: 6 }}>
          <Eyebrow c={color.lav}>{prettyDate(gate.question.date)} · 9:00 am</Eyebrow>
          <View style={{ height: 10 }} />
          <T v="d1">{gate.question.text}</T>
        </View>

        {/* who's in */}
        <View style={{ paddingHorizontal: GUTTER, paddingTop: 20 }}>
          <View style={st.row}>
            {audience.map((p) => (
              <View key={p.id} style={{ marginRight: 8 }}>
                <Avatar person={p} size={40} dim={!answeredIds.includes(p.id)} />
              </View>
            ))}
          </View>
          <View style={{ height: 12 }} />
          <T v="sm" dim>
            {gate.answered} of {gate.total} have answered
            {othersWaiting.length ? ` · waiting on ${names(othersWaiting)}` : ''}
          </T>
        </View>

        {/* the lock */}
        <View style={{ paddingHorizontal: GUTTER, paddingTop: 18 }}>
          <Card wash={color.lavWash}>
            <View style={[st.row, { alignItems: 'flex-start' }]}>
              <Feather name="lock" size={16} color={color.lav} style={{ marginTop: 3 }} />
              <View style={{ marginLeft: 10, flex: 1 }}>
                <T v="h1" c={color.lavDeep}>
                  Answer to read the rest
                </T>
                <T v="sm" c={color.ink2} style={{ marginTop: 2 }}>
                  Their words aren't on this phone yet. They arrive when yours does.
                </T>
              </View>
            </View>
          </Card>
        </View>

        {/* shapes, not words */}
        <View style={{ paddingHorizontal: GUTTER, paddingTop: 16 }}>
          {others.map((p) => (
            <View key={p.id} style={{ marginBottom: 12 }}>
              <VeiledCard person={p} bars={p.phoneOnly ? 1 : 2} />
            </View>
          ))}
          {others.length === 0 ? (
            <T v="sm" dim center>
              Nobody has answered yet today. You can go first.
            </T>
          ) : null}
        </View>
      </ScrollView>

      {/* the foot: compose, or — once you're through — the way to the reveal */}
      <View
        style={{
          paddingHorizontal: GUTTER,
          paddingTop: 12,
          paddingBottom: Math.max(insets.bottom, 14),
          backgroundColor: color.ivory,
          borderTopWidth: 1,
          borderTopColor: color.hairline,
        }}
      >
        {gate.open ? (
          <>
            <Btn
              label="See what everyone said"
              onPress={() => nav.replace({ k: 'answered', questionId: gate.question.id })}
            />
            <View style={{ height: 8 }} />
            <T v="sm" center dim>
              You answered this one. Nothing left to do today.
            </T>
          </>
        ) : (
          <>
            <TextInput
              value={draft}
              onChangeText={setDraft}
              multiline
              placeholder="Say it however it comes out…"
              placeholderTextColor={color.inkLine}
              style={{
                minHeight: 54,
                maxHeight: 140,
                backgroundColor: color.surface,
                borderRadius: radius.md,
                borderWidth: 1,
                borderColor: color.hairline,
                paddingHorizontal: 14,
                paddingTop: 12,
                paddingBottom: 12,
                fontSize: 15,
                lineHeight: 21,
                color: color.ink,
                ...(fontsOk ? { fontFamily: family.ui } : {}),
              }}
            />
            <View style={{ height: 10 }} />
            <Btn
              label={sending ? 'Sending…' : 'Answer'}
              onPress={() => void send()}
              disabled={sending || draft.trim().length === 0}
            />
            <View style={{ height: 8 }} />
            <Pressable onPress={nav.pop} hitSlop={8}>
              <T v="sm" center dim>
                No streaks. Miss a day and nothing happens.
              </T>
            </Pressable>
          </>
        )}
      </View>
    </KeyboardAvoidingView>
  );
}
