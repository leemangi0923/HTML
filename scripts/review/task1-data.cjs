// Read the current HTML example in an isolated browser. Never regenerate legacy assets.
const { chromium } = require('playwright');
const { readFile } = require('node:fs/promises');
const path = require('node:path');
const legacy = require('../../godot-workshop/assets/layout.json');
const reference = require('../../lab-3d/reference/layout.json');

async function main() {
  const html = await readFile(path.join(__dirname, '../../index.html'));
  const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH || undefined });
  try {
    const page = await browser.newPage();
    const url = 'http://localhost/index.html';
    await page.route('**/*', route => route.request().url() === url
      ? route.fulfill({ contentType: 'text/html; charset=utf-8', body: html }) : route.abort());
    await page.goto(url);
    await page.waitForFunction(() => window.SIM);
    const example = await page.evaluate(() => {
      clearInterval(LIVE.timer);
      setMode('free', pClone(pracRef()));
      S.opBack = true;
      buildTerms();
      const pins = TERMS.map(({ id, x, y }) => ({ id, x, y, load: terminalLoad(id), capacity: termMax(id) }));
      const pairs = S.wires.map(({ a, b }) => [a, b]);
      const external = Object.values(powerLeadMap(S.cables)).concat(Object.values(convLeads())).filter(Boolean);
      const importExample = [['OP.HMI.+', 'TB.1.t'], ['OP.HMI.+', 'TB.2.t']];
      const capacity = termMax('OP.HMI.+');
      const accepted = checkImport(importExample).ok.length;
      // Only vary the manual checkbox in the same state used by the reference score test.
      S.elapsed = 1000;
      S.usedFill = false;
      S.selfChk = { '1-4': false };
      const unchecked = scoreSheet().total;
      S.selfChk['1-4'] = true;
      const checked = scoreSheet().total;
      const checks = Object.values(getChecks().res);
      const judge = Object.values(getJudge().res);
      const diagnostics = {
        importExample, capacity, accepted, mounted: mountingComplete(), unchecked, checked,
        circuitPasses: checks.filter(c => c.ok).length, circuitChecks: checks.length,
        judgePasses: judge.filter(c => c.ok).length, judgeChecks: judge.length
      };
      return { version: APP_VER.v, pins, pairs, external, panel: PANEL, lessons: LESSONS.length, diagnostics };
    });
    const { pins, pairs, external } = example;
    const current = new Map(pins.map(pin => [pin.id, pin]));
    const old = legacy.devices.flatMap(d => d.terminals.map(t =>
      ({ id: d.name + '.' + t.k, x: d.x + t.x, y: d.y + t.y })));
    const oldIds = new Set(old.map(p => p.id));
    if (!pins.length || !pairs.length || !old.length || current.size !== pins.length || oldIds.size !== old.length) {
      throw Error('Missing example data or duplicate terminal IDs');
    }
    const endpoints = pairs.flat().concat(external);
    const missing = endpoints.filter(id => !current.has(id));
    if (missing.length) throw Error('Example uses unknown terminal IDs: ' + missing.join(', '));
    const groupByDevice = ids => {
      const counts = {};
      for (const id of ids) {
        const key = id.split('.')[0];
        counts[key] = (counts[key] || 0) + 1;
      }
      return counts;
    };
    const shared = old.filter(p => current.has(p.id));
    const moved = shared.filter(p => {
      const q = current.get(p.id);
      return Math.hypot(p.x - q.x, p.y - q.y) > 1e-6;
    });
    const absent = pins.map(p => p.id).filter(id => !oldIds.has(id));
    const used = pins.filter(p => p.load > 0);
    const multiple = used.filter(p => p.load > 1);
    console.log(JSON.stringify({
      html: example.version, reference: reference.sourceVersion, panel: example.panel,
      lessons: example.lessons, htmlPointsWithRearAndLeads: pins.length,
      legacyPanelPoints: old.length, matchingIds: shared.length,
      legacyOnly: old.filter(p => !current.has(p.id)).map(p => p.id),
      changedXY: groupByDevice(moved.map(p => p.id)), htmlOnly: groupByDevice(absent),
      wires: pairs.length, externalLeads: external.length,
      wiresMissingAtLeastOneLegacyPin: pairs.filter(pair => pair.some(id => !oldIds.has(id))).length,
      usedPinsMissingFromLegacy: groupByDevice(used.filter(p => !oldIds.has(p.id)).map(p => p.id)),
      multiWirePins: multiple.length, multiWireSharedPins: multiple.filter(p => oldIds.has(p.id)).length,
      multiWireExamples: multiple.slice(0, 5).map(p => p.id),
      overHtmlCapacity: used.filter(p => p.load > p.capacity).map(p => p.id),
      diagnostics: example.diagnostics
    }, null, 2));
  } finally {
    await browser.close();
  }
}
main().catch(error => { console.error(error); process.exitCode = 1; });
