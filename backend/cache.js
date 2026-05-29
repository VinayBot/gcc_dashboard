/**
 * Tiny in-memory TTL cache.
 * Dashboards typically need "near real-time" rather than "every-keystroke real-time" —
 * a 30s cache cuts warehouse cost dramatically without changing the user experience.
 */
const store = new Map();
const TTL_SECONDS = parseInt(process.env.CACHE_TTL || '30', 10);

function get(key) {
  const entry = store.get(key);
  if (!entry) return null;
  if (Date.now() > entry.expiresAt) {
    store.delete(key);
    return null;
  }
  return entry.value;
}

function set(key, value, ttlSeconds = TTL_SECONDS) {
  store.set(key, { value, expiresAt: Date.now() + ttlSeconds * 1000 });
}

function invalidate(prefix = '') {
  for (const k of store.keys()) {
    if (k.startsWith(prefix)) store.delete(k);
  }
}

module.exports = { get, set, invalidate };
