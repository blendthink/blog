import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {once} from 'node:events';
import {mkdtemp, rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {setTimeout as delay} from 'node:timers/promises';

const [chromePath, baseUrl, option] = process.argv.slice(2);
const measureMemory = option === '--memory';
const traceDraws = option === '--trace-draws';
if (!chromePath || !baseUrl || (option !== undefined && !measureMemory && !traceDraws)) {
  throw new Error('Usage: node benchmark.mjs <Chrome executable> <local HTTP URL> [--memory | --trace-draws]');
}
const origin = new URL(baseUrl).origin;
async function withChrome(run) {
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
  let traceFinished;
  const pending = new Map();
  chrome.stdio[4].setEncoding('utf8');
  chrome.stdio[4].on('data', incoming => {
    buffer += incoming;
    for (;;) {
      const first = buffer.indexOf('\0');
      if (first === -1) break;
      const message = JSON.parse(buffer.slice(0, first));
      buffer = buffer.slice(first + 1);
      if (message.method === 'Tracing.tracingComplete') {
        traceFinished?.(message.params.stream);
      }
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
  async function evaluate(expression, awaitPromise = false) {
    const value = await call('Runtime.evaluate', {expression, returnByValue: true, awaitPromise});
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

  async function gpuMemory() {
    const {processInfo} = await call('SystemInfo.getProcessInfo', {}, false);
    const gpuProcess = processInfo.find(process => process.type.toLowerCase() === 'gpu');
    assert.ok(gpuProcess, 'Chrome did not report a GPU process');

    await call('Tracing.start', {
      transferMode: 'ReturnAsStream',
      traceConfig: {
        includedCategories: ['disabled-by-default-memory-infra'],
        memoryDumpConfig: {triggers: []},
      },
    }, false);

    const streamReady = new Promise(resolve => { traceFinished = resolve; });
    let dump;
    try {
      dump = await call('Tracing.requestMemoryDump', {levelOfDetail: 'detailed'}, false);
    } finally {
      await call('Tracing.end', {}, false);
    }
    const stream = await Promise.race([
      streamReady,
      delay(25000, undefined, {ref: false}).then(() => {
        throw new Error('Timed out waiting for the Chrome memory trace');
      }),
    ]);
    traceFinished = undefined;
    assert.ok(stream, 'Chrome did not return a trace stream');
    const chunks = [];
    try {
      let part;
      do {
        part = await call('IO.read', {handle: stream}, false);
        chunks.push(Buffer.from(part.data, part.base64Encoded ? 'base64' : 'utf8'));
      } while (!part.eof);
    } finally {
      await call('IO.close', {handle: stream}, false);
    }

    assert.ok(dump.success, 'Chrome could not collect a memory dump');
    const {traceEvents} = JSON.parse(Buffer.concat(chunks).toString());
    const gpuTotals = traceEvents
      .filter(event => event.pid === gpuProcess.id)
      .map(event => event.args?.dumps?.allocators?.gpu?.attrs?.size)
      .filter(size => size?.units === 'bytes');
    assert.equal(gpuTotals.length, 1, 'Expected one GPU process allocation total');
    const bytes = Number.parseInt(gpuTotals[0].value, 16);
    assert.ok(Number.isSafeInteger(bytes) && bytes >= 0, 'Invalid GPU allocation size');
    return {pid: gpuProcess.id, bytes};
  }

  try {
    return await run({
      call,
      evaluate,
      waitFor,
      gpuMemory,
      setSession: value => { sessionId = value; },
    });
  } finally {
    await call('Browser.close', {}, false).catch(() => {});
    await chromeClosed;
    await rm(profile, {recursive:true, force:true});
  }
}

// Inject only for diagnostics. Counting commands would affect benchmark timings.
function installDrawTrace() {
  let stats;
  let pictures;
  globalThis.readCanvasDraws = () => {
    const result = stats;
    stats = {rects: 0, pictures: 0, repeatedPictures: 0, imagesBySize: {}};
    pictures = new WeakSet();
    return result;
  };
  globalThis.readCanvasDraws();

  const methods = {
    drawRect() { stats.rects++; },
    drawPicture(picture) {
      stats.pictures++;
      if (pictures.has(picture)) stats.repeatedPictures++;
      pictures.add(picture);
    },
  };
  function countImage(image) {
    const size = `${image.width()}x${image.height()}`;
    stats.imagesBySize[size] = (stats.imagesBySize[size] ?? 0) + 1;
  }
  for (const name of ['drawImageOptions', 'drawImageCubic', 'drawImageRectOptions', 'drawImageRectCubic']) {
    methods[name] = countImage;
  }

  // Flutter's loader assigns the initialized CanvasKit module before drawing.
  let canvasKit;
  Object.defineProperty(globalThis, 'flutterCanvasKit', {
    configurable: true,
    get: () => canvasKit,
    set(module) {
      canvasKit = module;
      const canvas = module.Canvas.prototype;
      for (const [name, count] of Object.entries(methods)) {
        const draw = canvas[name];
        if (typeof draw !== 'function') throw new Error(`CanvasKit does not expose ${name}`);
        canvas[name] = function (first, ...rest) {
          const result = draw.call(this, first, ...rest);
          count(first);
          return result;
        };
      }
    },
  });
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

async function metrics(call) {
  const {metrics} = await call('Performance.getMetrics');
  return Object.fromEntries(metrics.map(({name, value}) => [name, value]));
}

async function measure({call, evaluate, waitFor, gpuMemory, setSession}, condition) {
  const {tiles, mode, ratio} = condition;
  const {browserContextId} = await call('Target.createBrowserContext', {}, false);
  try {
    const {targetId} = await call('Target.createTarget', {
      browserContextId, url: 'about:blank',
    }, false);
    const {sessionId} = await call('Target.attachToTarget', {
      targetId, flatten: true,
    }, false);
    setSession(sessionId);
    await call('Page.enable');
    await call('Runtime.enable');
    await call('Performance.enable');
    await call('Emulation.setDeviceMetricsOverride', {
      width: 1000, height: 720, deviceScaleFactor: 1, mobile: false,
    });
    if (traceDraws) {
      await call('Page.addScriptToEvaluateOnNewDocument', {source: `(${installDrawTrace})()`});
    }
    let gpuBefore;
    if (measureMemory) {
      await evaluate('new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(() => resolve(true))))', true);
      gpuBefore = await gpuMemory();
    }
    const params = new URLSearchParams({benchmark: '1', tiles, mode});
    if (ratio !== undefined) params.set('ratio', ratio);
    const url = `${origin}/?${params}`;
    await call('Page.navigate', {url});
    await waitFor(`location.href === ${JSON.stringify(url)} && performance.getEntriesByName('benchmark-ready').length === 1`);
    await delay(150);
    const setupDraws = traceDraws ? await evaluate('readCanvasDraws()') : null;
    const readWasmCapacity = () =>
      evaluate('globalThis.flutterCanvasKit?.HEAPU8?.buffer.byteLength ?? null');
    const wasmReadyBytes = measureMemory ? await readWasmCapacity() : null;
    const before = await metrics(call);
    const result = await call('Runtime.evaluate', {
      expression: collector, returnByValue: true, awaitPromise: true,
    });
    if (result.exceptionDetails) throw Error(JSON.stringify(result.exceptionDetails));
    const {frameIntervals, animationFrames} = result.result.value;
    assert.ok(frameIntervals.length >= 20 && frameIntervals.every(value => value > 0));
    if (traceDraws) {
      const animationDraws = await evaluate('readCanvasDraws()');
      assert.ok(setupDraws.pictures > 0 && animationDraws.pictures > 0, 'CanvasKit draw tracing is inactive');
      console.log(JSON.stringify({tiles, mode, ratio, animationFrames, setupDraws, animationDraws}));
      return;
    }
    const after = await metrics(call);
    const capture = mode === 'frozen' || mode === 'boundary-image'
      ? await evaluate("performance.getEntriesByName('capture-complete')[0].startTime - performance.getEntriesByName('capture-requested')[0].startTime")
      : null;
    await call('HeapProfiler.collectGarbage');
    const {JSHeapUsedSize: heapBytes} = await metrics(call);
    assert.ok(heapBytes > 0);
    const taskMsPerFrame = (after.TaskDuration - before.TaskDuration) * 1000 / animationFrames;
    const sample = {...condition, frameIntervals, taskMsPerFrame, capture, heapBytes};
    if (measureMemory) {
      const wasmAfterBytes = await readWasmCapacity();
      const gpuAfter = await gpuMemory();
      assert.ok(wasmReadyBytes > 0 && wasmAfterBytes > 0, 'CanvasKit heap is unavailable');
      assert.equal(gpuAfter.pid, gpuBefore.pid, 'GPU process changed during the trial');
      sample.memory = {
        wasmReadyBytes,
        wasmAfterBytes,
        chromeGpuBlankBytes: gpuBefore.bytes,
        chromeGpuAfterBytes: gpuAfter.bytes,
      };
    }
    console.log(JSON.stringify(sample));
  } finally {
    await call('Target.disposeBrowserContext', {browserContextId}, false);
    setSession(undefined);
  }
}

function* conditions() {
  const counts = [96, 384, 1536, 6144];
  const cases = [
    {mode: 'live'},
    {mode: 'frozen', ratio: 1},
    {mode: 'snapshot', ratio: 1},
    {mode: 'boundary-image', ratio: 1},
    {mode: 'boundary'},
    {mode: 'frozen', ratio: 2},
    {mode: 'snapshot', ratio: 2},
    {mode: 'boundary-image', ratio: 2},
    {mode: 'frozen', ratio: 3},
    {mode: 'snapshot', ratio: 3},
    {mode: 'boundary-image', ratio: 3},
  ];
  const trials = traceDraws ? 1 : 3;
  for (let trial = 0; trial < trials; trial++) {
    for (const tiles of (trial % 2 ? [...counts].reverse() : counts)) {
      const offset = trial * 3 % cases.length;
      const orderedCases = cases.slice(offset).concat(cases.slice(0, offset));
      for (const renderCase of orderedCases) {
        yield {trial, tiles, ...renderCase};
      }
    }
  }
}

async function printBrowser(call) {
  const version = await call('Browser.getVersion', {}, false);
  let renderer;
  if (measureMemory) {
    const {gpu} = await call('SystemInfo.getInfo', {}, false);
    renderer = gpu.auxAttributes?.glRenderer;
  }
  console.log(JSON.stringify({browser: version.product, renderer}));
}

if (measureMemory || traceDraws) {
  for (const [index, condition] of [...conditions()].entries()) {
    await withChrome(async chrome => {
      if (index === 0) await printBrowser(chrome.call);
      await measure(chrome, condition);
    });
  }
} else {
  await withChrome(async chrome => {
    await printBrowser(chrome.call);
    for (const condition of conditions()) {
      await measure(chrome, condition);
    }
  });
}
