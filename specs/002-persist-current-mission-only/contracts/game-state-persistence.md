# Contract: Game State Persistence Helpers

**Feature**: 002-persist-current-mission-only
**Kind**: internal TypeScript module contract. There is no HTTP API: the feature has no backend or network surface.
**Module**: `city-alert/utils/gameStatePersistence.ts` (new, pure, no React or Expo imports)

---

## `selectPersistedMissionContent(state)`

```ts
function selectPersistedMissionContent(state: {
  currentChallenge: string | null;
  cachedTasks: Record<string, Task[]>;
}): { cachedTasks: Record<string, Task[]> };
```

- Returns `{ cachedTasks: { [currentChallenge]: tasks } }` when `currentChallenge` is set and `cachedTasks[currentChallenge]` is a non-empty array.
- Otherwise returns `{ cachedTasks: {} }`.
- Never returns `cachedChallenges`.
- Used inside `partialize` in `store/useGameStore.ts` as `...selectPersistedMissionContent(state)`, replacing the `cachedChallenges` / `cachedTasks` lines.

## `fillFromSyncCopy(state, copy)`

```ts
function fillFromSyncCopy(
  state: { cachedChallenges: Challenge[]; cachedTasks: Record<string, Task[]> },
  copy: { challenges: Challenge[]; tasks: Record<string, Task[]> } | null
): { changed: boolean; cachedChallenges: Challenge[]; cachedTasks: Record<string, Task[]> };
```

- Implements the merge rule in [data-model.md §4](../data-model.md).
- `changed === false` means the original references are returned and the caller does not call `set()`.

## `createSizeLoggingStorage(storage, options?)`

```ts
function createSizeLoggingStorage(
  storage: StateStorage,
  options?: { enabled?: boolean; log?: (message: string) => void }
): StateStorage;
```

- `enabled` defaults to `__DEV__`. When it is false, the function returns `storage` itself, so production has no wrapper.
- When enabled, `setItem(name, value)` calls `log(\`Saved ${name}: ${kb} KB\`)` and then delegates. `getItem` and `removeItem` delegate unchanged.
- Used as `storage: createJSONStorage(() => createSizeLoggingStorage(AsyncStorage))` (FR-011).

---

## Store action: `restoreFromSyncCopy(): Promise<void>` (`store/useGameStore.ts`)

1. `copy = await services/dataSync.loadCachedData()`. Errors are caught and treated as `null`.
2. If `copy === null`: `set({ _syncCopyMissing: true })`, then `log.warn('Sync copy missing after restore …')`.
3. Else: `result = fillFromSyncCopy(get(), copy)`. If `result.changed`, `set({ cachedChallenges, cachedTasks })`. Then `set({ _syncCopyMissing: false })` only if it was `true`.
4. Never touches `challengeData`, `currentChallenge`, `lastSyncTime` or progress fields.

Called once from `onRehydrateStorage`, deferred with `setTimeout(…, 0)`, after every successful hydration.

`performSync` additionally sets `_syncCopyMissing: false` on success.

## Screen contract: `app/challenges/index.tsx`

- New effect: `if (cachedChallenges.length === 0 && syncCopyMissing && !isSyncing && !syncStartedRef.current) { syncStartedRef.current = true; performSync(); }`.
- The ref allows **one attempt per mount**. Without it, a failed sync offline would flip `isSyncing` back to `false` and retrigger the effect in a loop. A failure shows the existing error state (`syncError`, `:437`). Going back and reopening the screen retries.
- Rendering order stays as today: syncing → error → empty → list. The empty state can therefore appear only if a sync finished without missions and without an error, which is today's behaviour.
