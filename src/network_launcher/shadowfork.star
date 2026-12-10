shared_utils = import_module("../shared_utils/shared_utils.star")
constants = import_module("../package_io/constants.star")
input_parser = import_module("../package_io/input_parser.star")


# One stream from R2 through Cloudflare tops out ~95 MB/s, so the archive is
# fetched as parallel ranged GETs and emitted in order into tar (16 workers
# measured 382 MB/s). At most 2 x workers chunks are staged, on the data volume
# (sized for the snapshot) rather than in unrequested ephemeral storage; the
# staging dir is removed before the datadir is marked finished. Each chunk is
# resumed using absolute archive offsets. Only matching 206 responses are kept;
# --max-filesize bounds each response, including bodies without Content-Length
# (curl >= 8.4, provided by Alpine 3.19). The emitter's progress counter is renamed
# into place: a torn read is an arithmetic error, which silently exits sh.
# Limit consecutive attempts without validated progress, not resumptions.
SNAPSHOT_DOWNLOAD_MAX_ATTEMPTS = 500
SNAPSHOT_DOWNLOAD_WORKERS = 16
SNAPSHOT_DOWNLOAD_CHUNK_BYTES = 64 * 1024 * 1024
SNAPSHOT_DOWNLOAD_SCRIPT = r"""
# The download runs as a child; this shell records its outcome as /tmp/finished
# or /tmp/failed and stays up, so plan.wait reads a failure immediately instead
# of polling a stopped container until its timeout. A bare ( ) & so that $! is
# the download shell itself (a function wrapping ( ) would fork a second shell).
(
set -eu
apk add --no-cache curl tar zstd
BLOCK_HEIGHT=$(cat /shared/block_height.txt)
echo "Using block height: $BLOCK_HEIGHT"
SNAPSHOT_URL="__SNAPSHOT_BASE__/$BLOCK_HEIGHT/snapshot.tar.zst"
TOTAL=$(curl -sfIL --connect-timeout 20 --max-time 60 "$SNAPSHOT_URL" | tr -d '\r' | awk '/^HTTP\//{n=""} tolower($1)=="content-length:"{n=$2} END{print n}')
case "$TOTAL" in ''|*[!0-9]*) echo "cannot read the snapshot size from $SNAPSHOT_URL" >&2; exit 1;; esac
[ "$TOTAL" -gt 0 ] || { echo "snapshot is empty" >&2; exit 1; }
P=__WORKERS__; C=__CHUNK__; N=$(( (TOTAL + C - 1) / C )); SPEED_MAX=1048576
echo "snapshot is $TOTAL bytes: $N chunks, $P workers"
T=$(mktemp -d -p "__DATA_DIR__" .snapshot-staging.XXXXXX); echo 0 > "$T/emitted"; PIDS=""
START=$(date +%s)
trap 'kill $PIDS 2>/dev/null || true; wait $PIDS 2>/dev/null || true; rm -rf "$T"' EXIT
# INT/TERM must exit (running the EXIT cleanup), not just clean up and carry on
trap 'exit 143' INT TERM
fetch() {
  s=$(( $1 * C )); e=$(( s + C - 1 )); [ "$e" -lt "$TOTAL" ] || e=$(( TOTAL - 1 ))
  want=$(( e - s + 1 )); have=0; tries=0; clean=1
  : > "$T/$1.part"
  while :; do
    start=$(( s + have )); remaining=$(( want - have )); rc=0
    speed_time=30; [ "$SPEED" -gt 1024 ] || speed_time=120
    # Start aggressively to recover stragglers. If a timeout made valid progress,
    # halve this worker's threshold (down to 1 KiB/s); a chunk fetched in one
    # request doubles it back (up to SPEED_MAX). This adapts to shared slow links
    # without discarding bytes, and transient slowness cannot leave a worker
    # permanently lenient, where one crawling connection would stall the stream.
    curl -sfL --connect-timeout 20 --speed-limit "$SPEED" --speed-time "$speed_time" \
      --max-filesize "$remaining" -D "$T/$1.headers" -r "$start-$e" "$SNAPSHOT_URL" >> "$T/$1.part" &
    CURL_PID=$!; wait "$CURL_PID" || rc=$?; CURL_PID=""
    [ "$rc" -ne 23 ] || { echo "cannot write chunk $1" >&2; return 1; }
    got=$(wc -c < "$T/$1.part") || return 1
    range=$(tr -d '\r' < "$T/$1.headers" | awk '
      /^HTTP\//{status=$2; r=""}
      tolower($1)=="content-range:"{r=$2 " " $3}
      END{if (status==206) print r}')
    # A 200, wrong range, or oversized body must never contaminate saved progress.
    if [ "$rc" -eq 63 ] || [ "$range" != "bytes $start-$e/$TOTAL" ] || [ "$got" -gt "$want" ]; then
      truncate -s "$have" "$T/$1.part" || return 1
      got=$have
    fi
    rm -f "$T/$1.headers"
    if [ "$got" -eq "$want" ]; then
      [ "$clean" -eq 0 ] || [ "$SPEED" -ge "$SPEED_MAX" ] || SPEED=$(( SPEED * 2 ))
      mv "$T/$1.part" "$T/$1"; return
    fi
    clean=0
    if [ "$got" -gt "$have" ]; then
      tries=0
      if [ "$rc" -eq 28 ] && [ "$SPEED" -gt 1024 ]; then SPEED=$(( SPEED / 2 )); fi
      have=$got
    else
      tries=$(( tries + 1 ))
      [ "$tries" -lt __MAX_ATTEMPTS__ ] || { echo "chunk $1 made no progress $tries times" >&2; return 1; }
      sleep 5
    fi
    echo "chunk $1: resuming at byte $(( s + have )), speed threshold $SPEED B/s" >&2
  done
}
k=0
while [ "$k" -lt "$P" ]; do
  (
    # $! must identify the worker itself, not a shell wrapping another subshell.
    # Report unexpected exits as well as fetch failures to the emitter.
    CURL_PID=""
    trap '
      status=$?
      if [ -n "$CURL_PID" ]; then
        kill "$CURL_PID" 2>/dev/null || true
        wait "$CURL_PID" 2>/dev/null || true
      fi
      [ "$status" -eq 0 ] || touch "$T/failed"
    ' EXIT
    trap 'exit 143' INT TERM
    i=$k; SPEED=$SPEED_MAX
    while [ "$i" -lt "$N" ]; do
      while [ $(( i - $(cat "$T/emitted") )) -ge $(( 2 * P )) ]; do sleep 0.1; done
      fetch "$i" || exit 1
      i=$(( i + P ))
    done
  ) &
  PIDS="$PIDS $!"; k=$(( k + 1 ))
done
stream() {
  i=0; pct=-1
  while [ "$i" -lt "$N" ]; do
    while [ ! -f "$T/$i" ]; do [ ! -f "$T/failed" ] || return 1; sleep 0.05; done
    cat "$T/$i"; rm -f "$T/$i"; i=$(( i + 1 ))
    echo "$i" > "$T/emitted.tmp"; mv "$T/emitted.tmp" "$T/emitted"
    if [ $(( i * 100 / N )) -ne "$pct" ]; then
      pct=$(( i * 100 / N )); secs=$(( $(date +%s) - START )); [ "$secs" -gt 0 ] || secs=1
      echo "snapshot $pct%: $i/$N chunks, $(( i * C / secs / 1000000 )) MB/s" >&2
    fi
  done
}
# Backgrounded + wait: sh defers traps while a foreground pipeline runs, but `wait`
# returns as soon as a trapped signal arrives (a stop would otherwise SIGKILL).
stream | tar -I zstd -xf - -C "__DATA_DIR__" &
wait $!
# sh has no pipefail: tar exits 0 if a failed stream happens to stop on a frame boundary
[ ! -f "$T/failed" ] || { echo "download failed, datadir is incomplete" >&2; exit 1; }
rm -rf "$T"
) & DL=$!
# Forward a stop so the download's EXIT trap removes the staging dir from the volume
trap 'kill "$DL" 2>/dev/null || true; wait "$DL" 2>/dev/null || true; exit 143' INT TERM
rc=0; wait "$DL" || rc=$?
if [ "$rc" -eq 0 ]; then
  touch /tmp/finished
else
  echo "snapshot download failed (exit $rc), datadir is incomplete" >&2; touch /tmp/failed
fi
# keep the service up for plan.wait, still stoppable by TERM
tail -f /dev/null &
wait $!
"""
SNAPSHOT_DOWNLOAD_OUTCOME = (
    "for f in finished failed; do [ ! -f /tmp/$f ] || { printf $f; exit; }; done"
)


def shadowfork_prep(
    plan,
    network_params,
    participants,
    global_tolerations,
    global_node_selectors,
):
    base_network = shared_utils.get_network_name(network_params.network)
    # overload the network name to remove the shadowfork suffix
    if constants.NETWORK_NAME.ephemery in base_network:
        ephemery_config = plan.upload_files(
            src="https://ephemery.dev/latest/config.yaml",
            name="ephemery-config",
        )
        chain_id = plan.run_sh(
            name="read-chain-id",
            description="Reading the chain id from ephemery config",
            run="yq .DEPOSIT_CHAIN_ID /ephemery/config.yaml | tr -d '\n'",
            image=constants.DEFAULT_YQ_IMAGE,
            files={"/ephemery": ephemery_config},
            tolerations=shared_utils.get_tolerations(
                global_tolerations=global_tolerations
            ),
            node_selectors=global_node_selectors,
        )
        network_id = chain_id.output
    else:
        network_id = constants.NETWORK_ID[
            base_network
        ]  # overload the network id to match the network name

    # Fetch block data and determine block height
    if network_params.shadowfork_block_height == "latest":
        latest_block = plan.run_sh(
            name="fetch-latest-block-data-sf",
            description="Fetching the latest block data",
            run="mkdir -p /shadowfork && \
            BASE_URL='"
            + network_params.network_sync_base_url
            + base_network
            + '\' && \
            LATEST_BLOCK=$(curl -s "${BASE_URL}/geth/latest") && \
            echo "Latest block number: $LATEST_BLOCK" && \
            echo $LATEST_BLOCK > /shadowfork/block_height.txt && \
            URL="${BASE_URL}/geth/$LATEST_BLOCK/_snapshot_eth_getBlockByNumber.json" && \
            echo "Fetching from URL: $URL" && \
            curl -s -f -o /shadowfork/latest_block.json "$URL" || { echo "Curl failed with exit code $?"; exit 1; } && \
            cat /shadowfork/latest_block.json',
            store=[StoreSpec(src="/shadowfork", name="latest_blocks")],
            tolerations=shared_utils.get_tolerations(
                global_tolerations=global_tolerations
            ),
            node_selectors=global_node_selectors,
        )
    else:
        latest_block = plan.run_sh(
            name="fetch-block-data-sf",
            description="Fetching block data for specific block",
            run="mkdir -p /shadowfork && \
            BLOCK_HEIGHT='"
            + str(network_params.shadowfork_block_height)
            + "' && \
            echo $BLOCK_HEIGHT > /shadowfork/block_height.txt && \
            BASE_URL='"
            + network_params.network_sync_base_url
            + base_network
            + '\' && \
            URL="${BASE_URL}/geth/$BLOCK_HEIGHT/_snapshot_eth_getBlockByNumber.json" && \
            echo "Fetching from URL: $URL" && \
            curl -s -f -o /shadowfork/latest_block.json "$URL" || { echo "Curl failed with exit code $?"; exit 1; } && \
            cat /shadowfork/latest_block.json',
            store=[StoreSpec(src="/shadowfork", name="latest_blocks")],
            tolerations=shared_utils.get_tolerations(
                global_tolerations=global_tolerations
            ),
            node_selectors=global_node_selectors,
        )

    for index, participant in enumerate(participants):
        tolerations = shared_utils.get_tolerations(
            specific_container_tolerations=participant.el_tolerations,
            participant_tolerations=participant.tolerations,
            global_tolerations=global_tolerations,
        )
        node_selectors = input_parser.get_client_node_selectors(
            participant.node_selectors,
            global_node_selectors,
        )

        cl_type = participant.cl_type
        el_type = participant.el_type

        # Zero-pad the index using the calculated zfill value
        index_str = shared_utils.zfill_custom(index + 1, len(str(len(participants))))

        el_service_name = "el-{0}-{1}-{2}".format(index_str, el_type, cl_type)
        plan.add_service(
            name="shadowfork-{0}".format(el_service_name),
            config=ServiceConfig(
                image="alpine:3.19.1",
                cmd=[
                    SNAPSHOT_DOWNLOAD_SCRIPT.replace(
                        "__SNAPSHOT_BASE__",
                        network_params.network_sync_base_url
                        + base_network
                        + "/"
                        + el_type,
                    )
                    .replace("__DATA_DIR__", "/data/" + el_type + "/execution-data")
                    .replace("__MAX_ATTEMPTS__", str(SNAPSHOT_DOWNLOAD_MAX_ATTEMPTS))
                    .replace("__WORKERS__", str(SNAPSHOT_DOWNLOAD_WORKERS))
                    .replace("__CHUNK__", str(SNAPSHOT_DOWNLOAD_CHUNK_BYTES))
                ],
                entrypoint=["/bin/sh", "-c"],
                files={
                    "/data/"
                    + el_type
                    + "/execution-data": Directory(
                        persistent_key="data-{0}".format(el_service_name),
                        size=constants.VOLUME_SIZE[base_network][
                            el_type + "_volume_size"
                        ],
                    ),
                    "/shared": "latest_blocks",
                },
                tolerations=tolerations,
                node_selectors=node_selectors,
            ),
        )
    for index, participant in enumerate(participants):
        cl_type = participant.cl_type
        el_type = participant.el_type

        # Zero-pad the index using the calculated zfill value
        index_str = shared_utils.zfill_custom(index + 1, len(str(len(participants))))

        el_service_name = "el-{0}-{1}-{2}".format(index_str, el_type, cl_type)
        outcome = plan.wait(
            service_name="shadowfork-{0}".format(el_service_name),
            recipe=ExecRecipe(command=["sh", "-c", SNAPSHOT_DOWNLOAD_OUTCOME]),
            field="output",
            assertion="IN",
            target_value=["finished", "failed"],
            interval="1s",
            timeout=network_params.shadowfork_download_timeout,
        )
        # A failed download fails the run now; its reason is in the service's logs
        plan.verify(outcome["output"], "==", "finished")
    return latest_block, network_id
