import { ScrollView, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

import { Mark } from '../Mark';
import { prettyDate, today } from '../gate';
import type { Nav } from '../nav';
import { useGate, useMyDays, useStore } from '../store';
import { GUTTER, color, family, fontsOk } from '../theme';
import { Avatar, Btn, Card, Eyebrow, FaceStack, NameLine, Section, T, st } from '../ui';

export function Home({ nav }: { nav: Nav }) {
  const insets = useSafeAreaInsets();
  const gate = useGate();
  const people = useStore((s) => s.people);
  const audience = useStore((s) => s.audience);
  const days = useMyDays();

  return (
    <ScrollView
      style={{ flex: 1 }}
      contentContainerStyle={{ paddingTop: insets.top + 8, paddingBottom: 24 }}
      showsVerticalScrollIndicator={false}
    >
      {/* masthead */}
      <View style={[st.row, { paddingHorizontal: GUTTER, justifyContent: 'space-between' }]}>
        <View style={st.row}>
          <Mark size={25} />
          <T
            v="d3"
            style={{
              marginLeft: 9,
              fontSize: 21,
              letterSpacing: -0.3,
              ...(fontsOk ? { fontFamily: family.display } : {}),
            }}
          >
            Ours
          </T>
        </View>
        <T v="sm" dim>
          {prettyDate(today())}
        </T>
      </View>

      {/* the front door */}
      <View style={{ paddingHorizontal: GUTTER, paddingTop: 20 }}>
        <Card wash={color.lavWash} lift>
          <Eyebrow c={color.lav}>One thing, today</Eyebrow>
          <View style={{ height: 8 }} />
          <T v="d2">{gate?.question.text ?? ' '}</T>
          <View style={{ height: 16 }} />
          <View style={[st.row, { justifyContent: 'space-between' }]}>
            <FaceStack people={audience} size={30} />
            <T v="sm" dim>
              {gate ? `${gate.answered} of ${gate.total}` : ''}
            </T>
          </View>
          <View style={{ height: 16 }} />
          {gate?.open ? (
            <Btn
              label="See what everyone said"
              onPress={() => nav.push({ k: 'answered', questionId: gate.question.id })}
            />
          ) : (
            <Btn label="Answer" onPress={() => nav.push({ k: 'today' })} />
          )}
          <View style={{ height: 10 }} />
          <T v="sm" center dim>
            {gate?.open
              ? 'Filed to Our Story.'
              : 'Nobody sees an answer until they have written one.'}
          </T>
        </Card>
      </View>

      {/* our story so far — real, derived from what you've answered */}
      <Section title="Our story so far" more="Open" onMore={() => nav.tab('memories')} />
      <View style={{ paddingHorizontal: GUTTER }}>
        <Card>
          <T v="d3">
            {days.length === 0
              ? 'Nothing filed yet'
              : `${days.length} ${days.length === 1 ? 'day' : 'days'} answered`}
          </T>
          <View style={{ height: 6 }} />
          <T v="bd" dim>
            {days.length === 0
              ? 'Answer today and it starts here. One page per person, filled by the answers, not by you.'
              : 'Every answer is filed to the person it is about, and to the year.'}
          </T>
        </Card>
      </View>

      {/* the people in it */}
      <Section title="The people in it" more="All" onMore={() => nav.tab('people')} />
      <View style={{ paddingHorizontal: GUTTER }}>
        <Card>
          {people.slice(1, 4).map((p, i) => (
            <View key={p.id}>
              {i > 0 ? <View style={{ height: 14 }} /> : null}
              <View style={st.row}>
                <Avatar person={p} size={44} />
                <View style={{ marginLeft: 12, flex: 1 }}>
                  <NameLine name={p.name} relation={p.relation} />
                </View>
                <Btn
                  label="Open"
                  kind="sm"
                  onPress={() => nav.push({ k: 'person', id: p.id })}
                />
              </View>
            </View>
          ))}
        </Card>
      </View>

      <View style={{ height: 10 }} />
      <T v="sm" center dim style={{ paddingHorizontal: GUTTER, paddingTop: 10 }}>
        No feed. No likes. No streaks.
      </T>
    </ScrollView>
  );
}
