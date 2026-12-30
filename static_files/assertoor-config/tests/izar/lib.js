// Helpers of the Izar tests, which load them with require("/tests/izar/lib.js")(clients).
// clients: the goodClients output of check_clients_are_healthy, a list of {name, clRpcUrl, elRpcUrl}.
// The tests read the beacon API directly, because assertoor's own consensus client does not decode Izar yet.
const fs = require("fs");
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

module.exports = (clients) => {
  // null for a 404. Other errors are retried, so that one slow answer fails no test.
  const request = async (url, body) => {
    for (let tries = 1; ; tries++) {
      let error;
      try {
        const r = await fetch(url, {
          signal: AbortSignal.timeout(10000),
          headers: { "content-type": "application/json" },
          ...(body && { method: "POST", body: JSON.stringify(body) }),
        });
        if (r.status === 404) return null;
        if (r.ok) return await r.json();
        error = `${r.status} ${(await r.text()).slice(0, 200)}`;
      } catch (e) {
        error = String(e.cause?.code ?? e);
      }
      if (tries === 5) throw new Error(`${url}: ${error}`);
      await sleep(2000);
    }
  };
  const cl = async (client, path, body) => (await request(client.clRpcUrl.replace(/\/$/, "") + path, body))?.data ?? null;
  const rpc = async (client, method, ...params) => {
    const r = await request(client.elRpcUrl, { jsonrpc: "2.0", id: 1, method, params });
    if (r.error) throw new Error(`${client.name} ${method}: ${r.error.message}`);
    return r.result;
  };

  let network;
  const chain = async () => {
    if (network) return network;
    const spec = await cl(clients[0], "/eth/v1/config/spec");
    const genesis = await cl(clients[0], "/eth/v1/beacon/genesis");
    const slotsPerEpoch = Number(spec.SLOTS_PER_EPOCH);
    network = {
      genesisMs: Number(genesis.genesis_time) * 1000,
      slotMs: Number(spec.SLOT_DURATION_MS ?? spec.SECONDS_PER_SLOT * 1000),
      slotsPerEpoch,
      heze: Number(spec.HEZE_FORK_EPOCH) * slotsPerEpoch,
      izar: Number(spec.IZAR_FORK_EPOCH) * slotsPerEpoch,
      izarVersion: spec.IZAR_FORK_VERSION,
    };
    return network;
  };
  const currentSlot = async () => Math.floor((Date.now() - (await chain()).genesisMs) / (await chain()).slotMs);
  // Returns two thirds into `slot`, when its block has arrived.
  const waitForSlot = async (slot) => {
    const { genesisMs, slotMs } = await chain();
    const until = genesisMs + (slot + 2 / 3) * slotMs;
    if (until > Date.now()) console.log(`waiting for slot ${slot}, ${Math.ceil((until - Date.now()) / 1000)} seconds`);
    while (until > Date.now()) await sleep(Math.min(until - Date.now(), 60000));
  };
  const validators = async (client, state) =>
    new Map((await cl(client, `/eth/v1/beacon/states/${state}/validators`)).map((v) => [Number(v.index), v]));
  // Registrations by validator index. null when the client has no such endpoint.
  const registrations = async (client, state, indices) => {
    const list = await cl(client, `/eth/v1/beacon/states/${state}/validator_pq_registrations`, { ids: indices.map(String) });
    return list && new Map(list.map((r) => [Number(r.validator_index), r]));
  };
  // The registrations that the package signed: one per validator, in the order of their indices.
  const signedRegistrations = (path) => fs.readFileSync(path, "utf8").trim().split("\n").map((line) => JSON.parse(line));

  const failures = [];
  const check = (ok, message) => {
    console.log(`${ok ? "ok  " : "FAIL"} ${message}`);
    if (!ok) failures.push(message);
  };
  const finish = () => {
    if (failures.length) throw new Error(`${failures.length} checks failed: ${failures.join("; ")}`);
  };
  const list = (indices) => (indices.length > 12 ? `${indices.slice(0, 12)}... (${indices.length})` : `[${indices}]`);
  return { clients, cl, rpc, chain, currentSlot, waitForSlot, validators, registrations, signedRegistrations, check, finish, list };
};
