import Svg, { Circle, Defs, LinearGradient, Stop } from 'react-native-svg';

import { color } from './theme';

/**
 * The Ours mark: three circles sharing one centre — several people, one thing
 * held in common. Geometry is the design library's, scaled from a 28×25 box.
 */
export function Mark({ size = 25 }: { size?: number }) {
  const w = size;
  const h = (size / 28) * 25;
  return (
    <Svg width={w} height={h} viewBox="0 0 28 25" fill="none">
      <Defs>
        <LinearGradient id="oursMark" x1="2" y1="1" x2="26" y2="24" gradientUnits="userSpaceOnUse">
          <Stop stopColor={color.lav} />
          <Stop offset="1" stopColor={color.blue} />
        </LinearGradient>
      </Defs>
      <Circle cx="14" cy="8.25" r="7" stroke="url(#oursMark)" strokeWidth="2.2" />
      <Circle cx="9.45" cy="16.13" r="7" stroke="url(#oursMark)" strokeWidth="2.2" />
      <Circle cx="18.55" cy="16.13" r="7" stroke="url(#oursMark)" strokeWidth="2.2" />
      <Circle cx="14" cy="13.5" r="1.9" fill="url(#oursMark)" />
    </Svg>
  );
}
