/**
 * Simulation of in-game image prefetch (spec 015). Not a real test.
 *
 * Runs the real city-alert services/contentCache.ts against a fake
 * expo-file-system with modelled native and network latency, on fake timers.
 * No network, no device.
 *
 * Run: copy this file to city-alert/__tests__/sim/ and
 *   SIZES_JSON=<abs path>/kauno-burtininkas-sizes.json npx vitest run __tests__/sim/prefetchSim.test.ts
 * then delete __tests__/sim/ again.
 *
 * Limits of the model: every download gets a fixed per-stream speed, so it
 * overstates the gain of the worker pool on a bandwidth-bound connection
 * (in reality 4 streams share one link). The "fs" cost is modelled as one
 * block that is either serial or parallel; on a device most of it is the
 * JS <-> native round trip, which overlaps when calls are issued together
 * (see spec §3.1), so the "parallel" rows are the closer ones.
 */
import { describe, test, vi } from 'vitest';
import { readFileSync } from 'fs';

const SIZES: [string, number][] = JSON.parse(readFileSync(process.env.SIZES_JSON!, 'utf8'));

const cfg = {
  nativeMs: 3, // one FS call
  serialNative: true, // native FS calls queue behind each other
  rttMs: 120,
  perStreamBytesPerMs: 500, // 0.5 MB/s per download
  cached: new Set<string>(),
};
const ev = { firstDownloadAt: -1, firstDoneAt: -1 };
let busyUntil = 0;

const nativeCall = <T>(value: () => T): Promise<T> => {
  const now = Date.now();
  const start = cfg.serialNative ? Math.max(now, busyUntil) : now;
  busyUntil = start + cfg.nativeMs;
  return new Promise((resolve) => setTimeout(() => resolve(value()), busyUntil - now));
};
const sizeOf = (path: string) => SIZES.find(([n]) => path.endsWith('/' + n))?.[1] ?? 100_000;

vi.mock('expo-file-system/legacy', () => ({
  documentDirectory: '/doc/',
  getInfoAsync: (p: string) =>
    nativeCall(() => {
      if (p.endsWith('.tmp')) return { exists: true, isDirectory: false, size: 1 };
      if (p.endsWith('/') || !/\.\w+$/.test(p)) return { exists: true, isDirectory: true };
      return { exists: cfg.cached.has(p), isDirectory: false };
    }),
  makeDirectoryAsync: () => nativeCall(() => undefined),
  deleteAsync: () => nativeCall(() => undefined),
  moveAsync: ({ to }: { to: string }) =>
    nativeCall(() => {
      cfg.cached.add(to);
      if (ev.firstDoneAt < 0) ev.firstDoneAt = Date.now();
    }),
  downloadAsync: (_url: string, tmp: string) => {
    if (ev.firstDownloadAt < 0) ev.firstDownloadAt = Date.now();
    const ms = cfg.rttMs + sizeOf(tmp.replace(/\.tmp$/, '')) / cfg.perStreamBytesPerMs;
    return new Promise((r) => setTimeout(() => r({ status: 200 }), ms));
  },
}));
vi.mock('../../utils/logger', () => ({
  getLogger: () => ({ info() {}, warn() {}, error() {}, debug() {} }),
}));

const cc = await import('../../services/contentCache');
const PATHS = SIZES.map(([n]) => n);

// Proposal A (§3.1): checks in parallel, order kept
async function variantParallelChecks(paths: string[]) {
  const flags = await Promise.all(paths.map((p) => cc.isContentCached('image', 'kauno', p)));
  const uncached = paths.filter((_, i) => !flags[i]);
  return cc.downloadContentInChunks('image', 'kauno', uncached);
}
// Proposal A + B (§3.2): parallel checks + worker pool of 4, no pause between chunks.
// Uses ensureContentCached, so each file gets one extra check (slightly pessimistic).
async function variantPool(paths: string[]) {
  const flags = await Promise.all(paths.map((p) => cc.isContentCached('image', 'kauno', p)));
  const queue = paths.filter((_, i) => !flags[i]);
  const worker = async () => {
    while (queue.length) await cc.ensureContentCached('image', 'kauno', queue.shift()!);
  };
  await Promise.all([worker(), worker(), worker(), worker()]);
}

async function run(name: string, fn: () => Promise<unknown>, prefill: boolean) {
  vi.useFakeTimers({ toFake: ['setTimeout', 'Date'] });
  vi.setSystemTime(0);
  busyUntil = 0;
  ev.firstDownloadAt = -1;
  ev.firstDoneAt = -1;
  cfg.cached = new Set(prefill ? PATHS.map((p) => cc.getCachedContentPath('image', 'kauno', p)) : []);
  let doneAt = -1;
  const p = fn().then(() => (doneAt = Date.now()));
  await vi.runAllTimersAsync();
  await p;
  vi.useRealTimers();
  return { name, firstDownload: ev.firstDownloadAt, firstFileReady: ev.firstDoneAt, total: doneAt };
}

describe('prefetch simulation', () => {
  test('scenarios', async () => {
    const rows: unknown[] = [];
    for (const nativeMs of [3, 10]) {
      for (const serial of [true, false]) {
        for (const [net, bpms] of [['4G 0.5MB/s/stream', 500], ['weak 0.1MB/s/stream', 100]] as const) {
          for (const prefill of [false, true]) {
            if (prefill && net.startsWith('weak')) continue; // network unused when cached
            Object.assign(cfg, { nativeMs, serialNative: serial, perStreamBytesPerMs: bpms });
            const label = `fs=${nativeMs}ms ${serial ? 'serial' : 'parallel'} | ${prefill ? 'ALL CACHED' : net}`;
            for (const [vName, v] of [
              ['now', () => cc.prefetchChallengeContent('image', 'kauno', PATHS)],
              ['A', () => variantParallelChecks(PATHS)],
              ['A+B', () => variantPool(PATHS)],
            ] as const) {
              rows.push({ scenario: label, ...(await run(vName, v, prefill)) });
            }
          }
        }
      }
    }
    console.table(rows);
  }, 120_000);
});
