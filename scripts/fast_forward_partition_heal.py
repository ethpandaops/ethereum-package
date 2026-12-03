#!/usr/bin/env python3
"""R1 heal and gates for an ethereum-package fast_forward.partition enclave, run from the host.

usage: heal_and_gates.py ENCLAVE [--out DIR] [--a-node cl-1-...] [--pre-only] [--timeout S] [--vc-epochs N]

Pre-heal gates, then POST /lighthouse/add_peer on every B beacon node (pointing at one A beacon node with full
history), then post-heal gates read from the B nodes, their ELs and the engine snoopers between them. Writes
report.json into --out and exits non-zero if a gate fails.
"""
import argparse
import datetime
import json
import os
import re
import subprocess
import sys
import time
import urllib.request

# Set from the A node's /eth/v1/config/spec in main().
SLOTS = None
SECONDS_PER_SLOT = None
EL_TRANSIENT = ("ACCEPTED", "SYNCING")


def sh(*args, check=True):
    r = subprocess.run(args, capture_output=True, text=True)
    if check and r.returncode != 0:
        raise SystemExit(f"{' '.join(args)}: {r.stderr.strip()}")
    return r.stdout


def http(method, url, body=None, timeout=30):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(
        url,
        data=data,
        method=method,
        headers={"Content-Type": "application/json", "Accept": "application/json"},
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            raw = r.read()
            return r.status, json.loads(raw) if raw else None
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode(errors="replace")
    except Exception as e:
        return -1, repr(e)


def rpc(url, method, params):
    st, doc = http(
        "POST", url, {"jsonrpc": "2.0", "id": 1, "method": method, "params": params}
    )
    return doc.get("result") if st == 200 and isinstance(doc, dict) else None


class Enclave:
    def __init__(self, name):
        self.name = name
        self.services = {}
        for line in sh("kurtosis", "enclave", "inspect", name).splitlines():
            m = re.match(r"^[0-9a-f]{12}\s+(\S+)\s", line)
            if m:
                self.services[m.group(1)] = True

    def port(self, service, port_id):
        # Erigon serves JSON-RPC over HTTP on its ws-rpc port.
        if port_id == "rpc" and service.startswith("el-") and "-erigon-" in service:
            port_id = "ws-rpc"
        out = sh("kurtosis", "port", "print", self.name, service, port_id).strip()
        out = out.replace("ws://", "http://")
        return out if out.startswith("http") else "http://" + out

    # Kurtosis's log aggregator may be empty here, so read the container log directly (ANSI colours stripped).
    def logs(self, service):
        cid = sh(
            "docker",
            "ps",
            "-aq",
            "--filter",
            f"name=^{service}--",
            "--filter",
            f"label=com.kurtosistech.enclave-name={self.name}",
        ).split()
        r = subprocess.run(
            ["docker", "logs", cid[0]],
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
        )
        return re.sub(r"\x1b\[[0-9;]*m", "", r.stdout)

    def download(self, artifact, dest):
        if not os.path.exists(dest):
            sh("kurtosis", "files", "download", self.name, artifact, dest)
        return dest


class Gates:
    def __init__(self):
        self.results = []

    def check(self, name, ok, detail):
        self.results.append({"gate": name, "ok": bool(ok), "detail": detail})
        print(
            f"{'PASS' if ok else 'FAIL'} {name}: {json.dumps(detail, default=str)}",
            flush=True,
        )
        return ok


def head(beacon):
    st, doc = http("GET", beacon + "/eth/v1/beacon/headers/head")
    if st != 200:
        return None
    return {
        "slot": int(doc["data"]["header"]["message"]["slot"]),
        "root": doc["data"]["root"],
        "execution_optimistic": doc.get("execution_optimistic"),
    }


def finality(beacon):
    st, doc = http("GET", beacon + "/eth/v1/beacon/states/head/finality_checkpoints")
    if st != 200:
        return None
    d = doc["data"]
    return {
        "finalized": int(d["finalized"]["epoch"]),
        "finalized_root": d["finalized"]["root"],
        "justified": int(d["current_justified"]["epoch"]),
    }


def el_block(el, tag="latest"):
    r = rpc(el, "eth_getBlockByNumber", [tag, False])
    return (
        {"number": int(r["number"], 16), "hash": r["hash"], "parent": r["parentHash"]}
        if r
        else None
    )


def syncing(beacon):
    st, doc = http("GET", beacon + "/eth/v1/node/syncing")
    return doc["data"] if st == 200 else None


# rpc-snooper prints each request and response with a call id; pair them up into engine calls.
def snooper_calls(log):
    calls, pending = [], {}
    blocks = re.split(r"\n(?=\S.*?(?:REQUEST|RESPONSE|request|response))", log)
    for chunk in blocks:
        m = re.search(r"(REQUEST|RESPONSE|request|response)\D*?(\d+)", chunk)
        j = chunk.find("{")
        if not m or j < 0:
            continue
        try:
            doc, _ = json.JSONDecoder().raw_decode(chunk[j:])
        except ValueError:
            continue
        ts = re.search(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d+)?", chunk)
        if m.group(1).lower() == "request":
            call = {
                "id": m.group(2),
                "method": doc.get("method"),
                "params": doc.get("params"),
                "t": ts.group(0) if ts else None,
            }
            pending[m.group(2)] = call
            calls.append(call)
        elif m.group(2) in pending:
            pending.pop(m.group(2))["result"] = doc.get("result", doc.get("error"))
    return calls


def utc(stamp):
    return (
        datetime.datetime.fromisoformat(stamp)
        .replace(tzinfo=datetime.timezone.utc)
        .timestamp()
    )


def status_of(call):
    r = call.get("result")
    if not isinstance(r, dict):
        return None if r is None else f"error:{r}"
    if "payloadStatus" in r:
        return r["payloadStatus"].get("status")
    return r.get("status")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("enclave")
    ap.add_argument("--out", default=None)
    ap.add_argument("--a-node", default=None)
    ap.add_argument("--pre-only", action="store_true")
    ap.add_argument(
        "--resume",
        action="store_true",
        help="skip the pre-heal gates and the heal; read them from report.json",
    )
    ap.add_argument("--timeout", type=int, default=1800)
    ap.add_argument("--vc-epochs", type=int, default=3)
    args = ap.parse_args()
    out = args.out or f"{args.enclave}-r1"
    os.makedirs(out, exist_ok=True)
    enc = Enclave(args.enclave)
    gates = Gates()
    report = {"enclave": args.enclave, "started": time.time()}

    a_chain = json.load(
        open(enc.download("ff-chain", f"{out}/ff-chain") + "/manifest.json")
    )
    a_summary = json.load(open(f"{out}/ff-chain/summary.json"))
    b_dir = enc.download("ff-chain-b", f"{out}/ff-chain-b")
    b_chain = json.load(open(f"{b_dir}/manifest.json"))
    b_summary = json.load(open(f"{b_dir}/summary.json"))
    b_ic = json.load(open(f"{b_dir}/interchange.json"))
    watermark = json.load(
        open(enc.download("ff-watermark", f"{out}/ff-watermark") + "/interchange.json")
    )
    split = b_summary["split"]
    S = split["split_slot"]
    last_common_el = {
        "number": split["last_common_el_block_number"],
        "hash": split["last_common_el_block_hash"],
    }
    report["split"] = split
    report["a_split"] = a_summary.get("split")

    cls = sorted(s for s in enc.services if s.startswith("cl-"))
    vcs = sorted(s for s in enc.services if s.startswith("vc-"))
    beacon = {s: enc.port(s, "http") for s in cls}
    global SLOTS, SECONDS_PER_SLOT
    _, spec = http("GET", beacon[cls[0]] + "/eth/v1/config/spec")
    d = spec["data"]
    SLOTS = int(d["SLOTS_PER_EPOCH"])
    SECONDS_PER_SLOT = (
        int(d["SLOT_DURATION_MS"]) / 1000
        if "SLOT_DURATION_MS" in d
        else int(d["SECONDS_PER_SLOT"])
    )
    prior = json.load(open(f"{out}/report.json")) if args.resume else None
    if prior:
        b_cls = [n["cl"] for n in prior["nodes"]["b"]]
    else:
        # Branch B's beacon nodes are the ones whose head is a block of B's generated branch.
        b_roots = {b["root"] for b in b_chain if b["slot"] >= S}
        b_cls = [s for s in cls if (head(beacon[s]) or {}).get("root") in b_roots]
    a_cls = [s for s in cls if s not in b_cls]
    if not b_cls or not a_cls:
        sys.exit(f"need beacon nodes on both branches; A: {a_cls}, B: {b_cls}")
    a_node = args.a_node or a_cls[0]
    _, ai, acl, ael = a_node.split("-", 3)
    a_el_url = enc.port(f"el-{ai}-{ael}-{acl}", "rpc")
    b_nodes = []
    for s in b_cls:
        _, i, cl_type, el_type = s.split("-", 3)
        b_nodes.append(
            {
                "cl": s,
                "el_type": el_type,
                "el": f"el-{i}-{el_type}-{cl_type}",
                "snooper": f"snooper-engine-{i}-{cl_type}-{el_type}",
                "vc": next((v for v in vcs if v.split("-")[1] == i), None),
            }
        )
    for n in b_nodes:
        n["el_url"] = enc.port(n["el"], "rpc")
        n["el_version"] = rpc(n["el_url"], "web3_clientVersion", [])
    report["nodes"] = {"a_node": a_node, "a": a_cls, "b": b_nodes}

    if prior:
        if "heal_at" not in prior:
            sys.exit(f"{out}/report.json has no heal; rerun without --resume")
        for n, p in zip(b_nodes, prior["nodes"]["b"]):
            for k in (
                "pre_heal_calls",
                "pre_heal_el",
                "pre_heal_el_peers",
                "depth_el_blocks",
                "add_peer",
            ):
                n[k] = p.get(k)
        gates.results = [g for g in prior["gates"] if g["gate"].startswith("pre")]
        report.update(
            {
                k: prior[k]
                for k in ("heal_at", "depth_el_blocks", "a_el_head_at_heal")
                if k in prior
            }
        )
        first_a = next(b for b in a_chain if b["slot"] >= S)
        # The engine calls before the heal, re-read by timestamp (no A payload may reach a B EL before it).
        a_hashes = {b["el_block_hash"] for b in a_chain if b["slot"] >= S}
        for n in b_nodes:
            before = [
                c
                for c in snooper_calls(enc.logs(n["snooper"]))
                if c["t"] and utc(c["t"]) < report["heal_at"] - 1
            ]
            sent_a = [
                c
                for c in before
                if c["method"]
                and "newPayload" in c["method"]
                and c["params"]
                and c["params"][0].get("blockHash") in a_hashes
            ]
            gates.check(
                f"pre4b {n['el']} no A payloads before the heal (from the snooper)",
                before and not sent_a,
                {"calls_before_heal": len(before), "a_payloads": len(sent_a)},
            )
    else:
        # ---- Pre-heal gates
        pa = [
            (b["slot"], b["root"], b["el_block_hash"]) for b in a_chain if b["slot"] < S
        ]
        pb = [
            (b["slot"], b["root"], b["el_block_hash"]) for b in b_chain if b["slot"] < S
        ]
        gates.check(
            "pre1 prefixes match",
            pa == pb
            and a_summary["split"]["last_common_root"] == split["last_common_root"],
            {
                "prefix_blocks": len(pa),
                "last_common_slot": split["last_common_slot"],
                "last_common_el": last_common_el,
            },
        )

        fa = finality(beacon[a_node])
        gates.check(
            "pre2 A finalized past the split",
            fa and fa["finalized"] * SLOTS >= S + 2 * SLOTS,
            {"a_node": a_node, "finality": fa, "split_slot": S},
        )

        prefix_roots = {b["root"]: b for b in b_chain if b["slot"] < S}
        b_tip = b_chain[-1]
        for n in b_nodes:
            fb, hb = finality(beacon[n["cl"]]), head(beacon[n["cl"]])
            fin_block = prefix_roots.get(fb["finalized_root"]) if fb else None
            gates.check(
                f"pre3 {n['cl']} finalized in the prefix, head on B's tip",
                fb
                and fin_block is not None
                and hb
                and hb["root"] == b_tip["root"]
                and hb["slot"] >= S,
                {
                    "finality": fb,
                    "finalized_block_slot": fin_block and fin_block["slot"],
                    "head": hb,
                    "b_tip": {"slot": b_tip["slot"], "root": b_tip["root"]},
                },
            )
            latest, fin = el_block(n["el_url"]), el_block(n["el_url"], "finalized")
            n["pre_heal_el"] = latest
            calls = snooper_calls(enc.logs(n["snooper"]))
            a_hashes = {b["el_block_hash"] for b in a_chain if b["slot"] >= S}
            sent_a = [
                c
                for c in calls
                if c["method"]
                and "newPayload" in c["method"]
                and c["params"]
                and c["params"][0].get("blockHash") in a_hashes
            ]
            n["pre_heal_calls"] = len(calls)
            n["pre_heal_el_peers"] = rpc(n["el_url"], "net_peerCount", [])
            gates.check(
                f"pre4 {n['el']} at B's tip, finalized in the prefix, no A payloads",
                latest
                and latest["hash"] == b_tip["el_block_hash"]
                and fin
                and fin["number"] <= last_common_el["number"]
                and not sent_a
                and calls
                and n["pre_heal_el_peers"] in ("0x0", None),
                {
                    "latest": latest,
                    "el_peers": n["pre_heal_el_peers"],
                    "finalized": fin,
                    "b_tip_el": b_tip["el_block_hash"],
                    "a_payloads_sent": len(sent_a),
                    "snooper_calls": len(calls),
                },
            )

        fin_slot = min(
            (
                # An unknown finalized root (pre3 already failed) checks the range from genesis.
                prefix_roots.get(
                    (finality(beacon[n["cl"]]) or {}).get("finalized_root"),
                    {"slot": 0},
                )["slot"]
                for n in b_nodes
            ),
            default=0,
        )
        # A's canonical chain from B's finalized slot to A's head, generated and then live past the handover:
        # every block and its payload envelope, by the root the A node itself serves at each slot.
        missing, served = [], []
        for slot in range(fin_slot, (head(beacon[a_node]) or {"slot": 0})["slot"] + 1):
            st, doc = http("GET", f"{beacon[a_node]}/eth/v1/beacon/blocks/{slot}/root")
            if st != 200:
                continue
            root = doc["data"]["root"]
            st2, _ = http(
                "GET",
                f"{beacon[a_node]}/eth/v1/beacon/execution_payload_envelopes/{root}",
            )
            served.append(root)
            if st2 != 200:
                missing.append((slot, st2))
        a_entries = [{"root": r} for r in served]
        first_a = next(b for b in a_chain if b["slot"] >= S)
        gates.check(
            "pre5 A node serves blocks and envelopes from B's finalized slot",
            not missing and any(b["root"] == first_a["root"] for b in a_entries),
            {
                "from_slot": fin_slot,
                "checked": len(a_entries),
                "missing": missing[:10],
                "first_divergent_a": {
                    "slot": first_a["slot"],
                    "el": first_a["el_block_number"],
                    "parent_el": None,
                },
            },
        )

        a_props = {b["proposer_index"] for b in a_chain if b["slot"] >= S}
        b_props = {b["proposer_index"] for b in b_chain if b["slot"] >= S}
        b_keys = {r["pubkey"]: r for r in b_ic["data"]}
        low = []
        for r in watermark["data"]:
            o = b_keys.get(r["pubkey"])
            if not o:
                continue
            wb = max([int(x["slot"]) for x in r["signed_blocks"]], default=-1)
            ob = max([int(x["slot"]) for x in o["signed_blocks"]], default=-1)
            wt = max(
                [int(x["target_epoch"]) for x in r["signed_attestations"]], default=-1
            )
            otgt = max(
                [int(x["target_epoch"]) for x in o["signed_attestations"]], default=-1
            )
            if wb < ob or wt < otgt:
                low.append(r["pubkey"][:12])
        gates.check(
            "pre6 no cross-branch proposer conflicts; merged watermark covers B",
            not (a_props & b_props) and not low,
            {
                "a_proposers": len(a_props),
                "b_proposers": len(b_props),
                "overlap": sorted(a_props & b_props),
                "watermark_below_b": low[:10],
            },
        )

        for n in b_nodes:
            n["depth_el_blocks"] = (
                n["pre_heal_el"]["number"] - last_common_el["number"]
                if n["pre_heal_el"]
                else None
            )
        report["depth_el_blocks"] = {n["cl"]: n["depth_el_blocks"] for n in b_nodes}
        pre_ok = all(r["ok"] for r in gates.results)
        report["gates"] = gates.results
        json.dump(report, open(f"{out}/report.json", "w"), indent=1, default=str)
        if args.pre_only or not pre_ok:
            sys.exit(0 if pre_ok else 1)

        # ---- Heal
        st, ident = http("GET", beacon[a_node] + "/eth/v1/node/identity")
        enr = ident["data"]["enr"]
        report["heal_at"] = time.time()
        for n in b_nodes:
            st, body = http(
                "POST", beacon[n["cl"]] + "/lighthouse/add_peer", {"enr": enr}
            )
            n["add_peer"] = {"status": st, "body": body}
            print(f"heal {n['cl']}: add_peer -> {st} {body}", flush=True)
        report["a_el_head_at_heal"] = el_block(a_el_url)
        report["nodes"] = {"a_node": a_node, "a": a_cls, "b": b_nodes}
        json.dump(report, open(f"{out}/report.json", "w"), indent=1, default=str)

    # ---- Post-heal: wait for every B node to follow A, then check the engine calls.
    deadline = time.time() + args.timeout
    pending = list(b_nodes)
    while pending and time.time() < deadline:
        ha, fa = head(beacon[a_node]), finality(beacon[a_node])
        for n in list(pending):
            hb, fb = head(beacon[n["cl"]]), finality(beacon[n["cl"]])
            el = el_block(n["el_url"])
            n["last_poll"] = {
                "t": round(time.time() - report["heal_at"], 1),
                "b_head": hb,
                "a_head": ha,
                "b_fin": fb,
                "el": el,
            }
            if (
                hb
                and ha
                and hb["root"] == ha["root"]
                and not hb["execution_optimistic"]
                and fb
                and fb["finalized"] * SLOTS >= S
            ):
                n["followed_a_s"] = round(time.time() - report["heal_at"], 1)
                pending.remove(n)
                print(
                    f"{n['cl']} follows A after {n['followed_a_s']}s: head {hb}, finality {fb}, EL {el}",
                    flush=True,
                )
        time.sleep(4)
    a_el_by_hash = {b["el_block_hash"]: b for b in a_chain}
    for n in b_nodes:
        calls = [
            c
            for c in snooper_calls(enc.logs(n["snooper"]))
            if c["t"] and utc(c["t"]) >= report["heal_at"] - 1
        ]
        json.dump(calls, open(f"{out}/{n['snooper']}.post-heal.json", "w"), default=str)
        np_a = [
            c
            for c in calls
            if c["method"]
            and "newPayload" in c["method"]
            and c["params"]
            and c["params"][0].get("blockHash") in a_el_by_hash
        ]
        first = np_a[0] if np_a else None
        n["first_a_newpayload"] = first and {
            "hash": first["params"][0]["blockHash"],
            "parent": first["params"][0]["parentHash"],
            "status": status_of(first),
            "t": first["t"],
        }
        statuses = {}
        for c in np_a:
            statuses[status_of(c)] = statuses.get(status_of(c), 0) + 1
        fcus = [
            c
            for c in calls
            if c["method"] and "forkchoiceUpdated" in c["method"] and c["params"]
        ]
        fcu_a = [c for c in fcus if c["params"][0]["headBlockHash"] in a_el_by_hash]
        fcu_statuses = {}
        for c in fcu_a:
            fcu_statuses[status_of(c)] = fcu_statuses.get(status_of(c), 0) + 1
        first_valid_fcu = next((c for c in fcu_a if status_of(c) == "VALID"), None)
        n["engine"] = {
            "post_heal_calls": len(calls),
            "newPayload_A": len(np_a),
            "newPayload_statuses": statuses,
            "fcu_A": len(fcu_a),
            "fcu_statuses": fcu_statuses,
            "first_fcu_A": fcu_a[0]
            and {"t": fcu_a[0]["t"], "status": status_of(fcu_a[0])}
            if fcu_a
            else None,
            "first_valid_fcu_A": first_valid_fcu
            and {
                "t": first_valid_fcu["t"],
                "head": first_valid_fcu["params"][0]["headBlockHash"],
                "number": a_el_by_hash[first_valid_fcu["params"][0]["headBlockHash"]][
                    "el_block_number"
                ],
            },
        }
        gates.check(
            f"post1 {n['el']} got A's first payload on the last common EL block",
            first and first["params"][0]["parentHash"] == last_common_el["hash"],
            {
                "first_a_newpayload": n["first_a_newpayload"],
                "last_common_el": last_common_el,
                "newPayload_statuses": statuses,
            },
        )
        gates.check(
            f"post2 {n['el']} forkchoice update to A returned VALID",
            first_valid_fcu is not None,
            n["engine"],
        )
        # A's chain moves on live: compare the B node's CL and EL heads with the A node's, sampled together for up to
        # a minute (a loaded node can trail A by a slot for a while).
        for _ in range(40):
            ha, hb = head(beacon[a_node]), head(beacon[n["cl"]])
            ela, el = el_block(a_el_url), el_block(n["el_url"])
            if (
                hb
                and ha
                and hb["root"] == ha["root"]
                and el
                and ela
                and el["hash"] == ela["hash"]
            ):
                break
            time.sleep(1.5)
        peers = rpc(n["el_url"], "net_peerCount", [])
        gates.check(
            f"post3 {n['el']} EL head is A's head, CL head not optimistic, EL peerless",
            hb
            and ha
            and hb["root"] == ha["root"]
            and not hb["execution_optimistic"]
            and el
            and ela
            and el["hash"] == ela["hash"]
            and peers in ("0x0", None),
            {
                "b_head": hb,
                "a_head": ha,
                "b_el": el,
                "a_el": ela,
                "el_peers": peers,
                "followed_a_s": n.get("followed_a_s"),
                "last_poll": n.get("last_poll"),
            },
        )
    fin_heal = {n["cl"]: finality(beacon[n["cl"]]) for n in b_nodes}

    # ---- Start B's validator clients and watch finality.
    vc_start = time.time()
    for n in b_nodes:
        if n["vc"]:
            sh(
                "kurtosis",
                "service",
                "exec",
                args.enclave,
                n["vc"],
                "touch /tmp/ff-heal",
            )
    report["vc_started_at"] = vc_start
    time.sleep(args.vc_epochs * SLOTS * SECONDS_PER_SLOT)
    for n in b_nodes:
        f0, f1 = fin_heal[n["cl"]], finality(beacon[n["cl"]])
        vlog = enc.logs(n["vc"]) if n["vc"] else ""
        published = len(re.findall(r"Successfully published attestation", vlog))
        errs = len(re.findall(r"(?i)\bCRIT\b|slashable", vlog))
        n["vc_attestations"] = published
        gates.check(
            f"post4 {n['cl']} finality advances with B's validators on",
            f0
            and f1
            and f1["finalized"] > f0["finalized"]
            and published > 0
            and errs == 0
            and head(beacon[n["cl"]])["root"] == head(beacon[a_node])["root"],
            {
                "finality_at_heal": f0,
                "finality_now": f1,
                "vc_attestations_published": published,
                "vc_crit_or_slashable_lines": errs,
            },
        )
    report["gates"] = gates.results
    report["finished"] = time.time()
    json.dump(report, open(f"{out}/report.json", "w"), indent=1, default=str)
    ok = all(r["ok"] for r in gates.results)
    print("R1", "PASS" if ok else "FAIL", flush=True)
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
