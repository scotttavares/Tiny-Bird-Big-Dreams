import Feather from '@expo/vector-icons/Feather';
import { Pressable, ScrollView, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

import { prettyDate } from '../gate';
import type { Nav } from '../nav';
import { questionFor } from '../seed';
import { useMyDays } from '../store';
import { GUTTER, color } from '../theme';
import { Card, Hairline, Section, T, st } from '../ui';

export function Memories({ nav }: { nav: Nav }) {
  const insets = useSafeAreaInsets();
  const days = useMyDays();

  return (
    <ScrollView
      style={{ flex: 1 }}
      contentContainerStyle={{ paddingTop: insets.top + 10, paddingBottom: 24 }}
      showsVerticalScrollIndicator={false}
    >
      <View style={{ paddingHorizontal: GUTTER }}>
        <T v="d1">Our story</T>
        <T v="sm" dim style={{ marginTop: 6 }}>
          Every day you answered, and everything that came back.
        </T>
      </View>

      <Section title={`${days.length} ${days.length === 1 ? 'day' : 'days'}`} />
      <View style={{ paddingHorizontal: GUTTER }}>
        {days.length === 0 ? (
          <Card>
            <T v="bd" dim>
              Nothing yet. Answer today's question and this fills in by itself — no
              albums to make, no captions to write.
            </T>
          </Card>
        ) : (
          <Card style={{ paddingVertical: 6 }}>
            {days.map((a, i) => {
              const date = a.questionId.replace(/^q-/, '');
              const q = questionFor(date);
              return (
                <View key={a.id}>
                  {i > 0 ? <Hairline /> : null}
                  <Pressable
                    onPress={() => nav.push({ k: 'answered', questionId: a.questionId })}
                    style={[st.row, { paddingVertical: 14 }]}
                  >
                    <View style={{ flex: 1, paddingRight: 10 }}>
                      <T v="sm" c={color.lav}>
                        {prettyDate(date, true)}
                      </T>
                      <T v="h1" style={{ marginTop: 3 }} numberOfLines={2}>
                        {q.text}
                      </T>
                    </View>
                    <Feather name="chevron-right" size={18} color={color.inkLine} />
                  </Pressable>
                </View>
              );
            })}
          </Card>
        )}
      </View>

      <T v="sm" dim style={{ paddingHorizontal: GUTTER, paddingTop: 14 }}>
        At the end of the year this becomes a book. Nothing here is locked —
        export it any time, free.
      </T>
    </ScrollView>
  );
}
