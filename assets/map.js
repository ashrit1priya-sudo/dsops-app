/* District map: OpenStreetMap tiles through Leaflet when available, a drawn outline map when not. */
(function () {
  const M = window.DSMap = {};
  const LEVEL_COL = { watch: '#D69E2E', warning: '#DD6B20', outbreak: '#E53E3E' };

  M.create = function (el, opts) {
    const R = DS.ref;
    const st = { el, opts, layers: null, map: null, svg: null };
    if (window.L) {
      const d = DS.by.district[(window.DS_CONFIG || {}).district] || { lat: 22.98, lon: 85.27, zoom: 10 };
      const map = L.map(el, { zoomControl: true, attributionControl: true, scrollWheelZoom: true }).setView([+d.lat, +d.lon], 10);
      L.tileLayer('https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png', {
        maxZoom: 16, subdomains: 'abcd',
        attribution: '&copy; <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors &copy; <a href="https://carto.com/attributions">CARTO</a>'
      }).addTo(map);
      st.map = map;
      st.base = L.layerGroup().addTo(map);
      st.dyn = L.layerGroup().addTo(map);
      // block labels and facilities never change
      R.block.forEach(b => L.marker([+b.lat, +b.lon], { interactive: false, icon: L.divIcon({ className: '', html: `<div style="font:700 12px Inter,sans-serif;color:#1C2B40;text-shadow:0 0 3px #fff,0 0 3px #fff;white-space:nowrap;transform:translate(-50%,-26px)">${DS.esc(b.name)} block</div>` }) }).addTo(st.base));
      R.facility.filter(f => f.kind !== 'LAB').forEach(f => L.marker([+f.lat, +f.lon], { icon: L.divIcon({ className: '', html: `<div title="${DS.esc(f.name)}" style="width:12px;height:12px;background:${f.kind === 'STORE' ? '#2B6CB0' : '#0F766E'};border:2px solid #fff;border-radius:3px;box-shadow:0 1px 3px rgba(0,0,0,.4);transform:translate(-6px,-6px)"></div>` }) })
        .bindTooltip(DS.esc(f.name)).addTo(st.base));
      const pts = R.village.map(v => [+v.lat, +v.lon]);
      if (pts.length) map.fitBounds(pts, { padding: [30, 30] });
      setTimeout(() => map.invalidateSize(), 200);
    } else {
      st.svg = true;
    }
    st.update = data => draw(st, data);
    st.resize = () => st.map && st.map.invalidateSize();
    return st;
  };

  // data: { counts: {village_id: n72h}, incidents: [...] }
  function draw(st, data) {
    const R = DS.ref;
    const byVillage = data.counts || {};
    const worstSc = {};
    (data.incidents || []).forEach(i => (i.subcentre_ids || []).forEach(s => {
      const cur = worstSc[s]; const rank = { watch: 1, warning: 2, outbreak: 3 }[i.level];
      if (!cur || rank > cur.rank) worstSc[s] = { rank, level: i.level, inc: i };
    }));
    if (st.map) {
      st.dyn.clearLayers();
      R.subcentre.forEach(s => {
        const w = worstSc[s.id];
        const c = L.circle([+s.lat, +s.lon], { radius: 2600, color: w ? LEVEL_COL[w.level] : '#14A098', weight: w ? 2.5 : 1,
          fillColor: w ? LEVEL_COL[w.level] : '#14A098', fillOpacity: w ? 0.22 : 0.05, dashArray: w ? null : '3 4' }).addTo(st.dyn);
        const n = R.village.filter(v => v.subcentre_id === s.id).reduce((a, v) => a + (byVillage[v.id] || 0), 0);
        c.bindTooltip(`<b>${DS.esc(s.name)}</b><br>${n} reports in the last 72 h${w ? '<br>' + DS.esc(w.inc.code) + ': ' + DS.esc(DS.syn(w.inc.syndrome_id).name_en) : ''}`);
        if (w && st.opts.onIncident) c.on('click', () => st.opts.onIncident(w.inc.id));
      });
      R.village.forEach(v => {
        const n = byVillage[v.id] || 0;
        L.circleMarker([+v.lat, +v.lon], { radius: n ? Math.min(4 + n * 1.3, 15) : 2.5, color: '#fff', weight: n ? 1.5 : 0.5,
          fillColor: n ? '#1C2B40' : '#6A7890', fillOpacity: n ? 0.8 : 0.5 })
          .bindTooltip(`<b>${DS.esc(v.name)}</b> (V${v.code})<br>${n} reports in the last 72 h`).addTo(st.dyn);
      });
      (data.incidents || []).filter(i => i.level !== 'watch').forEach(i => {
        const vs = (i.village_ids || []).map(id => DS.village(id)).filter(v => v.lat);
        if (!vs.length) return;
        const lat = vs.reduce((a, v) => a + +v.lat, 0) / vs.length, lon = vs.reduce((a, v) => a + +v.lon, 0) / vs.length;
        L.marker([lat, lon], { icon: L.divIcon({ className: '', html: `<div class="pulse-dot" style="background:${LEVEL_COL[i.level]};color:#fff;font:700 11px Inter,sans-serif;padding:3px 7px;border-radius:999px;white-space:nowrap;transform:translate(-50%,-50%);box-shadow:0 2px 6px rgba(0,0,0,.3)">${DS.esc(i.code)} · ${i.cases}</div>` }) })
          .on('click', () => st.opts.onIncident && st.opts.onIncident(i.id)).addTo(st.dyn);
      });
      return;
    }
    // Drawn fallback: projected points on a plain background
    const vs = R.village; const lats = vs.map(v => +v.lat), lons = vs.map(v => +v.lon);
    const minLa = Math.min(...lats) - 0.03, maxLa = Math.max(...lats) + 0.03, minLo = Math.min(...lons) - 0.03, maxLo = Math.max(...lons) + 0.03;
    const W = 800, H = 560, X = lo => (lo - minLo) / (maxLo - minLo) * W, Y = la => H - (la - minLa) / (maxLa - minLa) * H;
    st.el.innerHTML = `<svg viewBox="0 0 ${W} ${H}" style="width:100%;height:100%;background:#EEF2F6">
      ${R.subcentre.map(s => { const w = worstSc[s.id]; return `<circle cx="${X(+s.lon)}" cy="${Y(+s.lat)}" r="26" fill="${w ? LEVEL_COL[w.level] : '#14A098'}" fill-opacity="${w ? .25 : .06}" stroke="${w ? LEVEL_COL[w.level] : '#14A098'}" stroke-dasharray="${w ? '' : '3 4'}"><title>${DS.esc(s.name)}</title></circle>`; }).join('')}
      ${vs.map(v => { const n = byVillage[v.id] || 0; return `<circle cx="${X(+v.lon)}" cy="${Y(+v.lat)}" r="${n ? Math.min(4 + n * 1.3, 15) : 2.5}" fill="${n ? '#1C2B40' : '#8896A8'}"><title>${DS.esc(v.name)}: ${n}</title></circle>`; }).join('')}
      ${R.block.map(b => `<text x="${X(+b.lon)}" y="${Y(+b.lat) - 30}" text-anchor="middle" font-size="13" font-weight="700" fill="#1C2B40">${DS.esc(b.name)}</text>`).join('')}
    </svg><div class="map-note">Map tiles unavailable: drawn map</div>`;
  }
})();
