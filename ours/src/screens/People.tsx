import Feather from '@expo/vector-icons/Feather';
import { useMemo, useState } from 'react';
import { Pressable, ScrollView, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

import type { Nav } from '../nav';
import { useStore } from '../store';
import { GUTTER, color } from '../theme';
import { Avatar, Card, Chip, Hairline, NameLine, Section, T, st } from '../ui';

const ALL = 'all';

export function People({ nav }: { nav: Nav }) {
  const insets = useSafeAreaInsets();
  const people = useStore((s) => s.people);
  const circles = useStore((s) => s.circles);
  const meId = useStore((s) => s.meId);
  const [filter, setFilter] = useState<string>(ALL);

  const shown = useMemo(
    () =>
      people.filter((p) => p.id !== meId && (filter === ALL || p.circles.includes(filter))),
    [people, meId, filter],
  );

  return (
    <ScrollView
      style={{ flex: 1 }}
      contentContainerStyle={{ paddingTop: insets.top + 10, paddingBottom: 24 }}
      showsVerticalScrollIndicator={false}
    >
      <View style={{ paddingHorizontal: GUTTER }}>
        <T v="d1">People</T>
      </View>

      {/* Filters, not walls. Narrowing the list is all they do. */}
      <ScrollView
        horizontal
        showsHorizontalScrollIndicator={false}
        contentContainerStyle={{ paddingHorizontal: GUTTER, paddingTop: 16 }}
      >
        <Chip label="Everyone" on={filter === ALL} onPress={() => setFilter(ALL)} />
        {circles.map((c) => (
          <Chip key={c.id} label={c.name} on={filter === c.id} onPress={() => setFilter(c.id)} />
        ))}
      </ScrollView>

      <Section title={`${shown.length} ${shown.length === 1 ? 'person' : 'people'}`} />
      <View style={{ paddingHorizontal: GUTTER }}>
        <Card style={{ paddingVertical: 6 }}>
          {shown.map((p, i) => (
            <View key={p.id}>
              {i > 0 ? <Hairline /> : null}
              <Pressable
                onPress={() => nav.push({ k: 'person', id: p.id })}
                style={[st.row, { paddingVertical: 13 }]}
              >
                <Avatar person={p} size={44} />
                <View style={{ marginLeft: 12, flex: 1 }}>
                  <NameLine name={p.name} relation={p.relation} />
                </View>
                <Feather name="chevron-right" size={18} color={color.inkLine} />
              </Pressable>
            </View>
          ))}
          {shown.length === 0 ? (
            <T v="sm" dim center style={{ paddingVertical: 20 }}>
              Nobody in this circle yet.
            </T>
          ) : null}
        </Card>
      </View>

      <T v="sm" dim style={{ paddingHorizontal: GUTTER, paddingTop: 14 }}>
        Circles narrow this list — they don't wall anyone off. Today's question
        goes to Family.
      </T>
    </ScrollView>
  );
}
