import Feather from '@expo/vector-icons/Feather';
import { useMemo } from 'react';
import { ScrollView, View } from 'react-native';

import { prettyDate } from '../gate';
import type { Nav } from '../nav';
import { usePerson, useMyDays, useStore } from '../store';
import { GUTTER, color } from '../theme';
import { Avatar, Card, Eyebrow, Section, T, TopBar, st, sub } from '../ui';

export function Person({ nav, id }: { nav: Nav; id: string }) {
  const person = usePerson(id);
  const visible = useStore((s) => s.visible);
  const question = useStore((s) => s.question);
  const days = useMyDays();

  /** What they said today, if the gate is open. Their page fills by answering. */
  const todaysAnswer = useMemo(
    () => visible?.find((a) => a.personId === id),
    [visible, id],
  );

  /** Days whose question was about this person. */
  const aboutThem = useMemo(
    () => days.filter((a) => a.questionId === question?.id && question?.aboutId === id),
    [days, question, id],
  );

  if (!person) {
    return (
      <View style={st.screen}>
        <TopBar onBack={nav.pop} />
      </View>
    );
  }

  return (
    <View style={st.screen}>
      <TopBar onBack={nav.pop} />
      <ScrollView
        style={{ flex: 1 }}
        contentContainerStyle={{ paddingBottom: 32 }}
        showsVerticalScrollIndicator={false}
      >
        <View style={{ alignItems: 'center', paddingTop: 4 }}>
          <Avatar person={person} size={96} />
          <View style={{ height: 14 }} />
          <T v="d2">{person.name}</T>
          {sub(person.name, person.relation) ? (
            <T v="sm" dim style={{ marginTop: 4 }}>
              {sub(person.name, person.relation)}
            </T>
          ) : null}
        </View>

        {person.phoneOnly ? (
          <View style={{ paddingHorizontal: GUTTER, paddingTop: 20 }}>
            <Card wash={color.sageWash}>
              <View style={st.row}>
                <Feather name="phone" size={15} color={color.sage} />
                <T v="sm" c={color.sage} style={{ marginLeft: 9, flex: 1 }}>
                  Ours phones {person.name} at nine, reads the question, and reads back
                  what everyone else said.
                </T>
              </View>
            </Card>
          </View>
        ) : null}

        <Section title="Today" />
        <View style={{ paddingHorizontal: GUTTER }}>
          <Card>
            {todaysAnswer ? (
              <>
                <Eyebrow>{question ? prettyDate(question.date) : ''}</Eyebrow>
                <T v="bd" style={{ marginTop: 8 }}>
                  {todaysAnswer.kind === 'voice'
                    ? `“${todaysAnswer.transcript ?? ''}”`
                    : todaysAnswer.text}
                </T>
              </>
            ) : (
              <T v="sm" dim>
                {visible === null
                  ? 'Answer today and their words appear here.'
                  : `${person.name} hasn't answered today. Nothing happens.`}
              </T>
            )}
          </Card>
        </View>

        <Section title="Their page" />
        <View style={{ paddingHorizontal: GUTTER }}>
          <Card>
            <T v="bd" dim>
              This page fills itself from the answers — questions about {person.name}, and
              everything {person.name} says back. {aboutThem.length > 0
                ? `${aboutThem.length} filed so far.`
                : 'Nothing filed yet.'}
            </T>
          </Card>
        </View>
      </ScrollView>
    </View>
  );
}
