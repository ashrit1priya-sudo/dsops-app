/* Forecast view: a simple, explainable seasonal model on the synthetic history.
   cases(week) ≈ a + b × cases(same week last year) + c × rainfall(two weeks earlier)
   Fitted per block and syndrome by least squares; the range is ±1.64 × the residual spread. */
(function () {
  const F = window.DSForecast = {};
  const DAY = 864e5;
  const wk = d => { const x = new Date(d); return x.toISOString().slice(0, 10); };
  const addW = (d, n) => wk(new Date(Date.parse(d) + n * 7 * DAY));
  F.SYN = ['FR', 'FE', 'AD'];
  F.LABEL = { FR: 'Dengue-like fever (fever with rash, bleeding or joint pain)', FE: 'Malaria-like fever', AD: 'Acute watery diarrhoea' };

  function solve3(X, y) {
    // normal equations for 3 coefficients
    const A = [[0, 0, 0], [0, 0, 0], [0, 0, 0]], b = [0, 0, 0];
    X.forEach((r, i) => { for (let j = 0; j < 3; j++) { b[j] += r[j] * y[i]; for (let k = 0; k < 3; k++) A[j][k] += r[j] * r[k]; } });
    for (let j = 0; j < 3; j++) A[j][j] += 1e-6;
    // Gaussian elimination
    const M = A.map((r, i) => r.concat(b[i]));
    for (let c = 0; c < 3; c++) {
      let p = c; for (let r = c + 1; r < 3; r++) if (Math.abs(M[r][c]) > Math.abs(M[p][c])) p = r;
      [M[c], M[p]] = [M[p], M[c]];
      for (let r = 0; r < 3; r++) if (r !== c) { const f = M[r][c] / M[c][c]; for (let k = c; k < 4; k++) M[r][k] -= f * M[c][k]; }
    }
    return M.map((r, i) => r[3] / r[i]);
  }

  // weekly: rows {block_id, syndrome_id, week, cases}; rain: {block_id, week, mm, normal_mm}; nowWeek: 'YYYY-MM-DD' (Monday)
  F.model = function (weekly, rain, block, syn, nowWeek, current, scenario) {
    const ser = {}; weekly.filter(r => r.block_id === block && r.syndrome_id === syn).forEach(r => { ser[r.week] = r.cases; });
    const rn = {}, nm = {}; rain.filter(r => r.block_id === block).forEach(r => { rn[r.week] = +r.mm; nm[r.week] = +r.normal_mm; });
    const weeks = Object.keys(ser).sort();
    const X = [], y = [];
    weeks.forEach(w => {
      const ly = ser[addW(w, -52)], r2 = rn[addW(w, -2)];
      if (ly != null && r2 != null) { X.push([1, ly, r2]); y.push(ser[w]); }
    });
    if (X.length < 10) return null;
    const beta = solve3(X, y);
    const res = y.map((v, i) => v - (beta[0] + beta[1] * X[i][1] + beta[2] * X[i][2]));
    const sd = Math.sqrt(res.reduce((a, v) => a + v * v, 0) / Math.max(1, res.length - 3));
    // recent rainfall anomaly (last 4 complete weeks)
    const rec = [1, 2, 3, 4].map(i => addW(nowWeek, -i)).filter(w => rn[w] != null);
    const anomaly = rec.length ? rec.reduce((a, w) => a + rn[w], 0) / Math.max(1, rec.reduce((a, w) => a + nm[w], 0)) : 1;
    const ratio = scenario == null ? anomaly : scenario;
    const normalOf = w => { const d = new Date(w); const doy = Math.floor((d - new Date(d.getFullYear(), 0, 0)) / DAY); return 4 + 92 * Math.exp(-Math.pow((doy - 205) / 38, 2)); };
    const rainAt = w => rn[w] != null ? rn[w] : normalOf(w) * ratio;
    const fc = [];
    for (let h = 0; h < 4; h++) {
      const w = addW(nowWeek, h + 1);
      const ly = ser[addW(w, -52)] != null ? ser[addW(w, -52)] : 0;
      const r2 = rainAt(addW(w, -2));
      const mean = Math.max(0, beta[0] + beta[1] * ly + beta[2] * r2);
      const band = 1.64 * sd * Math.sqrt(1 + h * 0.35);
      fc.push({ week: w, mean, lo: Math.max(0, mean - band), hi: mean + band, rain2: r2, ly });
    }
    const hist = weeks.slice(-16).map(w => ({ week: w, cases: ser[w], rain: rn[w], normal: nm[w] }));
    // last year's same four weeks, for the risk comparison
    const lyTotal = fc.reduce((a, f) => a + f.ly, 0);
    const fcTotal = fc.reduce((a, f) => a + f.mean, 0);
    const recentCases = weeks.slice(-3).map(w => ser[w]);
    let rising = 0; for (let i = weeks.length - 1; i > 0 && ser[weeks[i]] > ser[weeks[i - 1]]; i--) rising++;
    const peak = fc.reduce((a, f) => f.mean > a.mean ? f : a, fc[0]);
    const r2now = rn[addW(nowWeek, -2)], n2now = nm[addW(nowWeek, -2)];
    const ratioLy = lyTotal > 0 ? fcTotal / lyTotal : (fcTotal > 2 ? 2 : 1);
    const risk = (ratioLy >= 1.4 && peak.mean >= 3) || peak.mean >= 8 ? 'high' : ratioLy >= 1.15 && peak.mean >= 2 ? 'medium' : 'low';
    const reasons = [];
    if (r2now != null) reasons.push(`Rainfall two weeks ago: ${Math.round(r2now)} mm, ${r2now >= n2now ? Math.round((r2now / n2now - 1) * 100) + '% above' : Math.round((1 - r2now / n2now) * 100) + '% below'} normal`);
    if (rising >= 2) reasons.push(`Cases rising for ${rising} weeks in a row`);
    reasons.push(`Same four weeks last year: ${lyTotal} cases; forecast ${Math.round(fcTotal)}`);
    if (beta[2] > 0.005) reasons.push(`In the history, each 10 mm of rain two weeks earlier adds about ${(beta[2] * 10).toFixed(1)} cases a week`);
    if (current != null) reasons.push(`This week so far: ${current} reports`);
    return { block, syn, beta, sd, hist, fc, risk, reasons, anomaly, ratio, peak, fcTotal, lyTotal, recentCases };
  };

  F.chart = function (m) {
    const W = 640, H = 230, pl = 36, pr = 12, pt = 14, pb = 44;
    const pts = m.hist.map(h => ({ w: h.week, v: h.cases, rain: h.rain })).concat(m.fc.map(f => ({ w: f.week, v: null, f })));
    const max = Math.max(4, ...m.hist.map(h => h.cases), ...m.fc.map(f => f.hi)) * 1.1;
    const maxRain = Math.max(50, ...m.hist.map(h => h.rain || 0));
    const n = pts.length, X = i => pl + i * (W - pl - pr) / (n - 1), Y = v => pt + (H - pt - pb) * (1 - v / max);
    const ticks = [0, Math.round(max / 2), Math.round(max)];
    const hn = m.hist.length;
    const band = m.fc.map((f, i) => `${X(hn + i)},${Y(f.hi)}`).join(' ') + ' ' + m.fc.slice().reverse().map((f, i) => `${X(hn + m.fc.length - 1 - i)},${Y(f.lo)}`).join(' ');
    const lineH = m.hist.map((h, i) => `${X(i)},${Y(h.cases)}`).join(' ');
    const lineF = [`${X(hn - 1)},${Y(m.hist[hn - 1].cases)}`].concat(m.fc.map((f, i) => `${X(hn + i)},${Y(f.mean)}`)).join(' ');
    const lbl = w => new Date(w).toLocaleDateString('en-GB', { day: 'numeric', month: 'short' });
    return `<svg viewBox="0 0 ${W} ${H}" style="width:100%;height:auto" role="img" aria-label="Weekly cases and forecast">
      ${ticks.map(t => `<line x1="${pl}" x2="${W - pr}" y1="${Y(t)}" y2="${Y(t)}" stroke="#E2E8F0"/><text x="${pl - 6}" y="${Y(t) + 4}" text-anchor="end" font-size="10.5" fill="#6A7890">${t}</text>`).join('')}
      ${m.hist.map((h, i) => h.rain ? `<rect x="${X(i) - 5}" y="${H - pb - (h.rain / maxRain) * 34}" width="10" height="${(h.rain / maxRain) * 34}" fill="#90CDF4" opacity=".55"><title>Rain ${Math.round(h.rain)} mm</title></rect>` : '').join('')}
      <polygon points="${band}" fill="#DD6B20" opacity=".16"/>
      <polyline points="${lineH}" fill="none" stroke="#1C2B40" stroke-width="2"/>
      <polyline points="${lineF}" fill="none" stroke="#DD6B20" stroke-width="2.2" stroke-dasharray="5 4"/>
      ${m.hist.map((h, i) => `<circle cx="${X(i)}" cy="${Y(h.cases)}" r="2.6" fill="#1C2B40"><title>${lbl(h.week)}: ${h.cases}</title></circle>`).join('')}
      ${m.fc.map((f, i) => `<circle cx="${X(hn + i)}" cy="${Y(f.mean)}" r="3" fill="#DD6B20"><title>${lbl(f.week)}: about ${Math.round(f.mean)} (${Math.round(f.lo)}–${Math.round(f.hi)})</title></circle>`).join('')}
      <line x1="${X(hn - 0.5)}" x2="${X(hn - 0.5)}" y1="${pt}" y2="${H - pb}" stroke="#0F766E" stroke-dasharray="3 3"/>
      <text x="${X(hn - 0.5) + 4}" y="${pt + 10}" font-size="10.5" fill="#0F766E" font-weight="600">now</text>
      ${pts.map((p, i) => i % 3 === 0 || (i === n - 1 && (n - 1) % 3 > 1) ? `<text x="${X(i)}" y="${H - pb + 16}" text-anchor="middle" font-size="10.5" fill="#6A7890">${lbl(p.w)}</text>` : '').join('')}
      <text x="${pl}" y="${H - 6}" font-size="10.5" fill="#6A7890">Weekly cases (dark), forecast with range (orange), rainfall (blue bars)</text>
    </svg>`;
  };
})();
