// The colour schemes of the comparison page. "now" is today's app, read from
// app/lib/src/design.dart, so that new icons and layouts can be tried on it.
const SCHEMES = {
  now: {
    name: 'Today',
    light: {
      paper: '#FAF9FD', wash: 'linear-gradient(180deg,#FFFFFF 0%,#F3EFFF 48%,#CAB7FF 100%)',
      surface: '#FFFFFF', soft: '#F0F2F8', rail: '#F0EDFA', ink: '#2A224F', muted: '#54506B',
      line: '#E8E4F4', accent: '#5B3BB3', onAccent: '#FFFFFF', tint: '#F3EFFF',
      panel: '#5B3BB3', onPanel: '#FFFFFF',
      good: '#007A58', goodSoft: '#E9F9F2', bad: '#BE363D', badSoft: '#FFF1F1',
      warn: '#A35409', warnSoft: '#FFF4EC', dotOn: '#009466', dotOff: '#E13949',
      logoA: '#6A44D6', logoB: '#C24BB0',
    },
    dark: {
      paper: '#151421', wash: 'linear-gradient(180deg,#151421 0%,#201B33 48%,#3C2A62 100%)',
      surface: '#222131', soft: '#39334D', rail: '#1B1A2A', ink: '#F7F5FF', muted: '#BBB8CF',
      line: '#413D55', accent: '#C2ABFF', onAccent: '#21163C', tint: '#382D55',
      panel: '#6947BB', onPanel: '#FFFFFF',
      good: '#68E1B4', goodSoft: '#18382F', bad: '#FF989F', badSoft: '#462633',
      warn: '#FFCA87', warnSoft: '#402D25', dotOn: '#4FD7A5', dotOff: '#FF818E',
      logoA: '#6A44D6', logoB: '#C24BB0',
    },
  },
  iris: {
    name: 'Iris',
    light: {
      paper: '#F6F6F9', wash: 'linear-gradient(180deg,#FAFAFC,#F0F0F6)',
      surface: '#FFFFFF', soft: '#EDEDF3', rail: '#EAEAF2', ink: '#1A1929', muted: '#52526A',
      line: '#E1E1EB', accent: '#5540C4', onAccent: '#FFFFFF', tint: '#ECE9FF',
      panel: '#5540C4', onPanel: '#FFFFFF',
      good: '#087A55', goodSoft: '#E3F6EE', bad: '#BF3440', badSoft: '#FDEBEC',
      warn: '#98570A', warnSoft: '#FFF2DD', dotOn: '#0FA06A', dotOff: '#E0434F',
      logoA: '#6E58E0', logoB: '#3A2A96',
    },
    dark: {
      paper: '#111117', wash: 'linear-gradient(180deg,#16161F,#111117)',
      surface: '#1B1B25', soft: '#282836', rail: '#15151D', ink: '#F3F3F9', muted: '#AFAFC3',
      line: '#303044', accent: '#B4A9FF', onAccent: '#15113B', tint: '#2A2760',
      panel: '#5B48C8', onPanel: '#FFFFFF',
      good: '#62DDAE', goodSoft: '#14362C', bad: '#FF9AA3', badSoft: '#452029',
      warn: '#FFC982', warnSoft: '#3E2D17', dotOn: '#46D29C', dotOff: '#FF8090',
      logoA: '#7A66EA', logoB: '#4533A8',
    },
  },
  cobalt: {
    name: 'Cobalt',
    light: {
      paper: '#F5F7FB', wash: 'linear-gradient(180deg,#F8FAFE,#EEF2FA)',
      surface: '#FFFFFF', soft: '#ECF0F7', rail: '#E9EEF7', ink: '#131A2B', muted: '#4A5469',
      line: '#DDE3EE', accent: '#1F57D6', onAccent: '#FFFFFF', tint: '#E6EEFF',
      panel: '#1F57D6', onPanel: '#FFFFFF',
      good: '#0A7A4B', goodSoft: '#E4F6EC', bad: '#C0352B', badSoft: '#FDECEA',
      warn: '#925500', warnSoft: '#FFF3DC', dotOn: '#12A05F', dotOff: '#E0483C',
      logoA: '#2E6BF0', logoB: '#163FA8',
    },
    dark: {
      paper: '#0D121C', wash: 'linear-gradient(180deg,#101726,#0D121C)',
      surface: '#171E2C', soft: '#222B3D', rail: '#111826', ink: '#F1F4FA', muted: '#A7B1C5',
      line: '#2B3549', accent: '#8DB1FF', onAccent: '#0A1838', tint: '#1B2C52',
      panel: '#2A5BD0', onPanel: '#FFFFFF',
      good: '#5FD9A0', goodSoft: '#12342A', bad: '#FF9D94', badSoft: '#45221F',
      warn: '#FFC978', warnSoft: '#3E2E14', dotOn: '#45CF8E', dotOff: '#FF7F74',
      logoA: '#3D78F5', logoB: '#1B49B8',
    },
  },
  lagoon: {
    name: 'Lagoon',
    light: {
      paper: '#F7F5EF', wash: 'linear-gradient(180deg,#FBFAF6,#F1EEE5)',
      surface: '#FFFEFB', soft: '#EEEAE0', rail: '#ECE8DD', ink: '#17201F', muted: '#4F5957',
      line: '#E2DDD0', accent: '#0A6A73', onAccent: '#FFFFFF', tint: '#DCEFEE',
      panel: '#0A6A73', onPanel: '#FFFFFF',
      good: '#2B7430', goodSoft: '#E6F3E2', bad: '#BC3A2E', badSoft: '#FBEAE5',
      warn: '#8F5408', warnSoft: '#FBF0D9', dotOn: '#3E9B45', dotOff: '#DE4A3C',
      logoA: '#12909A', logoB: '#074E57',
    },
    dark: {
      paper: '#0E1514', wash: 'linear-gradient(180deg,#121C1B,#0E1514)',
      surface: '#182220', soft: '#24302E', rail: '#111A19', ink: '#F0F4F1', muted: '#A6B3AF',
      line: '#2C3A37', accent: '#6CD2D4', onAccent: '#03282B', tint: '#163A3C',
      panel: '#0E7780', onPanel: '#FFFFFF',
      good: '#8BD88F', goodSoft: '#1B3520', bad: '#FF9E90', badSoft: '#44231D',
      warn: '#F6C879', warnSoft: '#3D2F15', dotOn: '#6CCB72', dotOff: '#FF8271',
      logoA: '#17A0AA', logoB: '#0A5A64',
    },
  },
};
if (typeof module !== 'undefined') module.exports = SCHEMES;
