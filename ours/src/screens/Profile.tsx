import Feather from '@expo/vector-icons/Feather';
import { Alert, Pressable, ScrollView, Share, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

import { prettyDate } from '../gate';
import type { Nav } from '../nav';
import { questionFor } from '../seed';
import { useMyDays, useStore } from '../store';
import { GUTTER, color } from '../theme';
import { Avatar, Card, Hairline, Section, T, st } from '../ui';

function Row({
  label,
  value,
  onPress,
  last,
}: {
  label: string;
  value?: string;
  onPress?: () => void;
  last?: boolean;
}) {
  return (
    <View>
      <Pressable onPress={onPress} style={[st.row, { paddingVertical: 14 }]}>
        <T v="bd" style={{ flex: 1 }}>
          {label}
        </T>
        {value ? (
          <T v="sm" dim style={{ marginRight: 8 }}>
            {value}
          </T>
        ) : null}
        {onPress ? <Feather name="chevron-right" size={17} color={color.inkLine} /> : null}
      </Pressable>
      {last ? null : <Hairline />}
    </View>
  );
}

export function Profile({ nav }: { nav: Nav }) {
  const insets = useSafeAreaInsets();
  const people = useStore((s) => s.people);
  const meId = useStore((s) => s.meId);
  const questionHour = useStore((s) => s.questionHour);
  const reset = useStore((s) => s.reset);
  const days = useMyDays();
  const me = people.find((p) => p.id === meId);

  /** Everything you've written, as plain text. Free, always, no account needed. */
  const exportAll = async () => {
    const body = days
      .map((a) => {
        const date = a.questionId.replace(/^q-/, '');
        return `${prettyDate(date, true)}\n${questionFor(date).text}\n${a.text ?? ''}\n`;
      })
      .join('\n');
    await Share.share({
      message: body || 'Nothing answered yet.',
      title: 'Ours — everything you have written',
    });
  };

  const confirmReset = () => {
    Alert.alert(
      'Delete your answers?',
      'This removes everything you have written on this phone. Export first if you want to keep it.',
      [
        { text: 'Cancel', style: 'cancel' },
        { text: 'Delete', style: 'destructive', onPress: () => void reset() },
      ],
    );
  };

  return (
    <ScrollView
      style={{ flex: 1 }}
      contentContainerStyle={{ paddingTop: insets.top + 10, paddingBottom: 24 }}
      showsVerticalScrollIndicator={false}
    >
      <View style={{ alignItems: 'center' }}>
        {me ? <Avatar person={me} size={96} /> : null}
        <View style={{ height: 14 }} />
        <T v="d2">{me?.name ?? ''}</T>
        <T v="sm" dim style={{ marginTop: 4 }}>
          {days.length} {days.length === 1 ? 'day' : 'days'} answered
        </T>
      </View>

      <Section title="Ours" />
      <View style={{ paddingHorizontal: GUTTER }}>
        <Card style={{ paddingVertical: 0 }}>
          <Row
            label="The daily question"
            value={`${questionHour}:00 am`}
            onPress={() => nav.push({ k: 'today' })}
          />
          <Row label="Your circles" onPress={() => nav.tab('people')} />
          <Row label="Who sees what" value="Everyone who answers" />
          <Row label="Export everything" value="Always free" onPress={() => void exportAll()} last />
        </Card>
      </View>

      <Section title="If something happens to me" />
      <View style={{ paddingHorizontal: GUTTER }}>
        <Card>
          <T v="bd">
            Nothing locks. What you write stays yours to take out, today and in thirty
            years.
          </T>
          <View style={{ height: 12 }} />
          {[
            'Nothing locks behind a subscription',
            'Yours to take, any time, free',
            'Not training data',
            'If we disappear, you keep the file',
          ].map((p) => (
            <View key={p} style={[st.row, { marginTop: 8 }]}>
              <Feather name="check" size={14} color={color.sage} />
              <T v="sm" dim style={{ marginLeft: 9, flex: 1 }}>
                {p}
              </T>
            </View>
          ))}
        </Card>
        <T v="sm" dim style={{ paddingTop: 12 }}>
          Naming who keeps all this after you needs accounts, which this build doesn't
          have yet.
        </T>
      </View>

      <Section title="This device" />
      <View style={{ paddingHorizontal: GUTTER }}>
        <Card style={{ paddingVertical: 0 }}>
          <Row label="Delete my answers" onPress={confirmReset} last />
        </Card>
        <T v="sm" dim style={{ paddingTop: 12 }}>
          This build keeps everything on the phone. No account, no server, nothing sent
          anywhere.
        </T>
      </View>
    </ScrollView>
  );
}
