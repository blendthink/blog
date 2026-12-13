import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {once} from 'node:events';
import {mkdtemp, rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {setTimeout as delay} from 'node:timers/promises';

const [chromePath, baseUrl] = process.argv.slice(2);
if (!chromePath || !baseUrl) {
  throw new Error('Usage: node benchmark.mjs <Chrome executable> <local HTTP URL>');
}
const origin = new URL(baseUrl).origin;
const profile = await mkdtemp(join(tmpdir(), 'blog-canvas-chrome-'));
const chrome = spawn(
  chromePath,
  [
    '--headless',
    '--no-first-run',
    '--no-default-browser-check',
    '--disable-background-networking',
    '--remote-debugging-pipe',
    `--user-data-dir=${profile}`,
    'about:blank',
  ],
  {stdio: ['ignore', 'ignore', 'ignore', 'pipe', 'pipe']},
);
const chromeClosed = once(chrome, 'close');
let id = 0;
let buffer = '';
let sessionId;
const pending = new Map();
chrome.stdio[4].setEncoding('utf8');
chrome.stdio[4].on('data', incoming => {
  buffer += incoming;
  for (;;) {
    const first = buffer.indexOf('\0');
    if (first === -1) break;
    const message = JSON.parse(buffer.slice(0, first));
    buffer = buffer.slice(first + 1);
    if (message.id) {
      const request = pending.get(message.id);
      if (request) {
        pending.delete(message.id);
        message.error ? request.reject(Error(JSON.stringify(message.error))) : request.resolve(message.result);
      }
    }
    if (message.sessionId === sessionId && message.method === 'Runtime.consoleAPICalled' && message.params.type === 'error') {
      console.error(message.params.args.map(value => value.value ?? value.description).join(' '));
    }
  }
});
function call(method, params = {}, useSession = true) {
  return new Promise((resolveCall, reject) => {
    const cmd = {id: ++id, method, params, ...(useSession && sessionId ? {sessionId} : {})};
    const timer = setTimeout(() => { pending.delete(cmd.id); reject(Error(method + ' timed out')); }, 25000);
    pending.set(cmd.id, {resolve: r => { clearTimeout(timer); resolveCall(r); }, reject: e => { clearTimeout(timer); reject(e); }});
    chrome.stdio[3].write(JSON.stringify(cmd) + '\0');
  });
}
async function evaluate(expression) {
  const value = await call('Runtime.evaluate', {expression, returnByValue: true});
  if (value.exceptionDetails) throw Error(JSON.stringify(value.exceptionDetails));
  return value.result.value;
}
async function waitFor(expression, timeout = 20000) {
  const until = Date.now() + timeout;
  while (Date.now() < until) {
    const value = await evaluate(expression).catch(() => false);
    if (value) return value;
    await delay(25);
  }
  throw Error('Missing ' + expression);
}
const collector = `new Promise((resolve, reject) => {
  const mark = name => performance.getEntriesByName(name, 'mark').at(-1)?.startTime;
  const timestamps = [];
  const timeout = setTimeout(() => {
    cancelAnimationFrame(frame);
    reject(new Error('Missing benchmark-end'));
  }, 12000);
  let frame = requestAnimationFrame(function sample(timestamp) {
    timestamps.push(timestamp);
    const end = mark('benchmark-end');
    if (end === undefined) {
      frame = requestAnimationFrame(sample);
      return;
    }
    clearTimeout(timeout);
    const start = mark('benchmark-start');
    const frames = timestamps.filter(time => time >= start && time <= end);
    resolve({frameIntervals: frames.slice(1).map((time, i) => time - frames[i]), animationFrames: timestamps.length});
  });
  startCanvasBenchmark();
})`;

async function metrics() {
  const {metrics} = await call('Performance.getMetrics');
  return Object.fromEntries(metrics.map(({name,value}) => [name,value]));
}

try {
  const version = await call('Browser.getVersion', {}, false);
  console.log(JSON.stringify({browser: version.product}));
  const trials = 3;
  const counts = [96, 384, 1536, 6144];
  const cases = [
    {mode: 'live'},
    {mode: 'frozen', ratio: 1},
    {mode: 'snapshot', ratio: 1},
    {mode: 'boundary'},
    {mode: 'frozen', ratio: 2},
    {mode: 'snapshot', ratio: 2},
    {mode: 'frozen', ratio: 3},
    {mode: 'snapshot', ratio: 3},
  ];
  for (let trial = 0; trial < trials; trial++) {
    for (const tiles of (trial % 2 ? [...counts].reverse() : counts)) {
      const offset = trial * 3 % cases.length;
      const orderedCases = cases.slice(offset).concat(cases.slice(0, offset));
      for (const {mode, ratio} of orderedCases) {
        const {browserContextId} = await call('Target.createBrowserContext', {}, false);
        try {
          const {targetId} = await call('Target.createTarget', {
            browserContextId, url: 'about:blank',
          }, false);
          ({sessionId} = await call('Target.attachToTarget', {
            targetId, flatten: true,
          }, false));
          await call('Page.enable');
          await call('Runtime.enable');
          await call('Performance.enable');
          await call('Emulation.setDeviceMetricsOverride', {
            width: 1000, height: 720, deviceScaleFactor: 1, mobile: false,
          });
          const params = new URLSearchParams({benchmark: '1', tiles, mode});
          if (ratio !== undefined) params.set('ratio', ratio);
          const url = `${origin}/?${params}`;
          await call('Page.navigate', {url});
          await waitFor(`location.href === ${JSON.stringify(url)} && performance.getEntriesByName('benchmark-ready').length === 1`);
          await delay(150);
          const before = await metrics();
          const result = await call('Runtime.evaluate', {
            expression: collector, returnByValue: true, awaitPromise: true,
          });
          if (result.exceptionDetails) throw Error(JSON.stringify(result.exceptionDetails));
          const {frameIntervals, animationFrames} = result.result.value;
          assert.ok(frameIntervals.length >= 20 && frameIntervals.every(value => value > 0));
          const after = await metrics();
          const capture = mode === 'frozen'
            ? await evaluate("performance.getEntriesByName('capture-complete')[0].startTime - performance.getEntriesByName('capture-requested')[0].startTime")
            : null;
          await call('HeapProfiler.collectGarbage');
          const {JSHeapUsedSize: heapBytes} = await metrics();
          assert.ok(heapBytes > 0);
          const taskMsPerFrame = (after.TaskDuration - before.TaskDuration) * 1000
            / animationFrames;
          console.log(JSON.stringify({trial,tiles,mode,ratio,frameIntervals,taskMsPerFrame,capture,heapBytes}));
        } finally {
          await call('Target.disposeBrowserContext', {browserContextId}, false);
          sessionId = undefined;
        }
      }
    }
  }
} finally {
  await call('Browser.close', {}, false).catch(() => {});
  await chromeClosed;
  await rm(profile, {recursive:true, force:true});
}
