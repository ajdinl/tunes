// Shapes shared by the server modules and sent to the browser as JSON.

export type Source = 'local' | 'audius' | 'archive' | 'radio' | 'jamendo' | 'hearthis' | 'mixcloud' | 'nts' | 'soundcloud';

// One playable item. Local files, online songs and radio stations all use this shape.
export interface Track {
  id: string;
  source?: Source | string;
  title: string;
  artist?: string;
  album?: string | null;
  albumArtist?: string;
  duration?: number;
  cover?: string | null;
  stream?: string;
  year?: number | string | null;
  genre?: string | null;
  trackNo?: number | null;
  discNo?: number | null;
  link?: string | null;
  live?: boolean;
  download?: string | null;
  ext?: string;
  addedAt?: number;
  artistRef?: string | null;
  kind?: 'track' | 'set' | 'artist';
}

// A pasted Mixcloud link: one show, a playlist, or someone's shows.
export interface MixcloudLink { kind: 'show' | 'playlist' | 'user'; name: string; tracks: Track[] }

export interface EqSettings {
  enabled: boolean;
  preset: string;
  gains: number[];
}

export interface Settings {
  folders: string[];
  listenbrainzToken: string;
  jamendoClientId: string;
  eq: EqSettings;
  volume: number;
  phone: { enabled: boolean; token: string };
  icon: string;
  prefs: Prefs;
}

// Appearance choices that follow the user to every browser and device.
export interface Prefs {
  theme?: string;
  lang?: string;
  dialStyle?: string;
  dialStylePhone?: string;
  deckCtrls?: string;
  accent?: string;   // a preset name, 'cover' (taken from the playing song's cover) or '#rrggbb'
  nowBg?: string;    // background of the full-screen Now Playing
  hide?: string;     // comma-separated sources left out of the menu, Search, Discover and Home ('' = none)
  home?: string;     // Home sections in order, '-' in front of a hidden one
}

export interface Playlist {
  id: string;
  name: string;
  created: number;
  updated: number;
  tracks: Track[];
}

export interface HistoryEntry {
  track: Track;
  at: number;
}

export interface Data {
  version: number;
  settings: Settings;
  favorites: Record<string, { track: Track; at: number }>;
  playlists: Playlist[];
  history: HistoryEntry[];
  playCounts: Record<string, number>;
  lastPlayed: Record<string, number>;
  radioStations: Record<string, Track>;
}

// What GET /api/state sends: the data without secrets (tokens masked, no phone key).
export interface PublicSettings extends Omit<Settings, 'phone'> {
  hasListenbrainz: boolean;
  hasJamendo: boolean;
  phone: undefined;
  phoneOn: boolean;
}
export type PublicState = Omit<Data, 'settings'> & { settings: PublicSettings };

// An Error with an HTTP status, so route handlers can throw and the server answers with it.
export interface HttpError extends Error {
  status?: number;
  code?: string;
}

export function httpError(message: string, status: number): HttpError {
  return Object.assign(new Error(message), { status });
}

export interface Lyrics {
  synced: string | null;
  plain: string | null;
}
