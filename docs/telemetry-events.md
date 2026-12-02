# Telemetry events

Clients that implement the [`eth.telemetry` spec](https://github.com/ethDreamer/pq-measurement-spec) export measurement events as OTLP logs when started with `--telemetry-events`. Today those are the `pq-devnet-1` Lighthouse and Prysm images, which need a pq-fork network (`pq_fork_epoch: 0`).

## Configuration

```yaml
participants:
  - cl_type: lighthouse
    cl_image: ethpandaops/lighthouse:pq-devnet-1
    vc_image: ethpandaops/lighthouse:pq-devnet-1
    telemetry_events: [pq]
    telemetry_receiver: weaver
additional_services:
  - weaver
```

`telemetry_receiver` is one of:

- `weaver`: the `weaver` additional service, which checks every record against the spec's registry with [Weaver](https://github.com/open-telemetry/weaver) `registry live-check`.
- `xatu_sentry`: the participant's own xatu sentry. Needs `xatu_sentry_enabled` and an image with the OTLP receiver (`xatu_sentry_params.xatu_sentry_image: ethpandaops/xatu:pq-devnet-1`).
- An OTLP/gRPC URL, such as `http://otel-collector:4317`.

The beacon node, and the validator client if it takes the flag, get `--telemetry-events`, the `OTEL_EXPORTER_OTLP_LOGS_*` settings, `eth.node.id=<index>-<cl_type>-<el_type>` and `OTEL_SERVICE_NAME=<kurtosis service name>`. Your own values in `cl_extra_env_vars` / `vc_extra_env_vars` win.

To check against your own branch of the registry:

```yaml
weaver_params:
  registry: "https://github.com/<you>/pq-measurement-spec.git@my-branch[registry]"
```

[`.github/tests/examples/telemetry-events.yaml`](../.github/tests/examples/telemetry-events.yaml) runs Lighthouse and Prysm against Weaver.

## Reading the results

`telemetry_summary <enclave>` shows how many of each event every opted-in service sent to Weaver. A `-` is an event that service never sent:

```bash
telemetry_summary() {
  local enclave=${1:-telemetry}
  local expected
  expected=$(kurtosis enclave inspect "$enclave" | awk '$2 ~ /^(cl|vc)-/ {print $2}' | while read -r service; do
    kurtosis service inspect "$enclave" "$service" -o json | jq -c --arg service "$service" '
      select(.env_vars.OTEL_EXPORTER_OTLP_LOGS_ENDPOINT // "" | startswith("http://weaver:"))
      | {service: $service, families: ([(.entrypoint, .cmd) | tostring | scan("--telemetry-events=([a-z,]+)")[0]][0] // "pq" | split(","))}'
  done | jq -s .)
  kurtosis service logs -a "$enclave" weaver | grep -o '{.*' | jq -rs --argjson expected "$expected" '
    def violations: [.. | objects | select(.level? == "violation")] | length;
    {
      pq: ["pq.context", "pq.aggregate_received", "pq.aggregate_processed", "pq.aggregate_published",
           "pq.validation_batch", "pq.operation_admitted", "pq.operation_completed",
           "pq.duty_scheduled", "pq.duty_completed", "pq.aggregate_traffic"],
      cl: ["eth.cl.context", "eth.cl.object_published", "eth.cl.object_received", "eth.cl.object_processed"]
    } as $registry
    | (reduce .[] as $l ({};
        if $l.resource then
          .cur = ([$l.resource.attributes[] | select(.name == "service.name") | .value][0] // "?")
          | .[.cur].violations += ($l | violations)
        elif $l.log then
          .[.cur].events[$l.log.event_name] += 1
          | .[.cur].violations += ($l | violations)
        else . end) | del(.cur)) as $seen
    | ($expected | map(.service)) as $expected_services
    | ($expected_services + (($seen | keys) - $expected_services)) as $columns
    | ([$registry[($expected | map(.families[]) | unique | if . == [] then ["pq"] else . end)[]][]]) as $listed
    | ($listed + (([$seen[].events // {} | keys[]] | unique) - $listed)) as $rows
    | (["EVENT"] + $columns),
      ($rows[] as $event | [$event] + [$columns[] | ($seen[.].events[$event] // 0) | if . == 0 then "-" else tostring end]),
      (["VIOLATIONS"] + [$columns[] | ($seen[.].violations // 0) | tostring])
    | @tsv' | column -t -s $'\t'
}
```

```text
EVENT                   cl-1-lighthouse-geth  cl-2-prysm-geth  cl-3-lighthouse-geth  vc-1-geth-lighthouse  vc-3-geth-lighthouse
pq.context              1                     1                1                     1                     -
pq.aggregate_received   9                     6                13                    -                     -
pq.aggregate_processed  9                     6                13                    -                     -
pq.aggregate_published  5                     8                1                     -                     -
pq.validation_batch     -                     -                -                     -                     -
pq.operation_admitted   14                    11               12                    -                     -
pq.operation_completed  14                    11               12                    -                     -
pq.duty_scheduled       23                    83               1                     92                    -
pq.duty_completed       24                    23               14                    1                     -
pq.aggregate_traffic    307                   183              301                   -                     -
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
