// SoundCloud and Mixcloud play in their own embedded players.
// The one in use stays on screen (both services require that). SoundCloud's is folded down to a
// small bar unless you open it; when a browser (an iPhone, mostly) only starts the music after a
// tap inside the player, it opens by itself, and folds again once the music plays.
// Mixcloud's never folds: its player doesn't load in an iframe that can't be seen, so Play from
// Tunes did nothing until it was opened. Its 60 px player is already a small bar.
import { useEffect, useRef } from 'react';

import { Icon, IconButton } from '../components/Icon.tsx';
import { shell, useShell } from './ui.ts';
import { player, usePlayer, widgetName } from '../lib/player.ts';
import { tr } from '../lib/i18n.ts';
import { cx } from '../lib/format.ts';
import { toast } from '../lib/feedback.ts';

const NAMES: Record<string, string> = { soundcloud: 'SoundCloud', mixcloud: 'Mixcloud' };

export function ScDock() {
  const ui = useShell();
  const source = widgetName(usePlayer('track').track) || '';
  const name = NAMES[source] || '';
  const scBody = useRef<HTMLDivElement>(null);
  const mcBody = useRef<HTMLDivElement>(null);

  // The widgets put their iframes here; React never renders children into these elements.
  useEffect(() => {
    player.sc.host = scBody.current;
    player.mc.host = mcBody.current;
  }, []);
  useEffect(() => {
    const blocked = () => {
      shell.set({ scTap: true });
      toast(tr('Tap play in the {name} player to start', { name: NAMES[widgetName(player.track) || ''] || '' }));
    };
    const started = () => { if (shell.get().scTap && (!player.el.paused || !widgetName(player.track))) shell.set({ scTap: false }); };
    player.addEventListener('scblocked', blocked);
    player.addEventListener('state', started);
    player.addEventListener('track', started);
    return () => {
      player.removeEventListener('scblocked', blocked);
      player.removeEventListener('state', started);
      player.removeEventListener('track', started);
    };
  }, []);
  const foldable = source === 'soundcloud';
  const folded = foldable && ui.scMin && !ui.scTap;

  return (
    <section className={cx('scdock', 'scdock--' + source, folded && 'is-min')} hidden={!name} aria-label={name || undefined}>
      <div className="scdock__bar">
        <span className="scdock__label"><Icon name="cloud" size={16} />{name}</span>
        {foldable && (
          <IconButton icon={folded ? 'chevronUp' : 'chevronDown'} size={18}
            label={folded ? tr('Show the {name} player', { name }) : tr('Fold the {name} player', { name })}
            aria-expanded={!folded} onClick={() => shell.set({ scMin: !folded, scTap: false })} />
        )}
      </div>
      <div className="scdock__body" ref={scBody} hidden={source !== 'soundcloud'} />
      <div className="scdock__body" ref={mcBody} hidden={source !== 'mixcloud'} />
    </section>
  );
}
