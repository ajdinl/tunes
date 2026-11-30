// State of the app shell that several parts toggle: side panel, equalizer, now playing,
// the mobile menu, the folded sidebar, the SoundCloud dock and where the player buttons sit.
import { useSyncExternalStore } from 'react';

import { STANDALONE } from '../lib/env.ts';

// Where the player buttons sit on computers: above the dial, beside it (one row, the bar is
// lower), or only while the mouse is over the bar (the default; without a mouse it looks like
// "above").
export const DECK_CTRLS = ['above', 'beside', 'hover'] as const;
export type DeckCtrls = (typeof DECK_CTRLS)[number];
const savedCtrls = (): DeckCtrls => {
  try { const v = JSON.parse(localStorage.getItem('tunes.deckCtrls') || 'null'); return DECK_CTRLS.includes(v) ? v : 'hover'; } catch { return 'hover'; }
};

export interface ShellState {
  panel: 'queue' | 'lyrics' | null;
  lastPanel: 'queue' | 'lyrics'; // the tab the one Queue and lyrics button opens
  eq: boolean;
  now: boolean;
  // What the right half of "Now playing" shows on computers: the lyrics or the queue.
  nowSide: 'lyrics' | 'queue';
  nav: boolean;
  sideMini: boolean;
  footCompact: boolean;
  deckCtrls: DeckCtrls;
  scMin: boolean; // the SoundCloud/Mixcloud player is folded to its bar (the default)
  scTap: boolean; // it needs a tap to start, so it shows even when folded
  phone: boolean;
  install: boolean;
  share: Sharing | null; // what the Share dialog shows
}

// A song or a playlist in the Share dialog, with its link already made.
export interface Sharing {
  kind: 'song' | 'playlist';
  title: string;
  sub?: string;
  covers: (string | null | undefined)[];
  link: string;
  left: number; // songs left out because others can't play them
}

const saved = (key: string, fallback = false): boolean => {
  try { return JSON.parse(localStorage.getItem(key) ?? String(fallback)) === true; } catch { return fallback; }
};

let state: ShellState = {
  panel: null, lastPanel: 'queue', eq: false, now: false, nowSide: 'lyrics', nav: false,
  sideMini: saved('tunes.sideMini'), footCompact: saved('tunes.footCompact'), deckCtrls: savedCtrls(), scMin: saved('tunes.scdockFolded', true), scTap: false, phone: false, install: false, share: null,
};
const listeners = new Set<() => void>();

export const shell = {
  get: (): ShellState => state,
  set(patch: Partial<ShellState>): void {
    state = { ...state, ...patch };
    if (patch.panel) state.lastPanel = patch.panel;
    if ('sideMini' in patch) try { localStorage.setItem('tunes.sideMini', JSON.stringify(state.sideMini)); } catch { /* */ }
    if ('footCompact' in patch) try { localStorage.setItem('tunes.footCompact', JSON.stringify(state.footCompact)); } catch { /* */ }
    if ('deckCtrls' in patch) try { localStorage.setItem('tunes.deckCtrls', JSON.stringify(state.deckCtrls)); } catch { /* */ }
    if ('scMin' in patch) try { localStorage.setItem('tunes.scdockFolded', JSON.stringify(state.scMin)); } catch { /* */ }
    for (const l of listeners) l();
  },
  togglePanel(tab: 'queue' | 'lyrics' = state.lastPanel): void { shell.set({ panel: state.panel === tab ? null : tab }); },
};

// Wide enough for the two halves of "Now playing" (phones show only the cover there).
export const nowHasSide = (): boolean => matchMedia('(min-width: 861px)').matches;

export function useShell(): ShellState {
  return useSyncExternalStore((cb) => { listeners.add(cb); return () => listeners.delete(cb); }, () => state);
}

// A real mouse: hover-only things make sense (not on phones, tablets or touch screens).
export const CAN_HOVER = matchMedia('(hover: hover) and (pointer: fine)').matches;

// Opened on the computer that runs the Tunes server (the phone-only version has none).
export const IS_LOCAL = !STANDALONE && ['localhost', '127.0.0.1', '[::1]', '::1'].includes(location.hostname);
