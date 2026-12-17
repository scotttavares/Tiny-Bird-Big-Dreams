import { useFonts } from 'expo-font';
import * as SplashScreen from 'expo-splash-screen';
import { StatusBar } from 'expo-status-bar';
import { Component, type ReactNode, useCallback, useEffect, useMemo, useState } from 'react';
import { View } from 'react-native';
import { SafeAreaProvider } from 'react-native-safe-area-context';

import type { Nav, Route } from './src/nav';
import { Answered } from './src/screens/Answered';
import { Home } from './src/screens/Home';
import { Memories } from './src/screens/Memories';
import { People } from './src/screens/People';
import { Person } from './src/screens/Person';
import { Plans } from './src/screens/Plans';
import { Profile } from './src/screens/Profile';
import { Today } from './src/screens/Today';
import { useStore } from './src/store';
import { color, markFonts } from './src/theme';
import { Screen, T, TabBar, type TabKey, st } from './src/ui';

void SplashScreen.preventAutoHideAsync();

/** A render error shows a plain apology, not a white screen. */
class Boundary extends Component<{ children: ReactNode }, { error: Error | null }> {
  override state: { error: Error | null } = { error: null };
  static getDerivedStateFromError(error: Error) {
    return { error };
  }
  override componentDidCatch(error: Error) {
    console.error('[ours] render failed', error);
  }
  override render() {
    if (this.state.error) {
      return (
        <View style={[st.screen, { justifyContent: 'center', padding: 28 }]}>
          <T v="d3">Something broke.</T>
          <T v="sm" dim style={{ marginTop: 8 }}>
            {this.state.error.message}
          </T>
          <T v="sm" dim style={{ marginTop: 16 }}>
            Nothing you wrote is lost — it is on this phone.
          </T>
        </View>
      );
    }
    return this.props.children;
  }
}

export default function App() {
  // One require per weight, not an import from the package root: importing the
  // root pulls every weight of both families into the bundle (~2 MB of TTF).
  const [fontsLoaded, fontError] = useFonts({
    Fraunces_600SemiBold: require('@expo-google-fonts/fraunces/Fraunces_600SemiBold.ttf'),
    HankenGrotesk_400Regular: require('@expo-google-fonts/hanken-grotesk/HankenGrotesk_400Regular.ttf'),
    HankenGrotesk_500Medium: require('@expo-google-fonts/hanken-grotesk/HankenGrotesk_500Medium.ttf'),
    HankenGrotesk_600SemiBold: require('@expo-google-fonts/hanken-grotesk/HankenGrotesk_600SemiBold.ttf'),
  });
  const hydrated = useStore((s) => s.hydrated);
  const [tab, setTab] = useState<TabKey>('home');
  const [stack, setStack] = useState<Route[]>([]);

  // Set during render, not in an effect: `T` reads this while rendering, and an
  // effect would land one frame too late to pick the right face. Idempotent.
  const ready = fontsLoaded || !!fontError;
  if (ready) markFonts(!!fontsLoaded && !fontError);

  const onReady = useCallback(() => {
    void SplashScreen.hideAsync();
  }, []);

  useEffect(() => {
    if (ready && hydrated) onReady();
  }, [ready, hydrated, onReady]);

  const nav: Nav = useMemo(
    () => ({
      push: (r) => setStack((s) => [...s, r]),
      replace: (r) => setStack((s) => [...s.slice(0, -1), r]),
      pop: () => setStack((s) => s.slice(0, -1)),
      tab: (t) => {
        setStack([]);
        setTab(t);
      },
    }),
    [],
  );

  if (!ready) return null; // splash is still up

  const top = stack.length ? stack[stack.length - 1] : undefined;

  const tabScreen = () => {
    switch (tab) {
      case 'people':
        return <People nav={nav} />;
      case 'memories':
        return <Memories nav={nav} />;
      case 'plans':
        return <Plans />;
      case 'profile':
        return <Profile nav={nav} />;
      case 'home':
      default:
        return <Home nav={nav} />;
    }
  };

  const pushed = () => {
    if (!top) return null;
    switch (top.k) {
      case 'today':
        return <Today nav={nav} />;
      case 'answered':
        return <Answered nav={nav} questionId={top.questionId} />;
      case 'person':
        return <Person nav={nav} id={top.id} />;
      default:
        return null;
    }
  };

  return (
    <SafeAreaProvider>
      <Boundary>
        <Screen dawn>
          <StatusBar style="dark" backgroundColor={color.ivory} />
          {top ? (
            // A pushed screen covers the tab bar, as a sheet would.
            <View style={{ flex: 1 }}>{pushed()}</View>
          ) : (
            <>
              <View style={{ flex: 1 }}>{tabScreen()}</View>
              <TabBar active={tab} onPick={nav.tab} />
            </>
          )}
        </Screen>
      </Boundary>
    </SafeAreaProvider>
  );
}
