// Preload for test runs: any connection or DNS lookup outside this machine throws.
// Use: NODE_OPTIONS="--require <path>/city-mission-hub/tools/block-net.cjs" npx jest ...
// Loopback (localhost, 127.x, ::1) and Unix sockets stay allowed, so a local Postgres works.
const net = require('node:net');
const dns = require('node:dns');

// 0.0.0.0 and :: are this machine's own "any" address: server.listen() looks them up
// (src/server.js binds 0.0.0.0), and a connection to them stays local.
const LOOPBACK = new Set(['localhost', '::1', '0:0:0:0:0:0:0:1', '0.0.0.0', '::']);
const isLoopback = (host) => !host || LOOPBACK.has(host) || /^127\./.test(host);

function blocked(target) {
  const error = new Error(`block-net: outside connection blocked (${target})`);
  error.code = 'EBLOCKEDNET';
  return error;
}

const connect = net.Socket.prototype.connect;
// net.connect() passes its arguments already normalized, as one array [options, callback].
function connectOptions(args) {
  const first = Array.isArray(args[0]) ? args[0][0] : args[0];
  if (typeof first === 'object' && first !== null) return first;
  if (typeof first === 'string' && !/^\d+$/.test(first)) return { path: first };
  return { port: first, host: args[1] };
}

net.Socket.prototype.connect = function (...args) {
  const options = connectOptions(args);
  if (options.path === undefined && !isLoopback(options.host)) {
    throw blocked(`${options.host}:${options.port}`);
  }
  return connect.apply(this, args);
};

const lookup = dns.lookup;
dns.lookup = function (hostname, ...rest) {
  if (!isLoopback(hostname)) throw blocked(hostname);
  return lookup.call(this, hostname, ...rest);
};
