(() => {
  if (window.__ezeBlk) window.__ezeBlk.stop();

  const CFG_KEY = 'ezeBlkCfg', DB_KEY = 'ezeBlkDb';
  const cfg = Object.assign({ highlight: false, auto: false, fast: false }, JSON.parse(localStorage.getItem(CFG_KEY) || '{}'));
  const db = JSON.parse(localStorage.getItem(DB_KEY) || '{}');
  const save = () => { localStorage.setItem(CFG_KEY, JSON.stringify(cfg)); localStorage.setItem(DB_KEY, JSON.stringify(db)); };
  const keyOf = q => [q.text, q.image || '', [...(q.answers || [])].sort().join('|')].join('#');
  const fiberOf = el => { const k = Object.keys(el).find(k => k.startsWith('__reactFiber')); return k && el[k]; };
  const fibers = function* () {
    for (const el of document.querySelectorAll('body *')) for (let f = fiberOf(el); f; f = f.return) yield f;
  };
  const questionOf = el => { for (let f = fiberOf(el); f; f = f.return) { const p = f.memoizedProps; if (p && p.question && p.onAnswer) return p.question; } };
  const pick = q => (db[keyOf(q)] || [])[0] ?? q.answers[Math.floor(Math.random() * q.answers.length)];

  const pw = {};
  let room, curQ, sentFor, doneFor, lastStage, lastMove = 0, busyUntil = 0, unhook = [];
  const hook = () => {
    let r;
    for (const f of fibers()) {
      if (typeof f.type !== 'function') continue;
      for (let h = f.memoizedState, i = 0; h && i < 40 && !r; h = h.next, i++) {
        const v = h.memoizedState;
        if (v && v.roomId && v.send && v.onMessageHandlers) r = v;
      }
      if (r) break;
    }
    if (!r || r === room) return;
    room = r;
    const ev = room.onMessageHandlers.events;
    const onQ = q => { curQ = q || undefined; lastMove = Date.now(); };
    const onRes = res => {
      if (curQ && res && res.correctAnswers && res.correctAnswers.length) { db[keyOf(curQ)] = res.correctAnswers; save(); }
      doneFor = curQ; lastMove = Date.now();
      if (cfg.fast && res) busyUntil = Date.now() + (res.isCorrect ? 150 : res.incorrectTime * 1000 + 150);
    };
    const rand = a => a[Math.floor(Math.random() * a.length)];
    let target, guess;
    unhook.push(
      room.onMessage('passwordOptions', (o = []) => { if (cfg.fast && o.length) room.send('selectPasswordIndex', { index: o[0] }); }),
      room.onMessage('hackPasswordOptions', o => {
        if (!o || !o.passwordIndexes || !o.passwordIndexes.length) { if (cfg.fast) room.send('playerGetNewQuestion', {}); return; }
        target = o.targetPlayerName;
        const p = pw[target] = pw[target] || { right: null, wrong: [] };
        const left = o.passwordIndexes.filter(i => !p.wrong.includes(i));
        guess = o.passwordIndexes.includes(p.right) ? p.right : rand(left.length ? left : o.passwordIndexes);
        hint.textContent = `Hacking ${target}: ${p.right === guess ? 'known password' : left.length + ' possible'}`;
        if (cfg.fast) room.send('submitPasswordGuess', { passwordIndex: guess });
      }),
      room.onMessage('passwordGuessResult', r => {
        const p = target && pw[target];
        if (p && guess !== undefined && r) { if (r.correct) p.right = guess; else if (!p.wrong.includes(guess)) p.wrong.push(guess); }
        if (cfg.fast) setTimeout(() => room.send('playerGetNewQuestion', {}), 300);
      })
    );
    ev.showQuestion = [onQ, ...(ev.showQuestion || [])];
    ev.answerResult = [onRes, ...(ev.answerResult || [])];
    unhook.push(() => {
      ev.showQuestion = (ev.showQuestion || []).filter(fn => fn !== onQ);
      ev.answerResult = (ev.answerResult || []).filter(fn => fn !== onRes);
    });
    if (!curQ) {
      const qs = new Set();
      for (const f of fibers()) { const p = f.memoizedProps; if (p && p.question && p.onAnswer) qs.add(p.question); }
      if (qs.size === 1) curQ = [...qs][0];
    }
  };

  const fastStep = () => {
    if (!room || Date.now() < busyUntil) return;
    const me = [...room.state.players.values()].find(p => p.sessionId === room.sessionId);
    if (!me) return;
    busyUntil = Date.now() + 250;
    if (me.stage !== lastStage) { lastStage = me.stage; lastMove = Date.now(); }
    if (room.state.phase !== 'Play') return;
    if (Date.now() - lastMove > 5000) { lastMove = Date.now(); room.send('playerRequestQuestion', {}); return; }
    const cyber = room.state.hackEvents !== undefined;
    if (me.pendingFishName) room.send('claimFish', {});
    else if (me.defensiveHackType && me.defensiveHackAmount > 0) room.send('completeDefensiveHack', {});
    else if (me.stage === 'intro') { room.send(me.hasChosenPassword ? 'introComplete' : 'requestPasswordOptions', {}); busyUntil = Date.now() + 1500; }
    else if (me.stage === 'hack') { room.send('requestHackPasswordOptions', {}); busyUntil = Date.now() + 2500; }
    else if (me.stage === 'prize' && cyber) room.send('claimPrize', { skipHack: false });
    else if (me.stage === 'prize') { room.send('revealPrize', {}); room.send('claimPrize', {}); }
    else if (me.stage === 'take' || me.stage === 'swap') {
      const rich = [...room.state.players.values()].filter(p => p.sessionId && p.userID !== me.userID).sort((a, b) => b.score - a.score)[0];
      room.send('swapOrTake', { targetUserId: rich ? rich.userID : '' });
    }
    else if (curQ && sentFor !== curQ) { sentFor = curQ; room.send('playerAnswerQuestion', { answer: pick(curQ) }); busyUntil = Date.now() + 1500; }
    else if (curQ && doneFor === curQ) room.send('playerAnswerNext', {});
    else if (!curQ) { room.send(me.inQuestion ? 'playerRequestQuestion' : 'playerGetNewQuestion', {}); busyUntil = Date.now() + 700; }
  };

  const tick = () => {
    hook();
    const known = curQ && db[keyOf(curQ)];
    const buttons = curQ ? [...document.querySelectorAll('button')].filter(b => questionOf(b) === curQ && curQ.answers.includes(b.innerText.trim())) : [];
    for (const b of buttons) {
      const right = cfg.highlight && known && known.includes(b.innerText.trim());
      b.style.outline = right ? '6px solid #3cff6e' : '';
      b.style.filter = cfg.highlight && known && !right ? 'brightness(.45)' : '';
    }
    if (cfg.fast) fastStep();
    else if (cfg.auto && known && sentFor !== curQ) {
      const b = buttons.find(b => known.includes(b.innerText.trim()) && !b.disabled);
      if (b) { sentFor = curQ; b.click(); }
    }
    count.textContent = Object.keys(db).length + ' answers learned';
  };

  const ui = document.createElement('div');
  ui.style.cssText = 'position:fixed;top:60px;right:12px;z-index:2147483647;background:rgba(20,20,30,.82);backdrop-filter:blur(8px);color:#fff;font:600 13px system-ui;padding:10px 12px;border-radius:12px;border:1px solid rgba(255,255,255,.15);min-width:190px';
  ui.innerHTML = '<div style="font-size:14px;margin-bottom:6px">Eze Hub · Blooket</div>';
  ['pointerdown', 'mousedown', 'click'].forEach(t => ui.addEventListener(t, e => e.stopPropagation()));
  const toggle = (label, k) => {
    const row = document.createElement('label');
    row.style.cssText = 'display:flex;gap:8px;align-items:center;margin:4px 0;cursor:pointer';
    const box = document.createElement('input');
    box.type = 'checkbox'; box.checked = cfg[k];
    box.onchange = () => { cfg[k] = box.checked; save(); };
    row.append(box, label);
    ui.append(row);
  };
  toggle('Highlight right answer', 'highlight');
  toggle('Auto answer', 'auto');
  toggle('Fast auto play', 'fast');
  const count = document.createElement('div');
  count.style.cssText = 'opacity:.7;font-weight:400;margin-top:4px';
  const clear = document.createElement('button');
  clear.textContent = 'Forget answers';
  clear.style.cssText = 'margin-top:6px;background:#444;color:#fff;border:0;border-radius:6px;padding:3px 8px;cursor:pointer';
  clear.onclick = () => { for (const k in db) delete db[k]; save(); };
  const hint = document.createElement('div');
  hint.style.cssText = 'opacity:.7;font-weight:400;margin-top:2px';
  ui.append(count, hint, clear);
  document.body.append(ui);

  const id = setInterval(tick, 100);
  window.__ezeBlk = { stop() { clearInterval(id); ui.remove(); unhook.forEach(f => f()); }, db, cfg };
})();
