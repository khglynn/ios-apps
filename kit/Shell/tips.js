/* The monthly tip, inside one of Kevin's iPhone apps. The app carries this and puts it in its own page (ShopDoor.swift), so what
   someone reads beside a price is what Apple reviewed, and a site never includes it.

   A site says where the tip goes, with one tag:   <tip-jar></tip-jar>
   and dresses it in its own CSS (kit/SHOP.md has the names). In a browser that tag is empty and nothing here runs.

   What it says comes from the app's products.json. What it can ask for, and what the app won't do however it's asked, is in
   Shop.swift and SHOP.md. */
(() => {
  const door = globalThis.webkit?.messageHandlers?.kevinhg;
  /* Phones from before iOS 15.4 can't put a sheet up, so they get no button either. */
  if (!door || !globalThis.HTMLDialogElement || customElements.get('tip-jar')) return;
  const APPLES_LICENSE = 'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';

  /* The last thing the app said. All of it comes every time, so the last word is always the truth. */
  let shop = null, reached, number = Math.floor(Math.random() * 1e9);
  const asked = new Map(), jars = new Set();
  let sheet = null, refunded = null;           // heard with no sheet up to say it on

  const ask = (what, id) => new Promise((done) => {
    asked.set(++number, done);
    door.postMessage({ shop: id === undefined ? { do: what, ask: number } : { do: what, ask: number, id } });
  });
  addEventListener('kevinhg:shop', ({ detail: said }) => {
    if (!said || !Array.isArray(said.items) || !said.sheet) return;
    shop = said;
    if (said.answer === 'prices' || said.answer === 'no-prices') reached = said.answer === 'prices';
    jars.forEach(draw);
    const news = said.did === 'news' && said.answer !== 'changed' ? said : null;
    if (sheet) sheet.draw(news ? words(news) : undefined); else if (news?.answer === 'gone') refunded = news;
    /* A look is answered twice: at once with what the phone remembers, then with Apple's prices. */
    if (said.answer !== 'here') { asked.get(said.ask)?.(said); asked.delete(said.ask); }
  });
  /* A tip can stop, start or change while nobody's looking. */
  const look = () => ask('look');
  document.addEventListener('visibilitychange', () => { if (jars.size && !document.hidden) look(); });
  addEventListener('online', () => { if (jars.size) look(); });

  const tips = () => shop.items.filter((one) => one.kind === 'monthly');      // a newer app may sell something else as well
  const item = (id) => shop.items.find((one) => one.id === id);
  const named = (id) => { const one = item(id); return one ? `${one.name}${one.price ? `, ${one.price} a month` : ''}` : 'Your monthly tip'; };
  const day = (when, how) => new Intl.DateTimeFormat(document.documentElement.lang || 'en', how).format(new Date(when));
  const thanks = () => `${shop.sheet.line} Since ${day(shop.monthly.since, { month: 'long', year: 'numeric' })}.`;
  const status = ({ id, until, renews, next }) => {
    const then = day(until, { dateStyle: 'long' });
    if (renews === false) return `${named(id)}. You’ve stopped it, so it ends ${then} and you won’t be charged again.`;
    if (next) return `${named(id)}. From ${then} it’s ${named(next)}.`;
    return renews ? `${named(id)}. It renews ${then}.` : `${named(id)}. It’s paid up to ${then}.`;
  };

  /* What to tell the person: nothing about a sheet they closed themselves, and for anything this doesn't know, the careful
     sentence, never "bought". */
  const words = ({ did, answer, why }) => {
    if (did === 'look' || ['closed', 'managed'].includes(answer)) return '';
    if (answer === 'bought') return 'Thank you. It’s on from today.';
    if (answer === 'came') return 'Your tip came through. Thank you.';
    if (answer === 'gone') return 'Your tip was refunded, and it’s stopped.';
    if (answer === 'waiting') return 'It needs a yes from someone else first. It shows up here by itself once that’s done.';
    if (answer === 'restored') return shop.monthly ? 'Found it. Your monthly tip is on.' : 'There’s no monthly tip on this Apple Account.';
    return {
      off: 'Purchases are turned off on this phone.',
      busy: 'Apple’s sheet is still open.',
      wait: 'Give it a minute, then try again.',
      owned: 'You already have a monthly tip going.',
      'not-on-sale': 'That one isn’t available right now.',
      signal: 'Couldn’t reach Apple. If a payment did go through, it shows up here by itself.',
      unsure: 'Apple’s answer didn’t check out on this phone. If you were charged, tap Restore purchases in a minute.',
    }[why] ?? 'Apple couldn’t do that just now. If a payment did go through, it shows up here by itself.';
  };

  const el = (tag, name, ...inside) => { const one = document.createElement(tag); one.className = name; one.append(...inside); return one; };
  const button = (name, text, tap) => { const one = el('button', name, text); one.type = 'button'; one.addEventListener('click', tap); return one; };
  const link = (href, text) => { const one = el('a', 'tip-link', text); one.href = href; one.target = '_blank'; one.rel = 'noopener'; return one; };

  /* The tag: the button, or while a tip is on, the thank-you line. Empty until Apple has a price for it, so it's never a dead button. */
  const draw = (jar) => {
    const on = shop?.monthly, sells = shop?.canBuy && tips().some((one) => one.price);
    const now = on ? thanks() : sells ? shop.sheet.button : '';
    if (jar.dataset.says === now && !!jar.firstChild === !!now) return;
    jar.dataset.says = now;
    jar.toggleAttribute('data-on', !!on);
    jar.replaceChildren(...(on ? [el('p', 'tip-line', now), button('tip-open', 'Your monthly tip', open)] : sells ? [button('tip-open', now, open)] : []));
  };
  customElements.define('tip-jar', class extends HTMLElement {
    connectedCallback() { jars.add(this); draw(this); if (jars.size === 1) look(); }
    disconnectedCallback() { jars.delete(this); }
  });

  function open() {
    if (sheet) return;
    look();
    let busy = false;
    const during = async (work) => {
      if (busy) return;
      busy = true; redraw('');
      const came = await work();
      busy = false; redraw(words(came));
    };
    const title = el('h2', 'tip-title', shop.sheet.title);
    title.tabIndex = -1;
    title.autofocus = true;                    // or iOS starts on something for sale
    const amounts = tips().map(({ id }) => {
      const name = el('span', 'tip-name'), price = el('span', 'tip-price');
      const buy = button('tip-amount', '', () => during(() => ask('buy', id)));
      buy.dataset.id = id;
      buy.append(name, ' ', price);
      return { id, name, price, buy, row: el('li', '', buy) };
    });
    /* Apple's agreement (Schedule 2, 3.8) and the renewal laws: what it's called, how long, how much, that it goes on until they
       stop it, and how to stop it, before they buy. */
    const offer = el('div', 'tip-offer', el('p', 'tip-words', shop.sheet.words), el('ul', 'tip-amounts', ...amounts.map((one) => one.row)),
      el('p', 'tip-terms', 'It’s a subscription. The amount you tap is charged to your Apple Account today, and again every month until you stop it. Stop any time, here or in Settings, at least a day before it renews.'),
      el('p', 'tip-terms', 'While it’s on, the app shows a thank-you line with the month you started. It doesn’t unlock anything else.'));
    const line = el('p', 'tip-line'), state = el('p', 'tip-status');
    const manage = button('tip-manage', 'Change or stop it', () => during(() => ask('manage')));
    const going = el('div', 'tip-going', line, state, manage);
    const trouble = el('p', 'tip-trouble'), said = el('p', 'tip-said');
    said.setAttribute('role', 'status');
    const again = button('tip-again', 'Try again', () => during(look));
    const restore = button('tip-restore', 'Restore purchases', () => during(() => ask('restore')));
    const close = button('tip-close', 'Close', () => box.close());
    const box = el('dialog', 'tip-sheet', title, offer, going, trouble, again, said,
      el('p', 'tip-links', link(shop.sheet.terms || APPLES_LICENSE, 'Terms of Use'), ' ', link(shop.sheet.privacy, 'Privacy Policy')), el('p', 'tip-ends', restore, ' ', close));
    box.setAttribute('aria-label', shop.sheet.title);

    function redraw(news) {
      const on = shop.monthly, sells = tips().some((one) => one.price);
      offer.hidden = !!on || !shop.canBuy || (reached !== undefined && !sells);
      going.hidden = !on;
      if (on) { line.textContent = thanks(); state.textContent = status(on); }
      for (const { id, name, price, buy, row } of amounts) {
        const one = item(id);
        name.textContent = one.name;
        price.textContent = one.price ? `${one.price} a month` : '…';
        buy.disabled = busy || !one.price;
        row.hidden = !one.price && reached !== undefined;
      }
      trouble.textContent = on || sells && shop.canBuy || reached === undefined && shop.canBuy ? ''
        : !shop.canBuy ? 'Purchases are turned off on this phone.' : reached ? 'There’s no tip to leave right now.' : 'Can’t reach Apple right now.';
      trouble.hidden = !trouble.textContent;
      again.hidden = !!on || !shop.canBuy || sells || reached !== false;
      manage.disabled = again.disabled = restore.disabled = busy;
      box.toggleAttribute('data-busy', busy);
      if (news !== undefined) said.textContent = news;
    }
    box.addEventListener('close', () => { box.remove(); sheet = null; });
    sheet = { draw: redraw };
    redraw(refunded && !shop.monthly ? words(refunded) : '');      // once, and not to someone who has left another since
    refunded = null;
    document.body.append(box);
    box.showModal();
  }

  /* Enough to be tidy with no CSS at all, and nothing a site has to fight: `:where` loses to any rule of the site's own. */
  const css = `
    .tip-sheet::backdrop { background: rgb(0 0 0 / .55) }
    :where(tip-jar) { display: block }
    :where(tip-jar:empty) { display: none }
    :where(.tip-sheet) { box-sizing: border-box; width: 100%; max-width: 32rem; max-height: 90vh; overflow: auto; margin: auto auto 0; border: 0;
      padding: 1.5rem 1.25rem calc(1rem + env(safe-area-inset-bottom)); border-radius: var(--tip-round, 1rem) var(--tip-round, 1rem) 0 0;
      background: var(--tip-ground, Canvas); color: var(--tip-ink, CanvasText); font-family: var(--tip-face, inherit); line-height: 1.45 }
    :where(.tip-sheet [hidden]) { display: none }
    :where(.tip-title) { margin: 0 0 .5rem; font-size: 1.6rem; line-height: 1.15; outline: 0 }
    :where(.tip-sheet p) { margin: .75rem 0 }
    :where(.tip-amounts) { display: grid; gap: .6rem; margin: 1rem 0; padding: 0; list-style: none }
    :where(.tip-sheet button, tip-jar button) { min-height: 2.75rem; padding: .5rem 0; border: 0; background: none; color: inherit; font: inherit; text-decoration: underline; text-underline-offset: .2em }
    :where(.tip-sheet .tip-amount, .tip-sheet .tip-manage, tip-jar:not([data-on]) .tip-open) { min-height: 3.5rem; padding: .75rem 1rem; border-radius: var(--tip-round, 1rem);
      background: var(--tip-accent, CanvasText); color: var(--tip-on-accent, Canvas); text-decoration: none }
    :where(.tip-sheet .tip-amount) { display: flex; width: 100%; align-items: baseline; justify-content: space-between; gap: 1rem; text-align: left }
    :where(.tip-price) { font-size: 1.2rem; font-weight: 700; white-space: nowrap }
    :where(.tip-sheet button:disabled) { opacity: .45 }
    :where(.tip-terms) { font-size: .875rem }
    :where(.tip-links, .tip-ends) { display: flex; flex-wrap: wrap; gap: 0 1.5rem }
    :where(.tip-link) { color: inherit; line-height: 2.75rem }
    :where(.tip-ends) { justify-content: space-between }`;
  /* A site's own content policy can refuse a <style>, but not this. Phones from before iOS 16.4 only have the other. */
  try { const own = new CSSStyleSheet(); own.replaceSync(css); document.adoptedStyleSheets = [...document.adoptedStyleSheets, own]; }
  catch { const own = document.createElement('style'); own.textContent = css; document.documentElement.append(own); }
})();
