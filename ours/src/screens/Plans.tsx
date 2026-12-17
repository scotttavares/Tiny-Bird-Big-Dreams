import Feather from '@expo/vector-icons/Feather';
import { ScrollView, View } from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';

import { GUTTER, color } from '../theme';
import { Card, Eyebrow, T, st } from '../ui';

/**
 * Deliberately empty. Plans is designed (see Plans.dc.html in the library) but
 * not built — showing a fake birthday and two fake events would be worse than
 * saying so.
 */
const NEXT: { icon: keyof typeof Feather.glyphMap; title: string; body: string }[] = [
  {
    icon: 'gift',
    title: 'Little celebrations',
    body: 'Birthdays and anniversaries, pulled from the people you already added. Nobody types a date twice.',
  },
  {
    icon: 'calendar',
    title: "Let's make a plan",
    body: 'One tap to find the evening that works, without a group chat deciding it.',
  },
  {
    icon: 'map',
    title: 'The someday list',
    body: "Things you keep saying you'll do together. It waits, and it asks again.",
  },
];

export function Plans() {
  const insets = useSafeAreaInsets();
  return (
    <ScrollView
      style={{ flex: 1 }}
      contentContainerStyle={{ paddingTop: insets.top + 10, paddingBottom: 24 }}
      showsVerticalScrollIndicator={false}
    >
      <View style={{ paddingHorizontal: GUTTER }}>
        <T v="d1">Plans</T>
        <T v="sm" dim style={{ marginTop: 6 }}>
          Not built yet. Here is what it will be.
        </T>
      </View>

      <View style={{ paddingHorizontal: GUTTER, paddingTop: 20 }}>
        {NEXT.map((n) => (
          <Card key={n.title} style={{ marginBottom: 12 }}>
            <View style={st.row}>
              <View
                style={{
                  width: 34,
                  height: 34,
                  borderRadius: 17,
                  backgroundColor: color.amberWash,
                  alignItems: 'center',
                  justifyContent: 'center',
                }}
              >
                <Feather name={n.icon} size={16} color={color.amber} />
              </View>
              <View style={{ marginLeft: 12, flex: 1 }}>
                <T v="h1">{n.title}</T>
              </View>
            </View>
            <T v="bd" dim style={{ marginTop: 10 }}>
              {n.body}
            </T>
          </Card>
        ))}
        <Eyebrow>Shipping after the daily question works</Eyebrow>
      </View>
    </ScrollView>
  );
}
