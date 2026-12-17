import Feather from '@expo/vector-icons/Feather';
import { useMemo } from 'react';
import { ScrollView, View } from 'react-native';

import { answeredPeople, prettyDate } from '../gate';
import type { Nav } from '../nav';
import { hash } from '../seed';
import { useDay, useStore } from '../store';
import { GUTTER, color, radius } from '../theme';
import type { Answer, Person } from '../types';
import { Avatar, Btn, Card, Eyebrow, Hairline, NameLine, T, TopBar, st } from '../ui';

/** 16 bars, same shape every time for the same recording. */
function Waveform({ seed }: { seed: string }) {
  const bars = useMemo(() => {
    const h = hash(seed);
    return Array.from({ length: 16 }, (_, i) => 6 + ((h >>> (i % 24)) % 17));
  }, [seed]);
  return (
    <View style={[st.row, { height: 24, alignItems: 'flex-end' }]}>
      {bars.map((b, i) => (
        <View
          key={i}
          style={{
            width: 3,
            height: b,
            borderRadius: 2,
            marginRight: 3,
            backgroundColor: color.sage,
            opacity: 0.5 + (i % 3) * 0.2,
          }}
        />
      ))}
    </View>
  );
}

function AnswerCard({ person, answer, mine }: { person: Person; answer: Answer; mine?: boolean }) {
  return (
    <Card wash={mine ? color.lavWash : undefined} style={{ marginBottom: 12 }}>
      <View style={st.row}>
        <Avatar person={person} size={36} />
        <View style={{ marginLeft: 11, flex: 1 }}>
          {mine ? (
            <T v="h1">You</T>
          ) : answer.byPhone ? (
            <View>
              <T v="h1">{person.name}</T>
              <T v="sm" dim>
                Answered by phone
              </T>
            </View>
          ) : (
            <NameLine name={person.name} relation={person.relation} />
          )}
        </View>
      </View>

      {answer.kind === 'voice' ? (
        <View style={{ marginTop: 14 }}>
          <View
            style={[
              st.row,
              {
                backgroundColor: color.sageWash,
                borderRadius: radius.md,
                paddingVertical: 10,
                paddingHorizontal: 12,
              },
            ]}
          >
            <Feather name="play" size={14} color={color.sage} />
            <View style={{ width: 10 }} />
            <Waveform seed={answer.id} />
            <View style={{ flex: 1 }} />
            <T v="sm" c={color.sage}>
              {`0:${`${answer.seconds ?? 0}`.padStart(2, '0')}`}
            </T>
          </View>
          {answer.transcript ? (
            <T v="bd" style={{ marginTop: 12 }}>
              “{answer.transcript}”
            </T>
          ) : null}
          {answer.byPhone ? (
            <T v="sm" dim style={{ marginTop: 8 }}>
              He never had the app. Ours phoned him at nine and read him the question.
            </T>
          ) : null}
        </View>
      ) : (
        <T v="bd" style={{ marginTop: 12 }}>
          {answer.text}
        </T>
      )}
    </Card>
  );
}

export function Answered({ nav, questionId }: { nav: Nav; questionId: string }) {
  const { question, answers, answeredIds, loading } = useDay(questionId);
  const audience = useStore((s) => s.audience);
  const people = useStore((s) => s.people);
  const meId = useStore((s) => s.meId);

  const waiting = useMemo(
    () => audience.filter((p) => !answeredIds.includes(p.id)),
    [audience, answeredIds],
  );
  const answered = useMemo(() => answeredPeople(audience, answeredIds), [audience, answeredIds]);
  const about = useMemo(
    () => people.find((p) => p.id === question?.aboutId),
    [people, question?.aboutId],
  );

  if (!question) {
    return (
      <View style={st.screen}>
        <TopBar onBack={nav.pop} />
        {loading ? null : (
          <T v="bd" dim center style={{ paddingTop: 40 }}>
            That day could not be loaded.
          </T>
        )}
      </View>
    );
  }

  // The gate is shut — the words genuinely aren't here.
  if (answers === null) {
    return (
      <View style={st.screen}>
        <TopBar onBack={nav.pop} title={prettyDate(question.date)} />
        <View style={{ paddingHorizontal: GUTTER, paddingTop: 20 }}>
          <T v="d2">{question.text}</T>
          <View style={{ height: 18 }} />
          <Card wash={color.lavWash}>
            <T v="h1" c={color.lavDeep}>
              You didn't answer this one
            </T>
            <T v="sm" dim style={{ marginTop: 4 }}>
              Nothing happened, and nothing is lost — but the answers stay closed.
            </T>
          </Card>
          <View style={{ height: 16 }} />
          <Btn label="Back" kind="quiet" onPress={nav.pop} />
        </View>
      </View>
    );
  }

  const mine = answers.find((a) => a.personId === meId);
  const me = people.find((p) => p.id === meId);
  const rest = answers.filter((a) => a.personId !== meId);

  return (
    <View style={st.screen}>
      <TopBar onBack={nav.pop} title={prettyDate(question.date)} />
      <ScrollView
        style={{ flex: 1 }}
        contentContainerStyle={{ paddingBottom: 32 }}
        showsVerticalScrollIndicator={false}
      >
        <View style={{ paddingHorizontal: GUTTER, paddingTop: 6 }}>
          <Eyebrow c={color.lav}>
            {prettyDate(question.date)} · {answered.length} of {audience.length} answered
          </Eyebrow>
          <View style={{ height: 10 }} />
          <T v="d2">{question.text}</T>
        </View>

        <View style={{ paddingHorizontal: GUTTER, paddingTop: 20 }}>
          {mine && me ? <AnswerCard person={me} answer={mine} mine /> : null}

          {rest.map((a) => {
            const person = people.find((p) => p.id === a.personId);
            return person ? <AnswerCard key={a.id} person={person} answer={a} /> : null;
          })}

          {waiting.length ? (
            <>
              <Hairline style={{ marginVertical: 6 }} />
              <T v="sm" c={color.inkLine} style={{ paddingVertical: 12 }}>
                {waiting.map((p) => p.name).join(', ')}{' '}
                {waiting.length === 1 ? "hasn't" : "haven't"} answered. Nothing happens.
              </T>
            </>
          ) : null}

          <View style={{ height: 6 }} />
          <Card>
            <View style={st.row}>
              <Feather name="bookmark" size={15} color={color.ink2} />
              <T v="sm" dim style={{ marginLeft: 9, flex: 1 }}>
                Filed to {about ? `${about.name}'s page and ` : ''}Our Story
              </T>
            </View>
          </Card>
        </View>
      </ScrollView>
    </View>
  );
}
