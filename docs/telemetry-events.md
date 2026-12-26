# Telemetry events

Clients that implement the [`eth.telemetry` spec](https://github.com/ethDreamer/pq-measurement-spec) export measurement events as OTLP logs when started with `--telemetry-events`. The `orb-devnet-1` images do, on a network that starts on Izar (`izar_fork_epoch: 0`).

## Configuration

```yaml
participants:
  - cl_type: lighthouse
    cl_image: ethpandaops/lighthouse:orb-devnet-1
    xatu_sentry_enabled: true
    telemetry_events: [cl, orbit, cl-attestation, cl-ptc, bandwidth]
    telemetry_receiver: xatu_sentry
    cl_extra_params: [--telemetry-attestation-slots=4,8,16,24]
additional_services:
  - xatu
```

A client exits at startup when it doesn't support a family in `telemetry_events`. The `orb-devnet-1` images support:

| `cl_type` | `telemetry_events` |
| --- | --- |
| ethlambda, prysm, teku | `cl`, `orbit`, `cl-attestation`, `cl-ptc` |
| grandine, lodestar, nimbus | `cl`, `orbit`, `cl-attestation` |
| lighthouse | `cl`, `orbit`, `cl-attestation`, `cl-ptc`, `bandwidth` |
| silver | `cl`, `orbit`, `cl-attestation`, `pq`, `bandwidth` |

`telemetry_receiver` is one of:

- `xatu_sentry`: the participant's own xatu sentry. Needs `xatu_sentry_enabled` and an image with the OTLP receiver that decodes Izar blocks (`xatu_sentry_params.xatu_sentry_image` and `xatu_params.image: ethpandaops/xatu:izar-v1.7.3`).
- `weaver`: the `weaver` additional service, which checks every record against the spec's registry with [Weaver](https://github.com/open-telemetry/weaver) `registry live-check`.
- An OTLP/gRPC URL, such as `http://otel-collector:4317`.

The beacon node gets `--telemetry-events`, the `OTEL_EXPORTER_OTLP_*` settings for logs and metrics, `eth.node.id=<index>-<cl_type>-<el_type>` and `OTEL_SERVICE_NAME=<kurtosis service name>`. With `orbit`, the validator clients of ethlambda, lighthouse, lodestar and silver get the same for that family. Your own values in `cl_extra_env_vars` / `vc_extra_env_vars` win.

## Checking a different spec version

Weaver checks against the registry in `weaver_params.registry`, a git URL with `@<branch, tag or commit>` and the registry folder in `[...]`. The default is pinned to a commit. To test a client that implements newer events, point it at that version of the spec and enable the families the client supports:

```yaml
participants:
  - cl_type: lighthouse
    cl_image: <image with pq and cl events>
    vc_image: <image with pq and cl events>
    telemetry_events: [pq, cl]
    telemetry_receiver: weaver
additional_services:
  - weaver
weaver_params:
  registry: "https://github.com/ethDreamer/pq-measurement-spec.git@main[registry]"
```

A fork or an unmerged branch works the same way: `https://github.com/<you>/pq-measurement-spec.git@<branch>[registry]`. A branch is resolved when the `weaver` service starts. `telemetry_summary` below takes its rows from that registry, so new events show up without changing it.

[`.github/tests/examples/telemetry-events.yaml`](../.github/tests/examples/telemetry-events.yaml) sends the telemetry of all eight clients to ClickHouse through xatu.

## Reading the results

`telemetry_summary <enclave>` shows how many of each event every opted-in service sent to Weaver. The rows are the events of the opted-in families in the registry the `weaver` service checks against, resolved inside that service. A `-` is an event that service never sent:

```bash
telemetry_summary() {
  local enclave=${1:-telemetry}
  local expected registry events
  expected=$(kurtosis enclave inspect "$enclave" | awk '$2 ~ /^(cl|vc)-/ {print $2}' | while read -r service; do
    kurtosis service inspect "$enclave" "$service" -o json | jq -c --arg service "$service" '
      select(.env_vars.OTEL_EXPORTER_OTLP_LOGS_ENDPOINT // "" | startswith("http://weaver:"))
      | {service: $service, families: ([(.entrypoint, .cmd) | tostring | scan("--telemetry-?[eE]vents=([a-z,-]+)")[0]][0] // "pq" | split(","))}'
  done | jq -s .)
  registry=$(kurtosis service inspect "$enclave" weaver -o json | jq -r '.cmd | tostring | [scan("--registry '"'"'([^'"'"']+)'"'"'")[0]][0]')
  events=$(kurtosis service exec "$enclave" weaver \
    "/weaver/weaver registry resolve --quiet -r '$registry' -f json -o /tmp/registry.json >/dev/null 2>&1; cat /tmp/registry.json" 2>/dev/null \
    | jq -c '[.groups[] | select(.type == "event") | .name]')
  kurtosis service logs -a "$enclave" weaver | grep -o '{.*' | jq -rs --argjson expected "$expected" --argjson registry "$events" '
    def violations: [.. | objects | select(.level? == "violation")] | length;
    (reduce .[] as $l ({};
        if $l.resource then
          .cur = ([$l.resource.attributes[] | select(.name == "service.name") | .value][0] // "?")
          | .[.cur].violations += ($l | violations)
        elif $l.log then
          .[.cur].events[$l.log.event_name] += 1
          | .[.cur].violations += ($l | violations)
        else . end) | del(.cur)) as $seen
    | ($expected | map(.families[]) | unique) as $families
    | ($registry | map(select((split(".") | if .[0] == "eth" then .[1] else .[0] end) as $f | $families | index($f)))) as $listed
    | ($listed + (([$seen[].events // {} | keys[]] | unique) - $listed)) as $rows
    | ($expected | map(.service)) as $expected_services
    | ($expected_services + (($seen | keys) - $expected_services)) as $columns
    | (["EVENT"] + $columns),
      ($rows[] as $event | [$event] + [$columns[] | ($seen[.].events[$event] // 0) | if . == 0 then "-" else tostring end]),
      (["VIOLATIONS"] + [$columns[] | ($seen[.].violations // 0) | tostring])
    | @tsv' | column -t -s $'\t'
}
```

```text
EVENT                   cl-1-lighthouse-geth  cl-2-prysm-geth  cl-3-lighthouse-geth  vc-1-geth-lighthouse  vc-3-geth-lighthouse
pq.aggregate_processed  9                     6                13                    -                     -
pq.aggregate_published  5                     8                1                     -                     -
pq.aggregate_received   9                     6                13                    -                     -
pq.aggregate_traffic    307                   183              301                   -                     -
pq.context              1                     1                1                     1                     -
pq.duty_completed       24                    23               14                    1                     -
pq.duty_scheduled       23                    83               1                     92                    -
pq.operation_admitted   14                    11               12                    -                     -
pq.operation_completed  14                    11               12                    -                     -
pq.validation_batch     -                     -                -                     -                     -
VIOLATIONS              0                     0                0                     0                     0
```

To list the violations:

```bash
kurtosis service logs -a telemetry weaver | grep -o '{.*' \
  | jq -r '.. | objects | select(.level? == "violation") | "\(.signal_name): \(.message)"' | sort | uniq -c
```

`curl -X POST "$(kurtosis port print telemetry weaver admin)/stop"` writes Weaver's own summary to its logs and starts a new session. `not_stable` advisories are expected, because the registry marks every attribute `development`.

For `xatu_sentry`, the sentry's metrics count what it received:

```bash
curl -s "$(kurtosis port print telemetry xatu-sentry-1-prysm-geth http)/metrics" | grep otlp_log_records_total
```

## Without Kurtosis

```bash
docker run --rm -p 4317:4317 -p 4320:4320 otel/weaver:v0.28.0 registry live-check \
  -r 'https://github.com/ethDreamer/pq-measurement-spec.git@90c99625547d6d0d411662acff952350d48068a4[registry]' \
  --otlp-grpc-address 0.0.0.0 --otlp-grpc-port 4317 --admin-port 4320 --inactivity-timeout 0

OTEL_EXPORTER_OTLP_LOGS_ENDPOINT=http://127.0.0.1:4317 \
OTEL_EXPORTER_OTLP_LOGS_PROTOCOL=grpc \
OTEL_RESOURCE_ATTRIBUTES=eth.node.id=my-node \
lighthouse bn ... --telemetry-events=pq

curl -X POST localhost:4320/stop
```

`/stop` prints the summary and exits with status 1 if any record had a violation.
